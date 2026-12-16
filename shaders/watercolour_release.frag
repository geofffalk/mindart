// A drawing let go on paper (Inner Lands' Paper look; the dark look's
// drawings burst into a nebula): wetted, its own colours run and bloom out
// into a watercolour wash that drifts, glistens while wet, then dries pale
// to a faint tide line and fades into the paper.
//
// uSoft: the drawing blurred (its colours, spread), drawn over uRect and
// grown by uSpread about its centre. Two passes with the same uniforms:
//   uPass 0: the pigment, BlendMode.multiply (premultiplied colour, alpha = coverage)
//   uPass 1: the wet sheen, BlendMode.screen (only while wet)
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec4 uRect;     // where the drawing is: left, top, width, height
uniform float uSpread;  // 1 = its own size; larger = run out further
uniform float uWash;    // how much of it has become wash (0..1)
uniform float uDry;     // 0 = wet .. 1 = dry
uniform float uPass;    // 0 = pigment, 1 = sheen
uniform sampler2D uSoft;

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
  vec2 uv = (frag - uRect.xy) / uRect.zw;

  // the water carries the colour: slowly moving, warped noise
  vec2 p = frag / max(uRect.z, 1.0) * 5.0;
  float t = uTime * 0.06;
  vec2 warp = vec2(fbm(p + vec2(t, -t * 0.7)), fbm(p + vec2(5.2 - t * 0.6, 1.3 + t)));
  // grown about the middle, and drifting a little with the warp
  vec2 suv = 0.5 + (uv - 0.5) / uSpread + (warp - 0.5) * 0.12 * uSpread;
  if (suv.x < 0.0 || suv.y < 0.0 || suv.x > 1.0 || suv.y > 1.0) {
    fragColor = vec4(0.0);
    return;
  }
  vec4 s = texture(uSoft, suv);
  if (s.a < 0.002) {
    fragColor = vec4(0.0);
    return;
  }
  vec3 colour = clamp(s.rgb / s.a, 0.0, 1.0);
  // thinner as it spreads (the same pigment over more paper)
  float amount = clamp(s.a * 3.2 / (0.6 + 0.4 * uSpread * uSpread), 0.0, 1.0);

  float n = fbm(p * 1.3 + 2.0 * warp);
  float density = amount + (n - 0.5) * 0.55;
  float cover = smoothstep(0.22, 0.34, density);
  // the tide line: a darker rim that forms as it dries
  float rim = smoothstep(0.22, 0.28, density) * (1.0 - smoothstep(0.3, 0.45, density));
  float bloom = fbm(p * 2.2 + warp * 2.5 - vec2(t * 0.4));
  float body = (0.3 + 0.5 * smoothstep(0.25, 0.75, bloom)) * (1.0 - 0.65 * uDry);
  float pigment = cover * body + rim * (0.2 + 0.55 * uDry);
  float grain = noise(frag / 1.7) * 0.6 + noise(frag / 4.3) * 0.4;
  pigment *= (0.78 + 0.44 * grain) * uWash;
  pigment = clamp(pigment, 0.0, 0.85);

  if (uPass < 0.5) {
    fragColor = vec4(colour * pigment, pigment);
    return;
  }
  // the wet sheen: a soft gloss moving over the wet paint, and a few
  // round points of light that twinkle
  float wet = cover * (1.0 - uDry) * uWash;
  float gloss = smoothstep(0.62, 0.85, fbm(frag / (uRect.z * 0.12) + vec2(uTime * 0.12, -uTime * 0.08))) * 0.22;
  vec2 cell = floor(frag / 22.0);
  vec2 at = fract(frag / 22.0) - (0.2 + 0.6 * vec2(hash(cell), hash(cell + 7.1)));
  float lit = step(0.86, hash(cell + 3.3));
  float twinkle = 0.5 + 0.5 * sin(uTime * (2.0 + 3.0 * hash(cell + 1.9)) + 6.28 * hash(cell + 5.7));
  float spark = smoothstep(0.13, 0.0, length(at)) * lit * twinkle * twinkle;
  float shine = clamp((gloss + spark * 0.85) * wet, 0.0, 1.0);
  fragColor = vec4(vec3(shine), shine);
}
