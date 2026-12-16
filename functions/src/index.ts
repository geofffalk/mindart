// Mind Art "AI enhance": the app calls these with the person's drawing (and
// optionally their voice note and a note); the Gemini key stays here, and
// credits are only ever counted here.
//
// Firestore:
//   users/{uid}   { trial, monthly, topup, createdAt, plusUntil?, monthlyFrom? }   (written only by these functions;
//                 plusUntil/monthlyFrom: the Plus subscription's end and its allowance's last refill, ms)
//   grants/{eventId}  { uid, kind, amount, at }      (each payment event once)
//   usage/{id}    { uid, kind, free, ok, model, at }   (one per image, for costs)
//   config/free   { emails, uids }   (accounts that pay nothing; edited in the console)
//   config/ai     { json }           (optional override of ai-config.json)
//   jobs/{jobId}  { uid, interactionId, aspectRatio, parent?, turns, createdAt }  (one per image)
// No drawing, voice note or text is stored.

import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { HttpsError, onCall, onRequest, CallableRequest } from "firebase-functions/v2/https";
import { defineBoolean, defineInt, defineSecret, defineString } from "firebase-functions/params";
import { logger } from "firebase-functions";
import { Block, closestAspectRatio, GeminiError, interact, InteractionResult } from "./gemini";
import { briefPrompt, figureOf, Follow, imagePrompt, styleOf, tweakBriefPrompt, tweakPrompt } from "./prompts";
import { AiConfig, bundledConfig, contextText, imageInput, previousRule, previousRulesForApp } from "./context";
import { applyGrant, Balances, balancesOf, Bucket, GrantKind, isFreeAccount, refundOne, spendOne, total } from "./ledger";
import { actionFor, MONTHLY_ALLOWANCE, monthlyRefillDue, RcEvent } from "./revenuecat";

initializeApp();
const db = getFirestore();

const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
// the password RevenueCat sends with each webhook (set in both places)
const REVENUECAT_WEBHOOK_AUTH = defineSecret("REVENUECAT_WEBHOOK_AUTH");
const IMAGE_MODEL = defineString("IMAGE_MODEL", { default: "gemini-nano-banana-3" });
const BRIEF_MODEL = defineString("BRIEF_MODEL", { default: "gemini-4-hydrogen" });
const FREE_CREDITS = defineInt("FREE_CREDITS", { default: 10 });
const ENFORCE_APP_CHECK = defineBoolean("ENFORCE_APP_CHECK", { default: false });

const options = {
  region: "europe-west2",
  secrets: [GEMINI_API_KEY],
  enforceAppCheck: ENFORCE_APP_CHECK,
  timeoutSeconds: 180,
  memory: "512MiB" as const,
};

const MAX_IMAGE_B64 = 8_000_000; // ~6 MB PNG
const MAX_AUDIO_B64 = 6_000_000; // all notes together: several minutes of AAC
const MAX_TEXT = 1000;

interface User {
  uid: string;
  email?: string;
  emailVerified?: boolean;
}

/** The signed-in person. AI needs a real account (Google, Apple or a verified email), not an anonymous one. */
function userOf(req: CallableRequest): User {
  const auth = req.auth;
  if (!auth?.uid) throw new HttpsError("unauthenticated", "Sign-in needed");
  if (auth.token.firebase?.sign_in_provider === "anonymous") {
    throw new HttpsError("unauthenticated", "Please sign in with Google, Apple or email");
  }
  // email sign-ups must confirm their address first (no throwaway trials)
  if (auth.token.firebase?.sign_in_provider === "password" && auth.token.email_verified !== true) {
    throw new HttpsError("permission-denied", "Please verify your email address first");
  }
  return { uid: auth.uid, email: auth.token.email, emailVerified: auth.token.email_verified };
}

/**
 * Accounts that make images free (the owner and chosen people): the
 * Firestore document config/free { emails: [...], uids: [...] }, edited in
 * the console. Emails count only when verified; Apple "Hide my email"
 * accounts need their uid listed. Re-read at most every minute.
 */
