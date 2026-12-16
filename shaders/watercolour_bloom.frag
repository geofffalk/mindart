// A watercolour bloom (Inner Lands' Paper look): a round wash of wet colour,
// always moving, that spreads and draws back with the breath, leaving a
// faint darker rim where it reached, fading. The Paper equivalent of the
// glass orb with mist inside. BlendMode.multiply (premultiplied colour,
// alpha = coverage).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uRadius;    // the bloom's size now (px)
uniform vec3 uColorA;
uniform vec3 uColorB;
uniform float uMark;      // where it reached (px); <= 0 = no mark
uniform float uMarkAlpha; // how much of that rim is left (0..1)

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
  vec2 c = uSize * 0.5;
  // the paint's texture fixed on the paper (not scaled with the bloom,
  // which would make it slide and jump as it breathes)
  vec2 p = (frag - c) / max(uSize.x, 1.0) * 5.0;
  float t = uTime * 0.2;
  vec2 warp = vec2(fbm(p + vec2(t, -t * 0.7)), fbm(p + vec2(5.2 - t * 0.6, 1.3 + t)));

  // the wash: round, its edge wandering like wet paint
  float r = length(frag - c);
  float d = r / max(uRadius, 1.0) + (warp.x - 0.5) * 0.35 + (warp.y - 0.5) * 0.2;
  float want = 1.0 - smoothstep(0.5, 1.0, d);
  float n = fbm(p * 1.4 + 2.0 * warp);
  float density = want * 0.95 + (n - 0.5) * 0.6;
  float cover = smoothstep(0.24, 0.6, density);
  // colour flowing through it in currents, lighter at the wet edge
  float current = fbm(p * 0.9 + vec2(-t * 1.3, t * 0.9) + warp * 1.8);
  float pigment = cover * (0.22 + 0.34 * smoothstep(0.3, 0.8, current));
  pigment *= 0.92 + 0.16 * noise(frag / 1.7);

  // where it reached: a faint, uneven rim (a tide line), fading
  if (uMark > 0.0 && uMarkAlpha > 0.0) {
    // following the same wandering edge the wash had, broken in places
    float dm = r / uMark + (warp.x - 0.5) * 0.35 + (warp.y - 0.5) * 0.2;
    float ang = atan(frag.y - c.y, frag.x - c.x);
    float broken = smoothstep(0.35, 0.6, fbm(vec2(ang * 1.6, 3.0) + warp * 0.8));
    float rim = exp(-pow((dm - 0.82) * 16.0, 2.0)) * (0.4 + 0.6 * n) * broken;
    pigment = max(pigment, rim * 0.35 * uMarkAlpha);
  }
  pigment = clamp(pigment, 0.0, 0.8);

  float mixer = smoothstep(0.3, 0.7, fbm(p * 0.6 + warp + vec2(3.1, t * 0.2)));
  vec3 colour = mix(uColorA, uColorB, mixer);
  fragColor = vec4(colour * pigment, pigment);
}
