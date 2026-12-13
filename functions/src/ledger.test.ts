import { test } from "node:test";
import assert from "node:assert/strict";
import { applyGrant, balancesOf, isFreeAccount, refundOne, spendOne, total } from "./ledger";

test("spends trial, then monthly, then top-up", () => {
  let b = { trial: 1, monthly: 1, topup: 1 };
  const from: string[] = [];
  for (let i = 0; i < 3; i++) {
    const r = spendOne(b)!;
    from.push(r.from);
    b = r.balances;
  }
  assert.deepEqual(from, ["trial", "monthly", "topup"]);
  assert.equal(spendOne(b), null);
  assert.deepEqual(refundOne(b, "monthly"), { trial: 0, monthly: 1, topup: 0 });
});

test("renewal sets the monthly allowance; top-ups add and never expire", () => {
  let b = { trial: 0, monthly: 7, topup: 5 };
  b = applyGrant(b, "monthly", 40);
  assert.equal(b.monthly, 40); // not 47: no roll-over
  b = applyGrant(b, "topup", 20);
  assert.equal(b.topup, 25);
  b = applyGrant(b, "monthlyEnd", 0);
  assert.deepEqual(b, { trial: 0, monthly: 0, topup: 25 });
  assert.equal(applyGrant(b, "topupRefund", 60).topup, 0);
  assert.equal(total(applyGrant(b, "trial", 3)), 28);
});

test("old single-credit documents read as trial", () => {
  assert.deepEqual(balancesOf({ credits: 4 }), { trial: 4, monthly: 0, topup: 0 });
  assert.deepEqual(balancesOf(undefined), { trial: 0, monthly: 0, topup: 0 });
});

test("free accounts: by uid, or by verified email (any case)", () => {
  const free = { emails: ["Owner@Example.com"], uids: ["apple-relay-uid"] };
  assert.ok(isFreeAccount(free, { uid: "x", email: "owner@example.com", emailVerified: true }));
  assert.ok(!isFreeAccount(free, { uid: "x", email: "owner@example.com", emailVerified: false }));
  assert.ok(isFreeAccount(free, { uid: "apple-relay-uid" }));
  assert.ok(!isFreeAccount(free, { uid: "someone", email: "other@example.com", emailVerified: true }));
  assert.ok(!isFreeAccount(undefined, { uid: "x" }));
});
