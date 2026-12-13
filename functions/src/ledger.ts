// Credits, as pure functions (the Firestore side is in index.ts).
//
// Three balances, spent in this order:
//   trial   - the free images every new account starts with
//   monthly - the Plus subscription's allowance; each renewal SETS it (no roll-over)
//   topup   - bought packs; never expire

export interface Balances {
  trial: number;
  monthly: number;
  topup: number;
}

export type Bucket = keyof Balances;
export const SPEND_ORDER: Bucket[] = ["trial", "monthly", "topup"];

export const total = (b: Balances) => b.trial + b.monthly + b.topup;

/** Reads a user document (older ones had a single `credits` = trial). */
export function balancesOf(doc: Record<string, unknown> | undefined): Balances {
  const n = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? Math.max(0, Math.floor(v)) : 0);
  return {
    trial: n(doc?.trial ?? doc?.credits),
    monthly: n(doc?.monthly),
    topup: n(doc?.topup),
  };
}

/** Takes one credit; null if there are none. Says which bucket it came from. */
export function spendOne(b: Balances): { balances: Balances; from: Bucket } | null {
  for (const from of SPEND_ORDER) {
    if (b[from] > 0) return { balances: { ...b, [from]: b[from] - 1 }, from };
  }
  return null;
}

/** Gives back a credit taken from [from] (the image failed). */
export function refundOne(b: Balances, from: Bucket): Balances {
  return { ...b, [from]: b[from] + 1 };
}

/**
 * What a payment event does:
 *  - "monthly": a subscription period started or renewed: monthly = amount
 *  - "monthlyEnd": the subscription lapsed: monthly = 0
 *  - "topup": a pack was bought: topup += amount
 *  - "topupRefund": a pack was refunded: topup -= amount (not below 0)
 *  - "trial": a manual gift: trial += amount
 */
export type GrantKind = "monthly" | "monthlyEnd" | "topup" | "topupRefund" | "trial";

export function applyGrant(b: Balances, kind: GrantKind, amount: number): Balances {
  const a = Math.max(0, Math.floor(amount));
  switch (kind) {
    case "monthly": return { ...b, monthly: a };
    case "monthlyEnd": return { ...b, monthly: 0 };
    case "topup": return { ...b, topup: b.topup + a };
    case "topupRefund": return { ...b, topup: Math.max(0, b.topup - a) };
    case "trial": return { ...b, trial: b.trial + a };
  }
}

/** Whether a signed-in account gets images without credits. */
export function isFreeAccount(
  free: { emails?: unknown; uids?: unknown } | undefined,
  user: { uid: string; email?: string; emailVerified?: boolean },
): boolean {
  const uids = Array.isArray(free?.uids) ? free!.uids : [];
  if (uids.includes(user.uid)) return true;
  if (!user.email || user.emailVerified !== true) return false;
  const emails = (Array.isArray(free?.emails) ? free!.emails : []).map((e) => String(e).trim().toLowerCase());
  return emails.includes(user.email.trim().toLowerCase());
}