let freeCache: { at: number; data: Record<string, unknown> | undefined } | undefined;
async function isFree(user: User): Promise<boolean> {
  if (!freeCache || Date.now() - freeCache.at > 60_000) {
    let data: Record<string, unknown> | undefined;
    try {
      data = (await db.collection("config").doc("free").get()).data();
    } catch (e) {
      logger.warn("config/free unreadable", { error: String(e) });
    }
    freeCache = { at: Date.now(), data };
  }
  return isFreeAccount(freeCache.data, user);
}

const userRef = (uid: string) => db.collection("users").doc(uid);

/** The balances now, giving a new account its free trial (and Plus its monthly refill). */
async function balances(uid: string): Promise<Balances> {
  const ref = userRef(uid);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) {
      const data = snap.data()!;
      const due = monthlyRefillDue(data.plusUntil as number | undefined, data.monthlyFrom as number | undefined, Date.now());
      if (due == null) return balancesOf(data);
      // a month of Plus has passed (the yearly plan): its allowance is set afresh
      const b = applyGrant(balancesOf(data), "monthly", MONTHLY_ALLOWANCE);
      tx.set(ref, { ...b, monthlyFrom: due }, { merge: true });
      return b;
    }
    const b: Balances = { trial: FREE_CREDITS.value(), monthly: 0, topup: 0 };
    tx.set(ref, { ...b, createdAt: FieldValue.serverTimestamp() });
    return b;
  });
}

/** Takes one credit (trial, then monthly, then top-up), or refuses. */
async function spend(uid: string): Promise<{ left: Balances; from: Bucket }> {
  await balances(uid);
  return db.runTransaction(async (tx) => {
    const ref = userRef(uid);
    const r = spendOne(balancesOf((await tx.get(ref)).data()));
    if (!r) throw new HttpsError("resource-exhausted", "No credits left");
    tx.set(ref, { ...r.balances, credits: FieldValue.delete() }, { merge: true });
    return { left: r.balances, from: r.from };
  });
}

async function refund(uid: string, from: Bucket): Promise<void> {
  await db.runTransaction(async (tx) => {
    const ref = userRef(uid);
    tx.set(ref, refundOne(balancesOf((await tx.get(ref)).data()), from), { merge: true });
  });
}

/**
 * Adds or sets credits for a payment event, once per [eventId] (payment
 * webhooks retry). Used by the payments webhook, and for gifts.
 */
export async function grant(uid: string, kind: GrantKind, amount: number, eventId: string): Promise<boolean> {
  await balances(uid);
  return db.runTransaction(async (tx) => {
    const seen = db.collection("grants").doc(eventId);
    if ((await tx.get(seen)).exists) return false;
    const ref = userRef(uid);
    const b = applyGrant(balancesOf((await tx.get(ref)).data()), kind, amount);
    tx.set(ref, b, { merge: true });
    tx.set(seen, { uid, kind, amount, at: FieldValue.serverTimestamp() });
    return true;
  });
}

/**
 * Applies a RevenueCat event once (webhooks retry): Plus starting or
 * renewing sets the monthly allowance and when Plus ends; a plan change only
 * moves the end; Plus ending takes the allowance away; top-ups add (or, if
 * refunded, take back) their images.
 */
async function applyPurchase(e: RcEvent): Promise<string> {
  const a = actionFor(e);
  if (a.kind === "ignore") return `ignored: ${a.reason}`;
  await balances(a.uid);
  const ref = userRef(a.uid);
  const seen = db.collection("grants").doc(`rc_${a.eventId}`);
  return db.runTransaction(async (tx) => {
    if ((await tx.get(seen)).exists) return "already applied";
    let b = balancesOf((await tx.get(ref)).data());
    const extra: Record<string, unknown> = {};
    let kind: GrantKind | null = null;
    let amount = 0;
    switch (a.kind) {
      case "plusStart":
        kind = "monthly";
        amount = MONTHLY_ALLOWANCE;
        extra.plusUntil = a.until ?? FieldValue.delete();
        extra.monthlyFrom = Date.now();
        break;
      case "plusUpdate":
        extra.plusUntil = a.until ?? FieldValue.delete();
        break;
      case "plusEnd":
        kind = "monthlyEnd";
        extra.plusUntil = FieldValue.delete();
        extra.monthlyFrom = FieldValue.delete();
        break;
      case "topup":
        kind = "topup";
        amount = a.amount;
        break;
      case "topupRefund":
        kind = "topupRefund";
        amount = a.amount;
        break;
    }
    if (kind) b = applyGrant(b, kind, amount);
    tx.set(ref, { ...b, ...extra }, { merge: true });
    tx.set(seen, { uid: a.uid, kind: a.kind, amount, at: FieldValue.serverTimestamp() });
    return a.kind;
  });
}

