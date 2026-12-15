import { test } from "node:test";
import assert from "node:assert/strict";
import { actionFor, addMonth, monthlyRefillDue, userOfEvent } from "./revenuecat";

const base = { id: "ev1", app_user_id: "uid123" };

test("the person is their Firebase uid, never an anonymous RevenueCat id", () => {
  assert.equal(userOfEvent({ app_user_id: "$RCAnonymousID:abc", aliases: ["uid9"] }), "uid9");
  assert.equal(userOfEvent({ app_user_id: "$RCAnonymousID:abc" }), null);
  assert.deepEqual(actionFor({ ...base, app_user_id: "$RCAnonymousID:x", type: "INITIAL_PURCHASE", product_id: "plus_monthly" }),
    { kind: "ignore", reason: "no signed-in user" });
});

test("Plus starts and renews (allowance refilled); a plan change only moves the end", () => {
  assert.deepEqual(actionFor({ ...base, type: "INITIAL_PURCHASE", product_id: "plus_yearly", expiration_at_ms: 500 }),
    { kind: "plusStart", uid: "uid123", until: 500, eventId: "ev1" });
  assert.equal(actionFor({ ...base, type: "RENEWAL", product_id: "plus_monthly" }).kind, "plusStart");
  assert.equal(actionFor({ ...base, type: "PRODUCT_CHANGE", product_id: "plus_yearly" }).kind, "plusUpdate");
  assert.equal(actionFor({ ...base, type: "UNCANCELLATION", product_id: "plus_monthly" }).kind, "plusUpdate");
});

test("Plus ends on expiry or refund, not when auto-renew is turned off", () => {
  assert.equal(actionFor({ ...base, type: "EXPIRATION", product_id: "plus_monthly" }).kind, "plusEnd");
  assert.equal(actionFor({ ...base, type: "CANCELLATION", product_id: "plus_monthly", cancel_reason: "UNSUBSCRIBE" }).kind,
    "ignore");
  assert.equal(actionFor({ ...base, type: "CANCELLATION", product_id: "plus_monthly", cancel_reason: "CUSTOMER_SUPPORT" }).kind,
    "plusEnd");
});

test("top-ups add their images; a refunded one takes them back", () => {
  assert.deepEqual(actionFor({ ...base, type: "NON_RENEWING_PURCHASE", product_id: "topup_60" }),
    { kind: "topup", uid: "uid123", amount: 60, eventId: "ev1" });
  assert.deepEqual(actionFor({ ...base, type: "CANCELLATION", product_id: "topup_20", cancel_reason: "CUSTOMER_SUPPORT" }),
    { kind: "topupRefund", uid: "uid123", amount: 20, eventId: "ev1" });
});

test("test events and unknown products do nothing", () => {
  assert.equal(actionFor({ type: "TEST" }).kind, "ignore");
  assert.equal(actionFor({ ...base, type: "INITIAL_PURCHASE", product_id: "something_else" }).kind, "ignore");
  assert.equal(actionFor({ app_user_id: "uid", type: "RENEWAL", product_id: "plus_monthly" }).kind, "ignore"); // no id
});

test("a month on keeps the day, or the month's last day", () => {
  assert.equal(new Date(addMonth(Date.UTC(2026, 0, 15))).toISOString().slice(0, 10), "2026-02-15");
  assert.equal(new Date(addMonth(Date.UTC(2026, 0, 31))).toISOString().slice(0, 10), "2026-02-28");
  assert.equal(new Date(addMonth(Date.UTC(2026, 11, 31))).toISOString().slice(0, 10), "2027-01-31");
});

test("the yearly plan refills each month while active", () => {
  const start = Date.UTC(2026, 0, 10);
  const year = Date.UTC(2027, 0, 10);
  assert.equal(monthlyRefillDue(year, start, Date.UTC(2026, 1, 5)), null); // not a month yet
  assert.equal(monthlyRefillDue(year, start, Date.UTC(2026, 1, 10)), Date.UTC(2026, 1, 10));
  // three months on: counts from the latest month
  assert.equal(monthlyRefillDue(year, start, Date.UTC(2026, 3, 20)), Date.UTC(2026, 3, 10));
  // lapsed: nothing
  assert.equal(monthlyRefillDue(Date.UTC(2026, 1, 1), start, Date.UTC(2026, 2, 20)), null);
});
