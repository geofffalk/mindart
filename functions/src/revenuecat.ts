// RevenueCat: what each purchase event does to a person's credits (pure; the
// Firestore side and the webhook are in index.ts).
//
// Products (the same IDs in both stores, and in RevenueCat):
//   plus_monthly, plus_yearly  - the Plus subscription: 40 images a month
//                                (the yearly plan refills monthly too)
//   topup_20, topup_60         - packs for subscribers; never expire
//
// The app logs purchases in under the person's Firebase uid
// (Purchases.logIn(uid)), so the event's app_user_id is their uid.

export const PLUS_PRODUCTS = new Set(["plus_monthly", "plus_yearly"]);
export const TOPUPS: Record<string, number> = { topup_20: 20, topup_60: 60 };
export const MONTHLY_ALLOWANCE = 40;

export interface RcEvent {
  id?: string;
  type?: string;
  app_user_id?: string;
  original_app_user_id?: string;
  aliases?: string[];
  product_id?: string;
  expiration_at_ms?: number | null;
  cancel_reason?: string;
}

export type Action =
  /** Plus started or renewed: allowance refilled, active until [until]. */
  | { kind: "plusStart"; uid: string; until: number | null; eventId: string }
  /** Plus changed (plan switch, auto-renew back on): only the end date moves. */
  | { kind: "plusUpdate"; uid: string; until: number | null; eventId: string }
  /** Plus ended (expired, or refunded): no allowance any more. */
  | { kind: "plusEnd"; uid: string; eventId: string }
  | { kind: "topup"; uid: string; amount: number; eventId: string }
  | { kind: "topupRefund"; uid: string; amount: number; eventId: string }
  | { kind: "ignore"; reason: string };

/** The person an event is for: their Firebase uid, not an anonymous id. */
export function userOfEvent(e: RcEvent): string | null {
  const ids = [e.app_user_id, e.original_app_user_id, ...(e.aliases ?? [])];
  for (const id of ids) {
    if (typeof id === "string" && id.length > 0 && !id.startsWith("$RCAnonymousID")) return id;
  }
  return null;
}

export function actionFor(e: RcEvent): Action {
  const type = e.type ?? "";
  if (type === "TEST") return { kind: "ignore", reason: "test event" };
  const uid = userOfEvent(e);
  if (!uid) return { kind: "ignore", reason: "no signed-in user" };
  const eventId = e.id;
  if (!eventId) return { kind: "ignore", reason: "no event id" };
  const product = e.product_id ?? "";
  const plus = PLUS_PRODUCTS.has(product);
  const topup = TOPUPS[product];
  const until = typeof e.expiration_at_ms === "number" ? e.expiration_at_ms : null;
  // a refund, as RevenueCat reports it
  const refunded = e.cancel_reason === "CUSTOMER_SUPPORT";
  switch (type) {
    case "INITIAL_PURCHASE":
    case "RENEWAL":
      if (plus) return { kind: "plusStart", uid, until, eventId };
      if (topup) return { kind: "topup", uid, amount: topup, eventId };
      break;
    case "PRODUCT_CHANGE":
    case "UNCANCELLATION":
      if (plus) return { kind: "plusUpdate", uid, until, eventId };
      break;
    case "NON_RENEWING_PURCHASE":
      if (topup) return { kind: "topup", uid, amount: topup, eventId };
      break;
    case "CANCELLATION":
      // (auto-renew turned off: Plus lasts until it expires; nothing to do)
      if (refunded && plus) return { kind: "plusEnd", uid, eventId };
      if (refunded && topup) return { kind: "topupRefund", uid, amount: topup, eventId };
      break;
    case "EXPIRATION":
      if (plus) return { kind: "plusEnd", uid, eventId };
      break;
  }
  return { kind: "ignore", reason: `${type} ${product}` };
}

/** One calendar month on (the same day, or the month's last day). */
export function addMonth(ms: number): number {
  const d = new Date(ms);
  const day = d.getUTCDate();
  const next = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 1, d.getUTCHours(), d.getUTCMinutes(),
    d.getUTCSeconds(), d.getUTCMilliseconds()));
  const last = new Date(Date.UTC(next.getUTCFullYear(), next.getUTCMonth() + 1, 0)).getUTCDate();
  next.setUTCDate(Math.min(day, last));
  return next.getTime();
}

/**
 * Plus's monthly refill between renewals (the yearly plan renews once a
 * year, but gives 40 images a month): when Plus is active and a month has
 * passed since the allowance was last set, it's set again. Returns the new
 * refill time, or null if nothing is due.
 */
export function monthlyRefillDue(plusUntil: number | undefined, monthlyFrom: number | undefined, now: number): number | null {
  if (!plusUntil || plusUntil <= now || !monthlyFrom) return null;
  let next = addMonth(monthlyFrom);
  if (now < next) return null;
  // (several months may have passed: the refill counts from the latest)
  let from = monthlyFrom;
  while (next <= now) {
    from = next;
    next = addMonth(next);
  }
  return from;
}
