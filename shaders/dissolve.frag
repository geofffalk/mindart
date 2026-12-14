// Letting go (Inner Lands Body Scan): a finished drawing dissolves into
// soft mist of its own colours, which drifts up and away into the stars.
// Drawn over the drawing's rectangle (translated there first, so the
// fragment coordinate runs 0..uSize). Output is premultiplied.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;       // the drawing's rectangle, pixels
uniform float uProgress;  // 0 = whole .. 1 = gone
uniform float uTime;      // seconds
uniform sampler2D uImage; // the drawing (premultiplied)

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
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = r * p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

vec4 tap(vec2 uv) {
  if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
  return texture(uImage, uv);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float p = clamp(uProgress, 0.0, 1.0);
  float t = uTime * 0.15;

  // the mist curls: the picture is pulled gently through slowly turning
  // noise, more as it lets go, and carried upwards (sampled from below)
  vec2 q = vec2(fbm(uv * 2.5 + vec2(0.0, t)), fbm(uv * 2.5 + vec2(5.2, 1.3) - t));
  float n = fbm(uv * 3.5 + 2.0 * q + vec2(0.0, t * 1.5));
  vec2 warp = (q - 0.5) * 0.28 * p;
  vec2 suv = uv + warp + vec2(0.0, 0.38 * p * (0.5 + n));

  // it lets go in wisps, the top and the thin parts of the noise first,
  // spread over the whole of the fade
  float order = n * 0.6 + (1.0 - uv.y) * 0.4;
  float edge = mix(-0.15, 1.0, p);
  float keep = smoothstep(edge - 0.22, edge + 0.12, order);

  // softer, like mist, as it goes, and most where it is letting go
  float s = 0.006 + (0.03 + 0.07 * (1.0 - keep)) * p;
  vec4 c = tap(suv) * 0.28
         + (tap(suv + vec2(s, 0.0)) + tap(suv - vec2(s, 0.0))
          + tap(suv + vec2(0.0, s)) + tap(suv - vec2(0.0, s))) * 0.12
         + (tap(suv + vec2(s, s)) + tap(suv - vec2(s, s))
          + tap(suv + vec2(s, -s)) + tap(suv + vec2(-s, s))) * 0.06;

  // thinning as it rises
  float alpha = keep * (1.0 - 0.35 * p);
  // a faint glow where it dissolves
  float rim = (1.0 - keep) * smoothstep(edge - 0.45, edge - 0.22, order) * (1.0 - p);
  fragColor = c * alpha + c * rim * 0.5;
}
