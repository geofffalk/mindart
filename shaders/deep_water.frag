// Inner Lands' Deep Blue look: deep, clear blue water around the glass figure.
// Lighter toward the surface, with its shimmer at the very top; shafts of
// light slanting down and fading with depth, slowly swaying; fine specks
// drifting in the water (two depths); in the meditations (uScene = 1) the
// seabed's soft dunes far below, lost in the blue haze.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uScene;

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

// specks of drifting matter: one per cell at most, sinking slowly, swaying
float specks(vec2 frag, float cell, float t, float speed, float seed) {
  vec2 p = frag / cell + vec2(sin(t * 0.07 + seed) * 0.6, -t * speed);
  vec2 id = floor(p);
  vec2 f = fract(p);
  float h = hash(id + seed);
  if (h > 0.35) return 0.0;
  vec2 at = vec2(hash(id + 3.1 + seed), hash(id + 7.7 + seed));
  at += 0.15 * vec2(sin(t * 0.5 + h * 30.0), cos(t * 0.4 + h * 20.0));
  float d = length((f - at) * cell);
  float r = 0.6 + 1.4 * hash(id + 11.0 + seed);
  float twinkle = 0.6 + 0.4 * sin(t * (0.6 + h) + h * 40.0);
  return smoothstep(r, 0.0, d) * twinkle;
}

// a tileable net of caustic light (after Dave Hoskins' water caustic)
float caustic(vec2 uv, float t) {
  vec2 p = mod(uv * 6.28318, 6.28318) - 250.0;
  vec2 i = p;
  float c = 1.0;
  float inten = 0.005;
  for (int n = 0; n < 4; n++) {
    float tt = t * (1.0 - (3.5 / float(n + 1)));
    i = p + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
    c += 1.0 / length(vec2(p.x / (sin(i.x + tt) / inten), p.y / (cos(i.y + tt) / inten)));
  }
  c /= 4.0;
  c = 1.17 - pow(c, 1.4);
  return pow(abs(c), 8.0);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  float t = uTime;
  vec2 uv = frag / max(uSize, vec2(1.0));
  float y = uv.y;

  // the water: lighter near the surface, deep blue below
  vec3 top = vec3(0.10, 0.36, 0.54);
  vec3 mid = vec3(0.03, 0.16, 0.32);
  vec3 deep = vec3(0.01, 0.05, 0.14);
  vec3 colour = mix(top, mid, smoothstep(0.0, 0.45, y));
  colour = mix(colour, deep, smoothstep(0.4, 1.0, y));
  // a slow drift of lighter and darker water
  colour *= 0.92 + 0.16 * fbm(frag / 320.0 + vec2(t * 0.02, t * 0.013));

  // the surface seen from below: an organic net of bright ripples,
  // squashed by the angle, warped so it never looks gridded, fading fast
  vec2 warp = vec2(fbm(frag / 90.0 + t * 0.05), fbm(frag / 90.0 + 7.0 - t * 0.04)) - 0.5;
  vec2 sp = vec2(frag.x / 340.0, frag.y / 95.0) + warp * 0.35;
  float net = caustic(sp, t * 0.3) * 0.7 + caustic(sp * 1.6 + 0.4, t * 0.23) * 0.4;
  net = smoothstep(0.08, 0.9, net);
  colour += vec3(0.55, 0.85, 1.0) * net * exp(-y * 13.0) * 0.45;
  colour += vec3(0.12, 0.3, 0.4) * exp(-y * 9.0) * 0.5; // the glow of the surface

  // shafts of light from above, slanting a little and fading down: broad
  // soft ones and finer bright ones. Over time they drift slowly sideways,
  // change shape, and each brightens and fades in its own time, with a
  // gentle flicker as the surface moves.
  float slant = frag.x / uSize.y + y * 0.3;
  float drift = t * 0.006 + sin(t * 0.031) * 0.05;
  float broad = smoothstep(0.42, 0.8, fbm(vec2((slant + drift) * 7.0, t * 0.05)));
  float fine = smoothstep(0.55, 0.9, fbm(vec2((slant - drift * 0.7) * 19.0, t * 0.08 + 5.0)));
  float swell = 0.55 + 0.45 * noise(vec2((slant + drift) * 6.0 + 3.0, t * 0.09));
  float flicker = 0.8 + 0.2 * noise(vec2(slant * 30.0, t * 0.8));
  float rays = (broad * 0.6 + fine * 0.4) * swell * flicker;
  colour += vec3(0.4, 0.72, 0.9) * rays * exp(-y * 2.0) * 0.34;

  // the seabed far below: soft dunes in the haze (the meditations)
  if (uScene > 0.5) {
    for (int i = 0; i < 3; i++) {
      float fi = float(i);
      float line = 0.56 + fi * 0.045 + 0.035 * (fbm(vec2(frag.x / (260.0 - fi * 50.0) + fi * 3.0 + t * 0.004 * (fi + 1.0), fi)) - 0.5) * 2.0;
      float under = smoothstep(line - 0.004, line + 0.03, y);
      vec3 sand = mix(vec3(0.05, 0.16, 0.26), vec3(0.02, 0.07, 0.15), fi / 2.0);
      // a faint lit crest on each dune
      float crest = exp(-pow((y - line) * 120.0, 2.0)) * 0.08 * (1.0 - fi * 0.3);
      colour = mix(colour, sand, under * (0.55 + fi * 0.15)) + vec3(0.3, 0.55, 0.7) * crest;
    }
  }

  // specks drifting in the water, nearer ones larger
  float s = specks(frag, 38.0, t, 0.012, 0.0) * 0.35 + specks(frag, 70.0, t, 0.02, 17.0) * 0.55;
  colour += vec3(0.7, 0.88, 1.0) * s * (0.5 + 0.5 * (1.0 - y));

  // darker at the edges
  vec2 c = uv - 0.5;
  colour *= 1.0 - 0.35 * dot(c, c);

  fragColor = vec4(colour, 1.0);
}