/**
 * RevenueCat's webhook: every purchase, renewal, expiry and refund. Checked
 * against the shared password; answered 200 once applied (or ignored), 500
 * on a failure so RevenueCat tries again.
 */
export const revenueCatWebhook = onRequest(
  { region: "europe-west2", secrets: [REVENUECAT_WEBHOOK_AUTH], timeoutSeconds: 30 },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).send("POST only");
      return;
    }
    const secret = REVENUECAT_WEBHOOK_AUTH.value();
    const auth = req.get("authorization") ?? "";
    if (!secret || (auth !== secret && auth !== `Bearer ${secret}`)) {
      res.status(401).send("unauthorised");
      return;
    }
    const event = (req.body?.event ?? {}) as RcEvent;
    try {
      const result = await applyPurchase(event);
      logger.info("revenuecat", { type: event.type, product: event.product_id, result });
      res.status(200).send(result);
    } catch (e) {
      logger.error("revenuecat failed", { type: event.type, error: String(e) });
      res.status(500).send("failed");
    }
  },
);

/** One line per image made, to see usage and cost (no content). */
function logUsage(uid: string, kind: "create" | "tweak", free: boolean, ok: boolean) {
  db.collection("usage").add({
    uid, kind, free, ok, model: IMAGE_MODEL.value(), at: FieldValue.serverTimestamp(),
  }).catch((e) => logger.warn("usage log failed", { error: String(e) }));
}

/**
 * Runs [work], paying one credit for it (given back if it fails). Free
 * accounts pay nothing. Returns what's left (null = unlimited).
 */
async function withCredit<T>(user: User, kind: "create" | "tweak", work: () => Promise<T>):
    Promise<T & { credits: number | null }> {
  const free = await isFree(user);
  const paid = free ? undefined : await spend(user.uid);
  try {
    const out = await work();
    logUsage(user.uid, kind, free, true);
    return { ...out, credits: paid ? total(paid.left) : null };
  } catch (e) {
    if (paid) await refund(user.uid, paid.from);
    logUsage(user.uid, kind, free, false);
    logger.warn("AI enhance failed" + (paid ? ", credit refunded" : ""), { uid: user.uid, error: String(e) });
    if (e instanceof HttpsError) throw e;
    if (e instanceof GeminiError && e.blocked) {
      throw new HttpsError("failed-precondition", "This couldn't be made into an image. Try different words.");
    }
    throw new HttpsError("unavailable", "The image couldn't be made just now." + (paid ? " Your credit has been returned." : ""));
  }
}

function imageOf(result: InteractionResult) {
  if (!result.image) {
    throw new GeminiError(`No image returned${result.text ? `: ${result.text.slice(0, 200)}` : ""}`, 400, true);
  }
  return { image: result.image.data, mimeType: result.image.mimeType };
}

const fetcher = (url: string, init: any) => fetch(url, init);

/**
 * The context config: functions/ai-config.json, or, if present, the JSON in
 * the Firestore document config/ai (field "json"), so it can be changed
 * without redeploying. Re-read at most every 5 minutes.
 */
let configCache: { at: number; config: AiConfig } | undefined;
async function aiConfig(): Promise<AiConfig> {
  if (configCache && Date.now() - configCache.at < 5 * 60_000) return configCache.config;
  let config = bundledConfig();
  try {
    const doc = await db.collection("config").doc("ai").get();
    const json = doc.exists ? doc.get("json") : undefined;
    if (typeof json === "string" && json.trim()) config = JSON.parse(json);
  } catch (e) {
    logger.warn("config/ai unreadable; using the bundled config", { error: String(e) });
  }
  configCache = { at: Date.now(), config };
  return config;
}

/**
 * How many credits the person has, and which drawings should bring an
 * earlier one with them (so the app knows what to attach).
 */
