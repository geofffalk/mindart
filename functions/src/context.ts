// Meditation context for the AI, from ai-config.json (or its Firestore
// override, config/ai). Pure apart from loading, so it can be tested.

import * as fs from "fs";
import * as path from "path";

export interface PreviousRule {
  enabled?: boolean;
  forLabels: string[];
  fromLabel: string;
  sendDrawing?: boolean;
  sendAiImage?: boolean;
  instruction?: string;
}

export interface MeditationContext {
  name: string;
  ids: number[];
  therapeutic?: boolean;
  context?: string;
  previous?: PreviousRule | null;
}

export interface AiConfig {
  therapeutic?: string;
  meditations?: MeditationContext[];
  freeDrawing?: { therapeutic?: boolean; context?: string };
}

/** The bundled file (functions/ai-config.json). */
export function bundledConfig(): AiConfig {
  return JSON.parse(fs.readFileSync(path.join(__dirname, "..", "ai-config.json"), "utf8"));
}

const norm = (s: string | undefined) => (s ?? "").trim().toLowerCase();

export function meditationFor(config: AiConfig, meditationId: number | undefined): MeditationContext | undefined {
  if (meditationId == null) return undefined;
  return config.meditations?.find((m) => m.ids.includes(meditationId));
}

/**
 * The words that set the scene for one drawing: what meditation, which
 * part, and (for therapeutic drawings) to take care. Empty for a free
 * drawing with no context configured.
 */
export function contextText(config: AiConfig, meditationId: number | undefined, label: string | undefined): string {
  const m = meditationFor(config, meditationId);
  const isFree = meditationId == null || meditationId < 0;
  const ctx = m?.context ?? (isFree ? config.freeDrawing?.context : "") ?? "";
  const therapeutic = m ? m.therapeutic !== false : config.freeDrawing?.therapeutic === true;
  const parts = [
    ctx.replace(/\{label\}/g, (label ?? "").trim() || "this part"),
    therapeutic ? config.therapeutic ?? "" : "",
  ].map((s) => s.trim()).filter(Boolean);
  return parts.join("\n\n");
}

/** The rule for sending an earlier drawing with this one, if it applies. */
export function previousRule(config: AiConfig, meditationId: number | undefined, label: string | undefined): PreviousRule | undefined {
  const rule = meditationFor(config, meditationId)?.previous;
  if (!rule || rule.enabled === false) return undefined;
  return rule.forLabels.some((l) => norm(l) === norm(label)) ? rule : undefined;
}

/** What the app needs to know to attach earlier images: enabled rules only. */
export function previousRulesForApp(config: AiConfig) {
  return (config.meditations ?? [])
    .filter((m) => m.previous && m.previous.enabled !== false)
    .map((m) => ({
      ids: m.ids,
      forLabels: m.previous!.forLabels,
      fromLabel: m.previous!.fromLabel,
      sendDrawing: m.previous!.sendDrawing !== false,
      sendAiImage: m.previous!.sendAiImage !== false,
    }));
}

type Img = { type: "image"; mime_type: string; data: string };
type Txt = { type: "text"; text: string };

/**
 * The image model's input: the scene (meditation, area, care), any earlier
 * drawing and its image (each labelled), then the drawing and the prompt.
 */
export function imageInput(opts: {
  context: string;
  drawing: Img;
  prompt: string;
  rule?: PreviousRule;
  previousDrawing?: Img;
  previousAiImage?: Img;
  /** The image kept from this drawing's previous round, which they have
   * since painted over (the drawing is that image with their new marks). */
  lastRound?: Img;
}): (Img | Txt)[] {
  const out: (Img | Txt)[] = [];
  if (opts.context) out.push({ type: "text", text: opts.context });
  const { rule } = opts;
  const prevDrawing = rule && rule.sendDrawing !== false ? opts.previousDrawing : undefined;
  const prevAi = rule && rule.sendAiImage !== false ? opts.previousAiImage : undefined;
  if (rule && (prevDrawing || prevAi)) {
    if (rule.instruction) out.push({ type: "text", text: rule.instruction });
    if (prevDrawing) out.push({ type: "text", text: `Their earlier '${rule.fromLabel}' drawing:` }, prevDrawing);
    if (prevAi) out.push({ type: "text", text: `The image made from their '${rule.fromLabel}' drawing:` }, prevAi);
    out.push({ type: "text", text: "The drawing to turn into an image now:" });
  } else if (opts.lastRound) {
    out.push(
      { type: "text", text: "The image made in their previous round. They have since painted over it; " +
        "keep its look and build on it, bringing in what they added:" },
      opts.lastRound,
      { type: "text", text: "Their picture now (that image with their new marks):" });
  }
  out.push(opts.drawing, { type: "text", text: opts.prompt });
  return out;
}
