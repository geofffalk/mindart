// Tidemarks (Breath Art): up to six wet drops sharing one sheet of wet paper.
// Pigment wanders in the water, neighbouring colours bleed into each other
// where they meet, a drop of clear water pushes pigment to its edge, and
// each drop dries to a tide line where it reached. BlendMode.multiply
// (premultiplied colour, alpha = coverage).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uClear;     // the clear drop's strength (the breath in), 0..1
uniform vec4 uDrop[6];    // x, y, radius (px), how dry (0 wet .. 1 dry)
uniform vec4 uInk[6];     // colour, how much pigment (0..1)
uniform vec3 uWater;      // the clear drop: x, y, radius (px)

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

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag / max(uSize.x, 1.0) * 7.0;
  float t = uTime * 0.12;
  // the water's own slow wandering, the same for every drop: they flow as one
  vec2 slow = vec2(fbm(p + vec2(t, -t * 0.7)), fbm(p + vec2(5.2 - t * 0.6, 1.3 + t))) - 0.5;
  // (what is dry has stopped where it was)
  vec2 held = vec2(fbm(p + vec2(0.3, 7.1)), fbm(p + vec2(8.2, 2.3))) - 0.5;
  float fine = fbm(p * 2.3 + 2.0 * slow);
  float grain = noise(frag / 1.6);

  float open = 1.0;         // how much of the paper is still bare
  float sum = 0.0;
  vec3 ink = vec3(0.0);
  float line = 0.0;
  vec3 lineInk = vec3(0.0);
  for (int i = 0; i < 6; i++) {
    vec4 d = uDrop[i];
    if (d.z <= 1.0 || uInk[i].a <= 0.0) continue;
    vec2 warp = mix(slow, held, d.w * 0.85) ;
    float e = length(frag - d.xy + warp * d.z * 0.75) / d.z + (fine - 0.5) * 0.16;
    float in1 = 1.0 - smoothstep(0.72, 1.0, e);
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
    rim *= d.w * (0.45 + 0.75 * fine) * uInk[i].a;
    line = max(line, rim);
    lineInk += uInk[i].rgb * rim;
  }
  float cover = 1.0 - open;
  vec3 colour = sum > 0.0 ? ink / sum : vec3(1.0);

  // clear water: thins what it lands in and carries it outwards
  if (uClear > 0.0 && uWater.z > 1.0) {
    float e = length(frag - uWater.xy + slow * uWater.z * 0.7) / uWater.z + (fine - 0.5) * 0.14;
    float inside = 1.0 - smoothstep(0.8, 1.0, e);
    float edge = smoothstep(1.12, 0.98, e) * smoothstep(0.82, 0.98, e);
    cover *= 1.0 - 0.72 * inside * uClear;
    line *= 1.0 - 0.6 * inside * uClear;
    cover += edge * cover * 0.9 * uClear;
    // wet paper itself, just seen
    float sheen = (inside * 0.05 + edge * 0.13) * uClear;
    colour = mix(colour, vec3(0.42, 0.52, 0.62), sheen / max(sheen + cover, 0.001));
    cover = max(cover, sheen);
  }
  // deeper where the pigment has gathered
  if (line > 0.001) {
    vec3 deep = lineInk / max(line, 0.001);
    deep = min(deep, vec3(1.0)) * 0.72;
    colour = mix(colour, deep, clamp(line * 1.1, 0.0, 1.0));
    cover = max(cover, line * 0.85);
  }
  // it settles in the paper's tooth
  cover *= 0.86 + 0.28 * grain * (0.5 + 0.5 * fine);
  cover = clamp(cover, 0.0, 0.92);
  fragColor = vec4(colour * cover, cover);
}
