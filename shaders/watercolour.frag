// A watercolour wash inside the flat (dotted outline) figure: Inner Lands'
// Paper look, in place of the glass figure's glowing mist.
//
// Pigment, not light: drawn with BlendMode.multiply over the paper, so it
// darkens and tints (premultiplied colour * coverage). Irregular blooms from
// slowly drifting, domain-warped noise; a darker rim where the wash "dries";
// granulation in the paper's tooth; two pigments mingling.
//
// Where it is, from the route map (tool/gen_paper_route.py: grey 0 = feet ..
// 1 = crown, alpha = inside the outline), drawn over [uMapRect]:
//   travel (uProgress >= 0): a section of wash moving feet -> crown
//   fill (uFill > 0): the whole body soaked (or, with uBand, one region)
//   pool (uPool.z > 0): spreading from a point, uPool.z pixels across
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec3 uColorA;
uniform vec3 uColorB;
uniform vec4 uMapRect;   // left, top, width, height of the map on the canvas
uniform float uProgress; // travel: how far along (0..1); < 0 = off
uniform float uFill;     // fill: 0..1
uniform vec3 uPool;      // pool: centre x, y (px), radius (px); radius <= 0 = off
uniform float uStrength; // overall depth of colour (0..1)
uniform vec2 uBand;      // region: its window on the route (Body Scan); x < 0 = off
uniform float uLive;     // 0 = a settled wash (rim, grain); 1 = wet and always moving (the meditations:
                         //   never a still stain over the place someone is feeling into)
uniform vec3 uPartA;     // pool: which part it stays in (one-hot over the
uniform vec3 uPartB;     //   part maps' channels; all 0 = anywhere)
uniform sampler2D uMap;
uniform sampler2D uPartsA; // soft part masks: head, trunk, leg on the left
uniform sampler2D uPartsB; //   leg on the right, arm on the left, arm on the right

out vec4 fragColor;

const float kBand = 0.22;  // travel: the moving section's length along the route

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
  vec2 uv = (frag - uMapRect.xy) / uMapRect.zw;
  if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
    fragColor = vec4(0.0);
    return;
  }
  float inside = texture(uMap, uv).a;
  if (inside < 0.01) {
    fragColor = vec4(0.0);
    return;
  }

  // the wash's own shapes: blooms that creep very slowly
  float scale = 3.2 / uMapRect.z;  // a few blooms across the figure's width
  vec2 p = frag * scale * 6.0;
  float t = uTime * mix(0.045, 0.2, uLive);
  vec2 warp = vec2(fbm(p + vec2(t, -t * 0.7)), fbm(p + vec2(5.2 - t * 0.6, 1.3 + t)));
  // where it is along the route, read a little off true, so the wash's
  // edges wander like wet paint instead of following the map's lines
  vec4 off = texture(uMap, uv + (warp - 0.5) * 0.09);
  // (read outside the body: no route there, so the true place)
  float route = mix(texture(uMap, uv).r, off.r, smoothstep(0.5, 0.9, off.a));

  // where the wash wants to be (0..1)
  // the whole body soaked, or (with a band) one region of it
  float want = uFill;
  if (uBand.x >= 0.0) {
    float soft = 0.035;
    want = uFill * smoothstep(uBand.x - soft, uBand.x + soft, route) * (1.0 - smoothstep(uBand.y - soft, uBand.y + soft, route));
  }
  if (uProgress >= 0.0) {
    // a section moving up the route: soft at both ends, wettest at its lead
    float behind = uProgress - route;
    float lead = smoothstep(-0.04, 0.03, behind);
    float tail = 1.0 - smoothstep(kBand * 0.55, kBand, behind);
    want = max(want, lead * tail);
  }
  if (uPool.z > 0.0) {
    // in a leg or an arm the wash runs along the limb, as paint would
    float limb = uPartA.z + uPartB.x + uPartB.y + uPartB.z;
    vec2 off = frag - uPool.xy;
    off.y *= limb > 0.5 ? 0.7 : 1.0;
    // and its edge wanders, never a clean circle
    float d = length(off) / uPool.z + (warp.x - 0.5) * 0.5 + (warp.y - 0.5) * 0.3;
    float pool = 1.0 - smoothstep(0.55, 1.0, d);
    // only in the part it was put in (a leg, never the other leg or the
    // hand beside it), a little bleed where that part joins the body
    if (dot(uPartA, uPartA) + dot(uPartB, uPartB) > 0.0) {
      float part = dot(texture(uPartsA, uv).rgb, uPartA) + dot(texture(uPartsB, uv).rgb, uPartB);
      // the edge wanders with the paint instead of following the map
      pool *= smoothstep(0.35 - 0.2 * uLive, 0.75 + 0.15 * uLive, part + (warp.x - 0.5) * 0.9 + (warp.y - 0.5) * 0.5);
    }
    want = max(want, pool);
  }

  float n = fbm(p + 2.2 * warp + vec2(0.0, t * 0.5));
  float density = want * 0.95 + (n - 0.5) * 0.75;

  // coverage with an irregular edge, and a darker rim where it dries
  // wet: soft, moving edges; settled: a crisper edge
  float cover = smoothstep(0.36 - 0.12 * uLive, 0.46 + 0.14 * uLive, density);
  float rim = smoothstep(0.36, 0.41, density) * (1.0 - smoothstep(0.42, 0.56, density));
  // inside the wash the pigment is uneven: pale blooms ("cauliflowers")
  // with darker pools between them
  float bloom = fbm(p * 1.6 + warp * 2.5 - vec2(t * 0.3));
  float body = 0.22 + 0.55 * smoothstep(0.25, 0.75, bloom);
  // wet: lighter and clearer, the colour flowing through it in currents
  float current = fbm(p * 0.9 + vec2(-t * 1.3, t * 0.9) + warp * 1.8);
  float wetBody = 0.2 + 0.32 * smoothstep(0.3, 0.8, current);
  float pigment = cover * mix(body, wetBody, uLive) + rim * 0.55 * (1.0 - uLive);
  // granulation: pigment settling in the paper's tooth
  float grain = noise(frag / 1.7) * 0.6 + noise(frag / 4.3) * 0.4;
  pigment *= mix(0.78 + 0.44 * grain, 0.92 + 0.16 * grain, uLive);
  // stays within the line (a slight bleed at the soft edge of the map)
  pigment *= smoothstep(0.0, 0.6, inside) * uStrength;
  pigment = clamp(pigment, 0.0, 0.85);

  // two pigments mingling wet-in-wet
  float mixer = smoothstep(0.3, 0.7, fbm(p * 0.5 + warp + vec2(3.1, t * 0.2)));
  vec3 colour = mix(uColorA, uColorB, mixer);

  // multiply blend: premultiplied colour, coverage as alpha
  fragColor = vec4(colour * pigment, pigment);
}
