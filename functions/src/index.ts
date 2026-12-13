// Mind Art "AI enhance": the app calls these with the person's drawing (and
// optionally their voice note and a note); the Gemini key stays here, and
// credits are only ever counted here.
//
// Firestore:
//   users/{uid}   { credits, createdAt }      (written only by these functions)
//   jobs/{jobId}  { uid, interactionId, aspectRatio, parent?, turns, createdAt }  (one per image)
// No drawing, voice note or text is stored.

import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall, CallableRequest } from "firebase-functions/v2/https";
import { defineBoolean, defineInt, defineSecret, defineString } from "firebase-functions/params";
import { logger } from "firebase-functions";
import { Block, closestAspectRatio, GeminiError, interact, InteractionResult } from "./gemini";
import { briefPrompt, Follow, imagePrompt, tweakPrompt } from "./prompts";
import { AiConfig, bundledConfig, contextText, imageInput, previousRule, previousRulesForApp } from "./context";

initializeApp();
const db = getFirestore();

const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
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

function uidOf(req: CallableRequest): string {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign-in needed");
  return uid;
}

/** Credits now, giving a new person their free allowance. */
async function balance(uid: string): Promise<number> {
  const ref = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) return (snap.get("credits") as number) ?? 0;
    const credits = FREE_CREDITS.value();
    tx.set(ref, { credits, createdAt: FieldValue.serverTimestamp() });
    return credits;
  });
}

/** Takes one credit, or refuses if there are none. Returns what's left. */
async function spend(uid: string): Promise<number> {
  await balance(uid);
  const ref = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const credits = ((await tx.get(ref)).get("credits") as number) ?? 0;
    if (credits < 1) throw new HttpsError("resource-exhausted", "No credits left");
    tx.update(ref, { credits: credits - 1 });
    return credits - 1;
  });
}

async function refund(uid: string): Promise<void> {
  await db.collection("users").doc(uid).update({ credits: FieldValue.increment(1) });
}

/** Spends a credit on [work]; gives it back if the work fails. */
async function withCredit<T>(uid: string, work: () => Promise<T>): Promise<T & { credits: number }> {
  const left = await spend(uid);
  try {
    return { ...(await work()), credits: left };
  } catch (e) {
    await refund(uid);
    logger.warn("AI enhance failed, credit refunded", { uid, error: String(e) });
    if (e instanceof HttpsError) throw e;
    if (e instanceof GeminiError && e.blocked) {
      throw new HttpsError("failed-precondition", "This couldn't be made into an image. Try different words.");
    }
    throw new HttpsError("unavailable", "The image couldn't be made just now. Your credit has been returned.");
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
export const aiCredits = onCall(options, async (req) => ({
  credits: await balance(uidOf(req)),
  previous: previousRulesForApp(await aiConfig()),
}));

interface CreateData {
  image: string; // base64 PNG
  width: number;
  height: number;
  audios?: string[]; // base64 AAC voice notes
  audio?: string; // (one note: older app builds)
  audioMimeType?: string;
  text?: string;
  follow: Follow;
  meditationId?: number; // -1 free drawing, -2 an AI image
  label?: string; // the drawing's name in its meditation, e.g. Feet, Before, After
  previousDrawing?: string; // base64 PNG: an earlier drawing it may follow on from
  previousAiImage?: string; // base64 PNG: the image made from that earlier drawing
}

/** Makes a new image from a drawing (1 credit). */
export const aiCreate = onCall(options, async (req: CallableRequest<CreateData>) => {
  const uid = uidOf(req);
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

  return withCredit(uid, async () => {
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
        prompt: imagePrompt(follow, brief),
        rule,
        previousDrawing: png(d.previousDrawing),
        previousAiImage: png(d.previousAiImage),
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
  instruction: string;
}

/** Changes one of the images made, keeping its context (1 credit). */
export const aiTweak = onCall(options, async (req: CallableRequest<TweakData>) => {
  const uid = uidOf(req);
  const instruction = typeof req.data?.instruction === "string" ? req.data.instruction.trim().slice(0, MAX_TEXT) : "";
  if (!instruction) throw new HttpsError("invalid-argument", "Say what should change");
  const ref = db.collection("jobs").doc(String(req.data?.jobId ?? ""));
  const job = await ref.get();
  if (!job.exists || job.get("uid") !== uid) throw new HttpsError("not-found", "Unknown image");
  const previous = job.get("interactionId") as string | null;
  // changes keep the drawing's shape
  const aspectRatio = (job.get("aspectRatio") as string | undefined) ?? "1:1";
  if (!previous) throw new HttpsError("failed-precondition", "This image can't be changed further");

  return withCredit(uid, async () => {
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
    return { jobId: next.id, ...out };
  });
});