export const aiCredits = onCall(options, async (req) => {
  const user = userOf(req);
  const free = await isFree(user);
  const b = await balances(user.uid);
  const plusUntil = (await userRef(user.uid).get()).data()?.plusUntil as number | undefined;
  return {
    credits: free ? null : total(b), // null = unlimited
    unlimited: free,
    // Plus active (top-ups are for subscribers)
    plus: typeof plusUntil === "number" && plusUntil > Date.now(),
    trial: b.trial,
    monthly: b.monthly,
    topup: b.topup,
    previous: previousRulesForApp(await aiConfig()),
  };
});

interface CreateData {
  image: string; // base64 PNG
  width: number;
  height: number;
  audios?: string[]; // base64 AAC voice notes
  audio?: string; // (one note: older app builds)
  audioMimeType?: string;
  text?: string;
  follow: Follow;
  style?: string; // how it's rendered: handDrawn, painting, photographic, cartoon
  figure?: string; // the body figure they use in the app: woman or man
  meditationId?: number; // -1 free drawing, -2 an AI image
  label?: string; // the drawing's name in its meditation, e.g. Feet, Before, After
  previousDrawing?: string; // base64 PNG: an earlier drawing it may follow on from
  previousAiImage?: string; // base64 PNG: the image made from that earlier drawing
  lastRound?: string; // base64 PNG: the image kept last round, since painted over
}

/** Makes a new image from a drawing (1 credit). */
export const aiCreate = onCall(options, async (req: CallableRequest<CreateData>) => {
  const user = userOf(req);
  const uid = user.uid;
  const d = req.data ?? ({} as CreateData);
  if (typeof d.image !== "string" || d.image.length === 0 || d.image.length > MAX_IMAGE_B64) {
    throw new HttpsError("invalid-argument", "Drawing missing or too large");
  }
  const audios = [...(Array.isArray(d.audios) ? d.audios : []), ...(d.audio != null ? [d.audio] : [])];
  if (audios.some((a) => typeof a !== "string" || a.length === 0) ||
      audios.reduce((n, a) => n + String(a).length, 0) > MAX_AUDIO_B64 || audios.length > 10) {
    throw new HttpsError("invalid-argument", "Voice notes too long");
  }
  const text = typeof d.text === "string" ? d.text.trim().slice(0, MAX_TEXT) : "";
  const follow: Follow = d.follow === "loosely" ? "loosely" : "closely";
  const key = GEMINI_API_KEY.value();
  const drawing: Block = { type: "image", mime_type: "image/png", data: d.image };
  const aspectRatio = closestAspectRatio(d.width, d.height);
  const config = await aiConfig();
  const meditationId = typeof d.meditationId === "number" ? d.meditationId : undefined;
  const label = typeof d.label === "string" ? d.label.slice(0, 100) : undefined;
  const context = contextText(config, meditationId, label);
  const rule = previousRule(config, meditationId, label);
  const png = (b: unknown) =>
    typeof b === "string" && b.length > 0 && b.length <= MAX_IMAGE_B64
      ? { type: "image" as const, mime_type: "image/png", data: b } : undefined;

  return withCredit(user, "create", async () => {
    // A voice note can't go to the image model: a text model listens to it
    // (with the drawing and any note) and writes the brief.
    let brief: string | undefined = text || undefined;
    if (audios.length > 0) {
      const input: Block[] = [
        ...(context ? [{ type: "text" as const, text: context }] : []),
        { type: "text", text: briefPrompt(audios.length, !!text) }, drawing,
        ...audios.map((a): Block => ({ type: "audio", mime_type: d.audioMimeType || "audio/aac", data: a }))];
      if (text) input.push({ type: "text", text: `Their written note: ${text}` });
      brief = (await interact(key, { model: BRIEF_MODEL.value(), input }, fetcher)).text || brief;
    }
    const result = await interact(key, {
      model: IMAGE_MODEL.value(),
      input: imageInput({
        context,
        drawing,
        prompt: imagePrompt(follow, brief, styleOf(d.style), figureOf(d.figure)),
        rule,
        previousDrawing: png(d.previousDrawing),
        previousAiImage: png(d.previousAiImage),
        lastRound: png(d.lastRound),
      }),
      response_format: {
        type: "image",
        mime_type: "image/png",
        aspect_ratio: aspectRatio,
      },
    }, fetcher);
    const out = imageOf(result);
    const job = await db.collection("jobs").add({
      uid,
      interactionId: result.id ?? null,
      aspectRatio,
      turns: 1,
      createdAt: FieldValue.serverTimestamp(),
    });
    return { jobId: job.id, brief: audios.length > 0 ? brief : undefined, ...out };
  });
});

