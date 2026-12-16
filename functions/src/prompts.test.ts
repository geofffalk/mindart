import { test } from "node:test";
import assert from "node:assert/strict";
import { briefPrompt, figureOf, imagePrompt, styleOf, tweakBriefPrompt, tweakPrompt } from "./prompts";

test("the image keeps the colours they chose, followed closely or loosely", () => {
  for (const follow of ["closely", "loosely"] as const) {
    const p = imagePrompt(follow, "a sunrise");
    assert.match(p, /Keep the colours they chose/);
    assert.match(p, /don't swap them for other colours/);
    assert.match(p, /a dark background stays dark; don't put the image on white/);
    assert.match(p, /art-therapy practice/);
  }
  assert.match(briefPrompt(1, false), /Name the colours they used/);
  assert.match(tweakPrompt("add a moon"), /including its colours and background unless the change is about them/);
});

test("a spoken change becomes one instruction", () => {
  assert.match(tweakBriefPrompt(false), /in a voice note\./);
  assert.match(tweakBriefPrompt(true), /voice note and a written note/);
  assert.match(tweakBriefPrompt(false), /Reply with the instruction only/);
});

test("the chosen rendering style, hand-drawn by default", () => {
  assert.match(imagePrompt("closely", undefined, "cartoon"), /cartoon illustration/);
  assert.match(imagePrompt("closely", undefined, "photographic"), /photographic image/);
  assert.match(imagePrompt("closely"), /hand-drawn artwork/);
  assert.equal(styleOf("painting"), "painting");
  assert.equal(styleOf("nonsense"), "handDrawn");
});

test("a central person is shown as the gender of the figure they use", () => {
  assert.match(imagePrompt("closely", undefined, "painting", "woman"), /show that person as a woman/);
  assert.match(imagePrompt("closely", undefined, "painting", "man"), /uses a male figure/);
  assert.doesNotMatch(imagePrompt("closely"), /figure for themselves/);
  assert.equal(figureOf("man"), "man");
  assert.equal(figureOf("other"), undefined);
});
