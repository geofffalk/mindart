// Swirling mist inside a body region (InnerLands).
//
// Domain-warped fractal noise that slowly curls and drifts, clipped (with a
// feathered edge) to a region map rendered from the 3D figure. Two maps
// (neighbouring turntable frames) are blended so the region follows the
// figure smoothly as it turns. Output is premultiplied.
//
// Route mode (uProgress >= 0, Quick Scan): the maps hold each body pixel's
// place on a route through the body (grey 0 = feet .. 1 = crown, alpha =
// the body); a section of mist travels along the route (it doesn't fill),
// wispy at both ends, entering at the feet at 0 and leaving at the crown
// at 1.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;      // canvas size in pixels
uniform float uTime;     // seconds
uniform float uFill;     // 0 = empty, 1 = full
uniform float uMix;      // blend from map A (0) to map B (1)
uniform vec3 uColorA;    // mist colours (0..1)
uniform vec3 uColorB;
uniform vec2 uTexel;     // 1 / map size, for the feathered edge
uniform sampler2D uMaskA;
uniform float uProgress; // route mode: how far along (0..1); < 0 = region mode
uniform vec2 uBand;      // band mode (Body Scan): the region's window on the route; x < 0 = off
uniform sampler2D uMaskB;

out vec4 fragColor;

const float kBand = 0.16;  // route mode: the travelling section's length
// the route's neck..crown part starts at 0.8, right where the hands end:
// shifted on by a band's length, the mist leaves the hands before it
// jumps to the neck
const float kNeck = 0.8;
float onRoute(float v) { return v > kNeck + 0.002 ? v + kBand : v; }  // (fingertips are exactly 0.8)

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
  mat2 r = mat2(0.8, -0.6, 0.6, 0.8);  // rotate each octave: no grid look
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = r * p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

// the region map, softened over a few texels (feathered edge): a cheap
// wide check first, so pixels far from the region cost almost nothing
float maskAt(vec2 uv) {
  vec2 o = uTexel * 4.0;
  float near = texture(uMaskA, uv).a + texture(uMaskB, uv).a
             + texture(uMaskA, uv + vec2(o.x, o.y)).a + texture(uMaskA, uv - vec2(o.x, o.y)).a
             + texture(uMaskA, uv + vec2(-o.x, o.y)).a + texture(uMaskA, uv + vec2(o.x, -o.y)).a;
  if (near <= 0.0) return 0.0;
  float a = 0.0;
  float b = 0.0;
  for (int dx = -1; dx <= 1; dx++) {
    for (int dy = -1; dy <= 1; dy++) {
      vec2 d = vec2(float(dx), float(dy)) * uTexel * 3.0;
      a += texture(uMaskA, uv + d).a;
      b += texture(uMaskB, uv + d).a;
    }
  }
  return mix(a, b, uMix) / 9.0;
}

// The route value at uv (both maps blended; < 0 off the body), with the
// neck and up shifted on past the fingertips.
float routeAt(vec2 uv) {
  vec4 a = texture(uMaskA, uv);
  vec4 b = texture(uMaskB, uv);
  float va = a.a > 0.01 ? a.r / a.a : -1.0;
  float vb = b.a > 0.01 ? b.r / b.a : -1.0;
  float r = va < 0.0 ? vb : (vb < 0.0 ? va : mix(va, vb, uMix));
  return r >= 0.0 ? onRoute(r) : -1.0;
}

// How much uv is in the area (band mode) or the travelling section (route
// mode): 0..1, a little soft in route terms.
float memberAt(vec2 uv, bool band) {
  float r = routeAt(uv);
  if (r < 0.0) return 0.0;
  if (band) {
    float m = 1.0;
    if (uBand.x > 0.001) m *= smoothstep(uBand.x - 0.03, uBand.x + 0.03, r);
    if (uBand.y < 1.15) m *= 1.0 - smoothstep(uBand.y - 0.03, uBand.y + 0.03, r);
    return m;
  }
  float head = uProgress * (1.0 + 2.0 * kBand);
  return smoothstep(-0.01, 0.03, head - r) * smoothstep(-0.01, 0.07, r - (head - kBand));
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  float m = maskAt(uv);
  bool band = uBand.x >= 0.0;
  bool windowed = uProgress >= 0.0 || band;
  if (m <= 0.001 || uFill <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }

  // mist: slow, curling, drifting upward a little
  float t = uTime * 0.12;
  vec2 p = vec2(frag.x / uSize.y, frag.y / uSize.y) * 9.0;  // square cells
  p.y += t * 0.6;
  vec2 q = vec2(fbm(p + vec2(0.0, t)), fbm(p + vec2(5.2, 1.3) - t * 0.8));
  vec2 r = vec2(fbm(p + 3.5 * q + vec2(1.7, 9.2) + t * 1.3),
                fbm(p + 3.5 * q + vec2(8.3, 2.8) - t * 1.1));
  float f = fbm(p + 3.0 * r);

  // soft wisps, never solid
  float wisps = smoothstep(0.30, 0.85, f);
  float density = wisps * (0.55 + 0.45 * smoothstep(0.2, 0.8, length(q)));

  // filling: the mist thickens in, the densest wisps first
  float fill = smoothstep(1.0 - uFill * 1.25, 1.0 - uFill * 1.25 + 0.35, f + 0.25);

  if (windowed) {
    // the area's (or travelling section's) edge, soft in space, not only in
    // route terms: the route maps jump where the torso meets the arms and
    // the neck, which made a hard straight cut. Averaged over a disc about
    // 25 px across, nudged by the mist's own swirl, so the edge wavers with
    // the mist and the densest wisps drift a little past it.
    float rad = 0.032 * uSize.x;
    vec2 swirl = (q - 0.5) * rad * 1.4 / uSize;
    vec2 c = uv + swirl;
    float sum = memberAt(c, band) * 2.0;
    for (int i = 0; i < 6; i++) {
      float ang = float(i) * 1.0472 + f * 2.0;
      vec2 d = vec2(cos(ang), sin(ang));
      sum += memberAt(c + d * rad * 0.5 / uSize, band);
      sum += memberAt(c + d * rad / uSize, band);
    }
    float member = sum / 14.0;
    if (member <= 0.001 && f < 0.6) {
      fragColor = vec4(0.0);
      return;
    }
    fill *= smoothstep(0.05, 0.8, member + (f - 0.5) * 0.35);
  }
  float alpha = clamp(m * (0.25 + density * 1.1) * fill, 0.0, 1.0);

  vec3 col = mix(uColorA, uColorB, smoothstep(0.2, 0.9, r.x));
  col = mix(col, vec3(1.0, 0.92, 0.97), 0.45 * smoothstep(0.62, 0.95, f));  // glowing cores
  fragColor = vec4(col * alpha, alpha);
}