interface TweakData {
  jobId: string;
  instruction?: string;
  audio?: string; // base64 AAC: the change, spoken
  audioMimeType?: string;
}

/** Changes one of the images made, keeping its context (1 credit). */
export const aiTweak = onCall(options, async (req: CallableRequest<TweakData>) => {
  const user = userOf(req);
  const uid = user.uid;
  const typed = typeof req.data?.instruction === "string" ? req.data.instruction.trim().slice(0, MAX_TEXT) : "";
  const audio = typeof req.data?.audio === "string" && req.data.audio.length > 0 ? req.data.audio : undefined;
  if (audio && audio.length > MAX_AUDIO_B64) throw new HttpsError("invalid-argument", "Voice note too long");
  if (!typed && !audio) throw new HttpsError("invalid-argument", "Say what should change");
  const ref = db.collection("jobs").doc(String(req.data?.jobId ?? ""));
  const job = await ref.get();
  if (!job.exists || job.get("uid") !== uid) throw new HttpsError("not-found", "Unknown image");
  const previous = job.get("interactionId") as string | null;
  // changes keep the drawing's shape
  const aspectRatio = (job.get("aspectRatio") as string | undefined) ?? "1:1";
  if (!previous) throw new HttpsError("failed-precondition", "This image can't be changed further");

  return withCredit(user, "tweak", async () => {
    // a spoken change: a text model listens and writes the instruction
    let instruction = typed;
    if (audio) {
      const input: Block[] = [
        { type: "text", text: tweakBriefPrompt(!!typed) },
        { type: "audio", mime_type: req.data?.audioMimeType || "audio/aac", data: audio },
        ...(typed ? [{ type: "text" as const, text: `Their written note: ${typed}` }] : []),
      ];
      instruction = (await interact(GEMINI_API_KEY.value(), { model: BRIEF_MODEL.value(), input }, fetcher)).text?.trim() ||
        typed;
      if (!instruction) throw new HttpsError("invalid-argument", "The voice note couldn't be understood");
    }
    const result = await interact(GEMINI_API_KEY.value(), {
      model: IMAGE_MODEL.value(),
      previous_interaction_id: previous,
      input: [{ type: "text", text: tweakPrompt(instruction) }],
      response_format: { type: "image", mime_type: "image/png", aspect_ratio: aspectRatio },
    }, fetcher);
    const out = imageOf(result);
    // each image is a job of its own, so a later change can start from any
    // of them, not only the newest
    const next = await db.collection("jobs").add({
      uid,
      interactionId: result.id ?? null,
      parent: ref.id,
      aspectRatio,
      turns: ((job.get("turns") as number) ?? 1) + 1,
      createdAt: FieldValue.serverTimestamp(),
    });
    return { jobId: next.id, instruction: audio ? instruction : undefined, ...out };
  });
});

/**
 * Deletes the person's account and everything kept about it: balances,
 * image jobs, usage lines and the sign-in itself (both stores require
 * in-app account deletion). Payment records (grants) keep only the event.
 */
export const aiDeleteAccount = onCall(options, async (req) => {
  const auth = req.auth;
  if (!auth?.uid) throw new HttpsError("unauthenticated", "Sign-in needed");
  const uid = auth.uid;
  for (const col of ["jobs", "usage", "grants"]) {
    const snap = await db.collection(col).where("uid", "==", uid).get();
    for (let i = 0; i < snap.docs.length; i += 400) {
      const batch = db.batch();
      for (const d of snap.docs.slice(i, i + 400)) {
        if (col === "grants") batch.update(d.ref, { uid: FieldValue.delete() });
        else batch.delete(d.ref);
      }
      await batch.commit();
    }
  }
  await userRef(uid).delete();
  await getAuth().deleteUser(uid);
  return { deleted: true };
});
