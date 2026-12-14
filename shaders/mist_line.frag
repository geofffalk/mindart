// Inner Lands' ground line: a thin wisp of mist drifting along a horizontal
// line across the screen (the feet's grounding in Body Scan). Fades out at
// both ends. Output is premultiplied.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;     // canvas size, pixels
uniform float uY;       // the line's height, pixels
uniform float uTime;    // seconds
uniform float uAlpha;   // overall strength (fades in and out)
uniform vec3 uColorA;
uniform vec3 uColorB;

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
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  float dy = frag.y - uY;
  if (abs(dy) > 26.0 || uAlpha <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }
  float t = uTime * 0.25;
  vec2 p = vec2(frag.x / 90.0 - t, dy / 18.0);
  float f = fbm(p + vec2(fbm(p * 1.7 + vec2(t * 0.6, 0.0)) * 1.5, 0.0));
  // a thin core with wisps billowing a little above and below it
  float wobble = (fbm(vec2(frag.x / 160.0 + t * 0.4, 3.0)) - 0.5) * 8.0;
  float d = abs(dy - wobble);
  float core = exp(-d * d / 6.0);
  float wisps = exp(-d * d / 90.0) * smoothstep(0.35, 0.85, f);
  float ends = smoothstep(0.0, 0.18, frag.x / uSize.x) * smoothstep(1.0, 0.82, frag.x / uSize.x);
  float a = clamp((core * 0.75 + wisps * 0.9) * ends * uAlpha, 0.0, 1.0);
  vec3 col = mix(uColorA, uColorB, smoothstep(0.3, 0.8, f));
  col = mix(col, vec3(0.9, 0.98, 1.0), 0.4 * core);
  fragColor = vec4(col * a, a);
}
