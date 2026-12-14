// Inner Lands' breathing form: an abstract orb of blue mist. Swirling,
// domain-warped noise inside a soft round form whose edge drifts and
// wavers, brighter at its heart. Output is premultiplied.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;     // canvas size (square), pixels
uniform float uRadius;  // the form's radius, pixels
uniform float uTime;    // seconds
uniform vec3 uColorA;   // main blue
uniform vec3 uColorB;   // second shade
uniform vec3 uCore;     // glowing heart
uniform float uTight;   // 0 = loose, wavering form (breathing) .. 1 = a concentrated orb (sphere)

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

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = (frag - uSize * 0.5) / uRadius;  // 1 = the form's edge
  float t = uTime * 0.15;

  // swirl: warp the space, turning slowly about the centre
  float ang = atan(p.y, p.x);
  float rad = length(p);
  vec2 q = vec2(fbm(p * 1.6 + vec2(t, -t)), fbm(p * 1.6 + vec2(5.2, 1.3) - t));
  vec2 w = p * 2.2 + 2.2 * q + vec2(cos(t * 0.7), sin(t * 0.6));
  float f = fbm(w);

  // the form: round, but its edge drifts and wavers with the mist
  // (noise taken round a circle, so there's no seam where the angle wraps)
  vec2 around = vec2(cos(ang), sin(ang)) * 1.4;
  float wobble = 1.0 - 0.6 * uTight;
  float edge = 1.0 + ((fbm(around + vec2(t * 0.8, t * 0.5)) - 0.5) * 0.45 + (f - 0.5) * 0.35) * wobble;
  float body = 1.0 - smoothstep(edge * mix(0.55, 0.3, uTight), edge * mix(1.12, 1.15, uTight), rad);
  if (body <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }

  float wisps = smoothstep(0.25, 0.85, f);
  float density = body * (mix(0.35, 0.6, uTight) + 0.75 * wisps);
  vec3 col = mix(uColorA, uColorB, smoothstep(0.3, 0.8, q.x));
  // a glowing heart, and bright wisp cores
  col = mix(col, uCore, mix(0.55, 0.7, uTight) * exp(-rad * rad * mix(3.0, 2.2, uTight)) + 0.35 * smoothstep(0.65, 0.95, f));
  float a = clamp(density, 0.0, 1.0);
  fragColor = vec4(col * a, a);
}
