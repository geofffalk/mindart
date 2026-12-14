import { test } from "node:test";
import assert from "node:assert/strict";
import { closestAspectRatio, GeminiError, interact, parseInteraction } from "./gemini";
import { briefPrompt, imagePrompt } from "./prompts";

test("finds the image in output_image", () => {
  const r = parseInteraction({ id: "int_1", output_image: { type: "image", mime_type: "image/png", data: "AAA" } });
  assert.equal(r.id, "int_1");
  assert.deepEqual(r.image, { mimeType: "image/png", data: "AAA" });
});

test("finds image and text blocks inside steps, ignoring the echoed input", () => {
  const r = parseInteraction({
    id: "int_2",
    input: [{ type: "image", mime_type: "image/png", data: "INPUT" }],
    steps: [{ content: [{ type: "text", text: "Here you go" }, { type: "image", mime_type: "image/jpeg", data: "OUT" }] }],
  });
  assert.equal(r.image?.data, "OUT");
  assert.equal(r.image?.mimeType, "image/jpeg");
  assert.equal(r.text, "Here you go");
});

test("reads generateContent-style inline data too", () => {
  const r = parseInteraction({ candidates: [{ content: { parts: [{ inlineData: { mimeType: "image/png", data: "X" } }] } }] });
  assert.equal(r.image?.data, "X");
});

test("text-only answer", () => {
  const r = parseInteraction({ id: "t", output_text: "A calm lake at dawn" });
  assert.equal(r.text, "A calm lake at dawn");
  assert.equal(r.image, undefined);
});

test("blocked without an image throws", () => {
  assert.throws(() => parseInteraction({ status: "blocked" }), (e: any) => e instanceof GeminiError && e.blocked);
});

test("aspect ratio picks the closest", () => {
  assert.equal(closestAspectRatio(1000, 1000), "1:1");
  assert.equal(closestAspectRatio(1080, 1920), "9:16");
  assert.equal(closestAspectRatio(600, 780), "3:4");
  assert.equal(closestAspectRatio(0, 10), "1:1");
});

test("interact sends key and revision headers and reports HTTP errors", async () => {
  let seen: any;
  const ok = await interact("k", { model: "m", input: [] }, async (url, init) => {
    seen = { url, init };
    return { ok: true, status: 200, text: async () => JSON.stringify({ id: "i", output_text: "hi" }) };
  });
  assert.equal(ok.text, "hi");
  assert.equal(seen.init.headers["x-goog-api-key"], "k");
  assert.ok(seen.init.headers["Api-Revision"]);
  await assert.rejects(
    interact("k", { model: "m", input: [] }, async () => ({ ok: false, status: 429, text: async () => "slow down" })),
    (e: any) => e instanceof GeminiError && e.status === 429,
  );
});

test("prompts", () => {
  assert.match(imagePrompt("closely"), /keep its composition/);
  assert.match(imagePrompt("loosely", "a heron"), /Reinterpret[\s\S]*a heron/);
  assert.match(briefPrompt(1, true), /a voice note and a written note/);
  assert.match(briefPrompt(3, false), /3 voice notes/);
});

import { contextText, imageInput, previousRule, previousRulesForApp, bundledConfig } from "./context";

test("body scan context names the area and asks for care", () => {
  const c = bundledConfig();
  const t = contextText(c, 2, "Solar Plexus");
  assert.match(t, /Body Scan/);
  assert.match(t, /area: Solar Plexus/);
  assert.match(t, /therapeutic drawing/);
  assert.equal(contextText(c, -1, "My Drawing"), ""); // free drawing: none
});

test("transformation After brings the Before drawing and its image", () => {
  const c = bundledConfig();
  assert.ok(previousRule(c, 4, "After"));
  assert.ok(previousRule(c, 7, "after"));
  assert.equal(previousRule(c, 4, "Before"), undefined);
  assert.equal(previousRule(c, 5, "After"), undefined); // situational: off in the config
  assert.deepEqual(previousRulesForApp(c).map((r) => r.ids), [[4, 7]]);
  const img = (data: string) => ({ type: "image" as const, mime_type: "image/png", data });
  const input = imageInput({
    context: "ctx", drawing: img("NOW"), prompt: "p", rule: previousRule(c, 4, "After"),
    previousDrawing: img("BEFORE"), previousAiImage: img("BEFORE_AI"),
  });
  const order = input.map((b) => (b.type === "image" ? b.data : "t"));
  assert.deepEqual(order, ["t", "t", "t", "BEFORE", "t", "BEFORE_AI", "t", "NOW", "t"]);
  // no rule: just context, drawing, prompt
  assert.equal(imageInput({ context: "", drawing: img("NOW"), prompt: "p", previousDrawing: img("X") }).length, 2);
  // painted over last round's image: that image, then the picture now
  const again = imageInput({ context: "", drawing: img("NOW"), prompt: "p", lastRound: img("LAST") });
  assert.deepEqual(again.map((b) => (b.type === "image" ? b.data : "t")), ["t", "LAST", "t", "NOW", "t"]);
});
