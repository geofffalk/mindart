// Gemini Developer API, through the Interactions endpoint (the one Google's
// image docs use; follow-up turns name the previous interaction instead of
// re-sending images). Pure: fetch is injected so it can be tested.

export const API_URL = "https://generativelanguage.googleapis.com/v1beta/interactions";
export const API_REVISION = "2026-05-20";

export type Block =
  | { type: "text"; text: string }
  | { type: "image"; mime_type: string; data: string }
  | { type: "audio"; mime_type: string; data: string };

export interface InteractionRequest {
  model: string;
  input: Block[];
  response_format?: unknown;
  previous_interaction_id?: string;
}

export interface InteractionResult {
  id?: string;
  text: string;
  image?: { mimeType: string; data: string };
}

export type Fetch = (url: string, init: {
  method: string; headers: Record<string, string>; body: string;
}) => Promise<{ ok: boolean; status: number; text(): Promise<string> }>;

export class GeminiError extends Error {
  constructor(message: string, readonly status?: number, readonly blocked = false) {
    super(message);
  }
}

/** Sends one interaction and returns its id, text and (first) image. */
export async function interact(apiKey: string, req: InteractionRequest, fetcher: Fetch): Promise<InteractionResult> {
  const res = await fetcher(API_URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-goog-api-key": apiKey,
      "Api-Revision": API_REVISION,
    },
    body: JSON.stringify(req),
  });
  const body = await res.text();
  if (!res.ok) {
    throw new GeminiError(`Gemini ${res.status}: ${body.slice(0, 500)}`, res.status);
  }
  return parseInteraction(JSON.parse(body));
}

/**
 * Reads an interaction response. The docs show the result as output_image /
 * output_text, or as image and text blocks inside steps; this looks
 * everywhere for them rather than relying on one shape.
 */
export function parseInteraction(json: any): InteractionResult {
  const texts: string[] = [];
  let image: InteractionResult["image"];
  const seen = new Set<any>();
  const visit = (node: any, key?: string) => {
    if (node == null || typeof node !== "object" || seen.has(node)) return;
    // the request echoed back (if it ever is) must not count as output
    if (key === "input") return;
    seen.add(node);
    if (Array.isArray(node)) {
      node.forEach((n) => visit(n));
      return;
    }
    const data = node.data ?? node.inline_data?.data ?? node.inlineData?.data;
    const mime = node.mime_type ?? node.mimeType ?? node.inline_data?.mime_type ?? node.inlineData?.mimeType;
    const isImage = node.type === "image" || node.type === "output_image" ||
      (typeof mime === "string" && mime.startsWith("image/"));
    if (!image && isImage && typeof data === "string" && data.length > 0) {
      image = { mimeType: typeof mime === "string" ? mime : "image/png", data };
    }
    if ((node.type === "text" || node.type === "output_text") && typeof node.text === "string") {
      texts.push(node.text);
    }
    for (const [k, v] of Object.entries(node)) visit(v, k);
  };
  if (typeof json?.output_text === "string") texts.push(json.output_text);
  visit(json);
  const blocked = json?.status === "blocked" || json?.prompt_feedback?.block_reason;
  if (blocked && !image) throw new GeminiError("The request was blocked by Gemini's safety filters", 400, true);
  return { id: json?.id ?? json?.name, text: texts.join("\n").trim(), image };
}

/** Gemini's aspect ratios; the drawing gets the closest. */
export const ASPECT_RATIOS = ["1:1", "2:3", "3:2", "3:4", "4:3", "4:5", "5:4", "9:16", "16:9"];

export function closestAspectRatio(width: number, height: number): string {
  if (!(width > 0 && height > 0)) return "1:1";
  const r = Math.log(width / height);
  let best = "1:1";
  let bestDiff = Infinity;
  for (const a of ASPECT_RATIOS) {
    const [w, h] = a.split(":").map(Number);
    const d = Math.abs(Math.log(w / h) - r);
    if (d < bestDiff) { bestDiff = d; best = a; }
  }
  return best;
}
