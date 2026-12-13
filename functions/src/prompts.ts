// The words sent to Gemini. Kept apart so they're easy to tune.

export type Follow = "closely" | "loosely";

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
    "Keep their meaning and their own imagery; don't add symbolism they didn't ask for.",
    "Ignore any voice note that is silent or unclear.",
    "At most 120 words, in English. Reply with the brief only.",
  ].join(" ");
}

/** The image request, for the drawing with an optional brief. */
export function imagePrompt(follow: Follow, brief?: string): string {
  const how = follow === "closely"
    ? "Follow the drawing closely: keep its composition, every shape and line where it is, its proportions and " +
      "the colours chosen. Refine and render it as a finished artwork without adding, removing or moving elements " +
      "unless the brief asks for it."
    : "Use the drawing only as an indication of what's wanted: its subject, mood, colours and rough layout. " +
      "Reinterpret composition, style and detail freely to make a beautiful image that captures its intention.";
  return [
    "Turn this hand-made drawing into a finished, beautiful image.",
    how,
    brief ? `What they want: ${brief}` : "",
    "No words or lettering in the image unless asked for.",
  ].filter(Boolean).join("\n\n");
}

/** A follow-up change to the last image. */
export function tweakPrompt(instruction: string): string {
  return `Change the last image: ${instruction}\n\nKeep everything else about it the same.`;
}
