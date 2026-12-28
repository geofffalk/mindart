// Tidemarks (Breath Art): up to six wet drops sharing one sheet of wet paper.
// Pigment wanders in the water, neighbouring colours bleed into each other
// where they meet. Where the water reached at the end of the breath in it
// leaves its mark, a sharp line that stays; the water then draws back inside
// it. On paper: BlendMode.multiply; on a dark look: screen (premultiplied
// colour, alpha = coverage).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uDark;      // 1 on a dark look, 0 on paper
uniform vec4 uDrop[6];    // x, y, radius (px), how dry (0 wet .. 1 dry)
uniform vec4 uInk[6];     // colour, how much pigment (0..1)
uniform vec4 uMark[6];    // the furthest the water reached (px), how far its edge has dried (0..1),
                          // and how far the water has drawn back (0..1)

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  mat2 r = mat2(0.8, -0.6, 0.6, 0.8);
  for (int i = 0; i < 5; i++) {
    v += a * noise(p);
    p = r * p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

// How far an edge strays: with a drop's size, but no further than this on a
// wide one, or it would fold over itself into knots.
float wander(float r) { return min(r * 0.75, uSize.x * 0.13); }
float ragged(float r) { return min(0.16, uSize.x * 0.022 / max(r, 1.0)); }

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag / max(uSize.x, 1.0) * 7.0;
  float t = uTime * 0.12;
  // the water's own slow wandering, the same for every drop: they flow as one
  vec2 slow = vec2(fbm(p + vec2(t, -t * 0.7)), fbm(p + vec2(5.2 - t * 0.6, 1.3 + t))) - 0.5;
  // (what is dry has stopped where it was)
  vec2 held = vec2(fbm(p + vec2(0.3, 7.1)), fbm(p + vec2(8.2, 2.3))) - 0.5;
  float fine = fbm(p * 2.3 + 2.0 * slow);
  float fineHeld = fbm(p * 2.3 + 2.0 * held);
  float grain = noise(frag / 1.6);

  float open = 1.0;         // how much of the paper is still bare
  float sum = 0.0;
  vec3 ink = vec3(0.0);
  float line = 0.0;
  vec3 lineInk = vec3(0.0);
  float lineSum = 0.0;
  for (int i = 0; i < 6; i++) {
    vec4 d = uDrop[i];
    if (d.z <= 1.0 || uInk[i].a <= 0.0) continue;
    vec2 warp = mix(slow, held, 0.55 + 0.4 * d.w);
    float e = length(frag - d.xy + warp * wander(d.z)) / d.z + (fine - 0.5) * ragged(d.z);
    // (as it draws back its edge thins away: it is drying, not a smaller drop)
    float back = uMark[i].z;
    float in1 = 1.0 - smoothstep(mix(0.72, 0.1, back), mix(1.0, 1.3, back), e);
    // fuller towards its edge as it dries, thin where the water stood
    float body = in1 * mix(0.75, 0.42 + 0.38 * smoothstep(0.3, 0.95, e), d.w) * uInk[i].a;
    // strands of stronger pigment moving through the wet
    float strands = smoothstep(0.35, 0.75, fbm(p * 1.3 + warp * 3.0 + float(i) * 3.7));
    body *= 0.55 + 0.7 * strands;
    open *= 1.0 - clamp(body, 0.0, 0.95) * 0.8;
    float w = body * body + 0.0001;
    sum += w;
    ink += uInk[i].rgb * w;
    // the tide line: sharp outside, soft inside, broken here and there
    float rim = smoothstep(1.03, 0.985, e) * smoothstep(0.86, 0.985, e);
    rim *= d.w * 0.45 * (0.45 + 0.75 * fine) * uInk[i].a;
    // the watermark: where the breath in ended, with a pale wash inside it
    if (back > 0.0 || uMark[i].y > 0.0) {
      float r = max(uMark[i].x, 1.0);
      float m = length(frag - d.xy + held * wander(r)) / r + (fineHeld - 0.5) * ragged(r);
      float dried = uMark[i].y;
      // pigment is carried to the edge as it dries: it comes up here and there
      // first, where the paper takes it, then all round, darker in some places
      // than others, and never a drawn line
      float where = noise(frag / max(uSize.x, 1.0) * 9.0 + float(i) * 5.3);
      float much = noise(frag / max(uSize.x, 1.0) * 4.0 + float(i) * 11.7);
      float here = smoothstep(where * 0.75, where * 0.75 + 0.35, dried);
      float thin = max(0.006 + 0.007 * much, 0.9 / r);
      float core = smoothstep(1.0 + thin * 0.5, 1.0, m) * smoothstep(1.0 - thin * 1.8, 1.0 - thin * 0.3, m);
      float soft = smoothstep(1.0, 0.985, m) * smoothstep(0.86, 1.0, m);
      rim = max(rim, (core * (0.35 + 0.65 * much) + soft * 0.16) * here * (0.75 + 0.35 * fineHeld));
      // the stain the water leaves behind it as it goes, uneven too
      float wash = (1.0 - smoothstep(0.9, 1.01, m)) * (0.13 + 0.16 * fineHeld) * smoothstep(0.0, 0.3, back);
      open *= 1.0 - wash;
      float ww = wash * wash + 0.0001;
      sum += ww;
      ink += uInk[i].rgb * ww;
    }
    line = max(line, rim);
    lineInk += uInk[i].rgb * rim;
    lineSum += rim;
  }
  float cover = 1.0 - open;
  vec3 colour = sum > 0.0 ? ink / sum : vec3(1.0);

  // deeper where the pigment has gathered
  if (line > 0.001) {
    vec3 deep = lineInk / max(lineSum, 0.001);
    deep = mix(deep * 0.68, mix(deep, vec3(1.0), 0.35), uDark);
    colour = mix(colour, deep, clamp(line * 1.1, 0.0, 1.0));
    cover = max(cover, line * 0.85);
  }
  // it settles in the paper's tooth
  cover *= mix(0.86 + 0.28 * grain * (0.5 + 0.5 * fine), 0.95, uDark);
  cover = clamp(cover, 0.0, 0.92);
  fragColor = vec4(colour * cover, cover);
}
