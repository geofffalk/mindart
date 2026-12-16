// The words sent to Gemini. Kept apart so they're easy to tune.

export type Follow = "closely" | "loosely";

/** How the image is rendered (user's choice; it always follows the drawing). */
export type Style = "handDrawn" | "painting" | "photographic" | "cartoon";

const STYLE: Record<Style, string> = {
  handDrawn: "Render it as a refined hand-drawn artwork: pencil, ink and coloured pencil, with visible drawn " +
    "lines and paper texture.",
  painting: "Render it as a painting, with rich, visible brushwork, as in oil or acrylic.",
  photographic: "Render it as a photographic image: realistic light, materials and depth, as if photographed.",
  cartoon: "Render it as a cartoon illustration: clean outlines, simple shapes, flat colours with soft shading.",
};

export function styleOf(v: unknown): Style {
  return typeof v === "string" && v in STYLE ? v as Style : "handDrawn";
}

/** Asks the text model to turn drawing + voice note + note into one brief. */
export function briefPrompt(voiceNotes: number, hasText: boolean): string {
  const voice = voiceNotes === 0 ? "" : voiceNotes === 1 ? "a voice note" : `${voiceNotes} voice notes`;
  const extras = [voice, hasText ? "a written note" : ""].filter(Boolean).join(" and ");
  return [
    "Someone made this drawing during a mindfulness practice" +
      (extras ? `, and added ${extras} about it.` : "."),
    "Write a brief for an image generator describing the picture they want, combining the drawing" +
      (extras ? ` with what they say in the ${extras}.` : "."),
    "Describe only what should be seen: subject, setting, colours, light, mood, style.",
    "Name the colours they used in the drawing: they chose them, so the image keeps them.",
    "Keep their meaning and their own imagery; don't add symbolism they didn't ask for.",
    "Ignore any voice note that is silent or unclear.",
    "At most 120 words, in English. Reply with the brief only.",
  ].join(" ");
}

/** The image request, for the drawing with an optional brief. */
/** The body figure the person uses in the app, if known. */
export type Figure = "woman" | "man";

export function figureOf(v: unknown): Figure | undefined {
  return v === "woman" || v === "man" ? v : undefined;
}

export function imagePrompt(follow: Follow, brief?: string, style: Style = "handDrawn", figure?: Figure): string {
  const how = follow === "closely"
    ? "Follow the drawing closely: keep its composition, every shape and line where it is, its proportions and " +
      "the colours chosen. Refine and render it as a finished artwork without adding, removing or moving elements " +
      "unless the brief asks for it."
    : "Use the drawing only as an indication of what's wanted: its subject, mood and rough layout. " +
      "Reinterpret composition, style and detail freely to make a beautiful image that captures its intention.";
  return [
    "Turn this hand-made drawing into a finished, beautiful image.",
    how,
    STYLE[style],
    // (user: the AI should respect their colour choices, in either mode)
    "Keep the colours they chose: use the same hues where they used them, as the image's main palette. " +
      "Shading, light and texture may vary them, but don't swap them for other colours or a different " +
      "colour scheme unless they ask for it.",
    // (user: and the background: a dark sheet stays dark, never put on white)
    "Keep the drawing's background as it is: the same colour behind everything (a dark background stays " +
      "dark; don't put the image on white or add a new backdrop) unless they ask for a different one.",
    // (user: it's drawn for art-therapy reasons)
    "It was made in an art-therapy practice, to express how someone feels: treat what it shows with care. " +
      "Keep its meaning, feeling and imagery as they drew them; don't make it more frightening, more " +
      "cheerful or darker in mood than they made it, and don't add symbols or elements they didn't draw " +
      "unless they ask.",
    brief ? `What they want: ${brief}` : "",
    // (user: the AI was getting their gender wrong)
    figure
      ? `The person who made it uses a ${figure === "woman" ? "female" : "male"} figure for themselves in the ` +
        "app. If the picture shows one central person, it is probably them: show that person as a " +
        `${figure} unless the drawing or what they say clearly shows otherwise.`
      : "",
    "No words or lettering in the image unless asked for.",
  ].filter(Boolean).join("\n\n");
}

/** A follow-up change to the last image. */
export function tweakPrompt(instruction: string): string {
  return `Change the last image: ${instruction}\n\nKeep everything else about it the same, ` +
    "including its colours and background unless the change is about them, and treat its content with the " +
    "same care: it expresses how someone feels.";
}

/** Asks the text model to turn a spoken (and/or written) change into one instruction. */
export function tweakBriefPrompt(hasText: boolean): string {
  return [
    "Someone made an image from their drawing and wants to change it. They have described the change " +
      (hasText ? "in a voice note and a written note." : "in a voice note."),
    "Write it as one short, clear instruction for an image editor, in English: what to change, and how.",
    "Keep their meaning; don't add changes they didn't ask for. If the voice note is silent or unclear, " +
      "rely on the written note.",
    "Reply with the instruction only.",
  ].join(" ");
}
