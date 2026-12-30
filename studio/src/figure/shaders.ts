import { GARMENT_GLSL } from './garments';

/** Pushes a vertex outwards on screen by the outline width, and slightly back so the outline stays behind the shape. */
const OUTLINE_GLSL = /* glsl */ `
uniform float uLineWidth, uAspect;
uniform bool uOutline;

void pushOutline(vec3 viewNormal) {
  if (!uOutline) return;
  vec2 direction = normalize((projectionMatrix * vec4(viewNormal, 0.)).xy + 1e-6);
  gl_Position.xy += direction * uLineWidth * gl_Position.w * vec2(uAspect, 1.);
  gl_Position.z += .0004 * gl_Position.w;
}
`;

/** Skin and cloth. Cloth is the same mesh again, smoothed and lifted off the skin. */
export const FIGURE_VERTEX = /* glsl */ `
#include <common>
#include <skinning_pars_vertex>
attribute vec4 skinIndexB, skinWeightB, bulge0, bulge1, chart;
attribute vec3 smoothPosition, smoothNormal;
uniform vec4 uBulge[2];
uniform int uGarment, uWorn[2];
varying vec2 vUv;
varying vec3 vNormal2, vView;
varying vec4 vChart;
${GARMENT_GLSL}
${OUTLINE_GLSL}

void main() {
  vUv = uv;
  vChart = chart;
  vec3 p = position, n = normal;
  if (uGarment > 0) {
    p = smoothPosition + smoothNormal * CLOTH;
    n = smoothNormal;
  } else {
    p += normal * (dot(bulge0, uBulge[0]) + dot(bulge1, uBulge[1]));
  }

  mat4 bones = mat4(0.);
  for (int i = 0; i < 4; i++) {
    bones += skinWeight[i] * getBoneMatrix(skinIndex[i]) + skinWeightB[i] * getBoneMatrix(skinIndexB[i]);
  }
  bones = bindMatrixInverse * bones * bindMatrix;
  vec4 view = modelViewMatrix * vec4((bones * vec4(p, 1.)).xyz, 1.);
  vNormal2 = normalize(normalMatrix * mat3(bones) * n);
  vView = -view.xyz;
  gl_Position = projectionMatrix * view;

  if (uGarment > 0) {
    gl_Position.z -= .00016 * gl_Position.w;
  } else {
    /* Skin just under a cloth edge sits a little behind the cloth, so it fills the gap without poking through. */
    float under = 0.;
    for (int i = 0; i < 2; i++) {
      if (uWorn[i] > 0) under = max(under, smoothstep(-.1, .7, inside(uWorn[i], chart)));
    }
    if (under > 0.) {
      vec4 back = projectionMatrix * vec4(view.xyz * (1. + .03 * under / length(view.xyz)), 1.);
      gl_Position.z = back.z / back.w * gl_Position.w;
    }
  }
  pushOutline(vNormal2);
}
`;

const FIGURE_COMMON = /* glsl */ `
precision highp float;
varying vec2 vUv;
varying vec3 vNormal2, vView;
varying vec4 vChart;
/* ink: lines, tone, fibres. mask: muscle number, belly, printed shorts. shade: occlusion, streaks. */
uniform sampler2D tInk, tMask, tShade;
uniform vec3 uLight, uLine, uHair;
uniform vec3 uSkin[3], uWorked[4];
uniform float uWork[40];
uniform int uGarment, uWorn[2];
${GARMENT_GLSL}

/* how hard the muscle at this point is working, 0 to 1 */
float work() {
  int muscle = int(texelFetch(tMask, ivec2(vUv * vec2(textureSize(tMask, 0))), 0).r * 255. / 5. + .5);
  return muscle > 0 && muscle < 40 ? uWork[muscle] : 0.;
}

/* Skin a little way under a garment's edge is kept, to fill the gap below the cloth. The rest is hidden. */
bool covered() {
  for (int i = 0; i < 2; i++) {
    if (uWorn[i] > 0 && inside(uWorn[i], vChart) > (uWorn[i] == SPORTS_TOP ? 2.6 : 1.)) return true;
  }
  return false;
}

vec3 workedColour(float light, float amount) {
  vec3 red = light < .70
    ? mix(uWorked[0], uWorked[1], smoothstep(.15, .70, light))
    : mix(uWorked[1], uWorked[2], smoothstep(.70, 1.02, light));
  vec3 pale = mix(mix(uWorked[0], uWorked[1], .45), uWorked[3], smoothstep(.2, 1., light));
  return mix(pale, red, smoothstep(.35, .95, amount));
}
`;

export const SKIN_FRAGMENT = /* glsl */ `
${FIGURE_COMMON}

vec3 skinColour(float light) {
  return light < .62
    ? mix(uSkin[0] * .62, mix(uSkin[0], uSkin[1], smoothstep(.30, .62, light)), smoothstep(.0, .30, light))
    : mix(uSkin[1], uSkin[2], smoothstep(.62, 1., light));
}

void main() {
  if (covered()) discard;
  vec3 n = normalize(vNormal2), v = normalize(vView);
  if (!gl_FrontFacing) n = -n;
  vec3 ink = texture2D(tInk, vUv).rgb, mask = texture2D(tMask, vUv).rgb;
  vec2 shade = texture2D(tShade, vUv).rg;

  /* The drawing has shorts of its own printed on it. Paint them out, as the cloth is separate. */
  float printed = smoothstep(.35, .6, mask.b);
  ink *= 1. - printed;
  if (printed > 0.) shade.r = max(shade.r, .55);

  float belly = mask.g * smoothstep(0., .25, mask.g);
  float amount = printed > .5 ? 0. : clamp(work(), 0., 1.) * belly;

  float lambert = dot(n, uLight);
  float rim = 1. - .55 * pow(1. - clamp(dot(n, v), 0., 1.), 2.);
  float lit = mix(.60, 1.07, smoothstep(-.6, .7, lambert)) * mix(.34, 1., smoothstep(.10, .88, shade.r));
  float light = pow(clamp(lit * rim * (1. - .60 * ink.g) * (1. - .62 * ink.b), 0., 1.), .92);
  vec3 colour = skinColour(light);

  if (amount > 0.) {
    float redLight = clamp(
      (.50 + .50 * smoothstep(-.35, 1., lambert)) * rim * mix(.6, 1., smoothstep(.1, .8, shade.r))
        * (1. - .66 * ink.g) * (1. - .30 * ink.b) + (shade.g - .5) * .34 + .16 * (mask.g - .6),
      0., 1.
    );
    colour = mix(colour, workedColour(redLight, amount), smoothstep(0., .35, amount));
  }

  float head = smoothstep(69., 73., vChart.y) * (1. - step(.3, vChart.w));
  vec3 lineColour = mix(uLine, uHair, head * step(81., vChart.y));
  lineColour = mix(lineColour, uWorked[0] * .55, smoothstep(.0, .25, amount));
  colour = mix(colour, lineColour, ink.r * mix(.75, .95, head));

  /* a soft shadow where cloth meets skin */
  for (int i = 0; i < 2; i++) {
    if (uWorn[i] > 0) colour *= 1. - .34 * smoothstep(-1.6, 0., inside(uWorn[i], vChart));
  }
  gl_FragColor = vec4(colour, 1.);
}
`;

export const CLOTH_FRAGMENT = /* glsl */ `
${FIGURE_COMMON}
uniform vec3 uCloth;

void main() {
  float edge = inside(uGarment, vChart);
  if (edge < 0.) discard;
  if (!gl_FrontFacing) {
    gl_FragColor = vec4(uCloth * .28, 1.);
    return;
  }
  vec3 n = normalize(vNormal2), v = normalize(vView);
  float occlusion = mix(textureLod(tShade, vUv, 4.).r, 1., .25);
  float lambert = dot(n, uLight), facing = clamp(dot(n, v), 0., 1.);
  float light = mix(.42, 1.08, smoothstep(-.6, .85, lambert)) * mix(.55, 1., smoothstep(.1, .8, occlusion))
    * mix(.62, 1., pow(facing, .6));
  vec3 colour = uCloth * light + vec3(.10) * pow(max(dot(n, normalize(uLight + v)), 0.), 14.);

  /* A worked muscle under the top is drawn over it at full strength. The top's edging stays visible. */
  if (uGarment == SPORTS_TOP) {
    vec3 ink = texture2D(tInk, vUv).rgb;
    float streaks = texture2D(tShade, vUv).g, belly = texture2D(tMask, vUv).g;
    float amount = clamp(work() * smoothstep(.05, .5, belly), 0., 1.) * smoothstep(.62, .72, edge);
    if (amount > 0.) {
      float redLight = clamp(
        (.50 + .50 * smoothstep(-.35, 1., lambert)) * mix(.7, 1., pow(facing, .5))
          * (1. - .66 * ink.g) * (1. - .30 * ink.b) + (streaks - .5) * .34 + .16 * (belly - .6),
        0., 1.
      );
      vec3 red = mix(workedColour(redLight, amount * belly), uWorked[0] * .55, ink.r * .85);
      colour = mix(colour, red, smoothstep(.05, .35, amount));
    }
  }

  float seam = 0.;
  if (uGarment == SHORTS) {
    seam = smoothstep(.12, .04, abs(waist(vChart.xyz) - vChart.y - 2.6)) * .6;
    seam = max(seam, smoothstep(.10, .03, abs(edge - 1.2)) * step(vChart.y, 2.) * .5);
  } else {
    seam = smoothstep(.12, .04, abs(vChart.y - 40.7)) * .8;
  }
  colour = mix(colour, colour * .35, seam);
  colour = mix(colour, uLine, smoothstep(.16, .05, edge) * .85);
  gl_FragColor = vec4(colour, 1.);
}
`;

export const FIGURE_OUTLINE_FRAGMENT = /* glsl */ `
${FIGURE_COMMON}
uniform vec3 uOutlineColour;

void main() {
  if (uGarment > 0 ? inside(uGarment, vChart) < 0. : covered()) discard;
  gl_FragColor = vec4(uOutlineColour, 1.);
}
`;

/** Everything that isn't skin or cloth: hair, eyes, dumbbells and the bench. */
export const PROP_VERTEX = /* glsl */ `
#ifdef STRANDS
attribute vec2 strand;
varying vec2 vStrand;
#endif
varying vec3 vNormal2, vView, vPosition;
${OUTLINE_GLSL}

void main() {
  #ifdef STRANDS
  vStrand = strand;
  #endif
  vPosition = position;
  vNormal2 = normalize(normalMatrix * normal);
  vec4 view = modelViewMatrix * vec4(position, 1.);
  vView = -view.xyz;
  gl_Position = projectionMatrix * view;
  pushOutline(vNormal2);
}
`;

export const FLAT_FRAGMENT = /* glsl */ `
uniform vec3 uColour;
void main() {
  gl_FragColor = vec4(uColour, 1.);
}
`;

export const HAIR_FRAGMENT = /* glsl */ `
precision highp float;
varying vec2 vStrand;
varying vec3 vNormal2, vView;
uniform vec3 uLight, uColour;

float hash(float i) {
  return fract(sin(i * 127.1) * 43758.5453);
}
float noise(float x) {
  float i = floor(x), f = fract(x);
  f = f * f * (3. - 2. * f);
  return mix(hash(i), hash(i + 1.), f);
}

void main() {
  vec3 n = normalize(vNormal2), v = normalize(vView);
  if (!gl_FrontFacing) n = -n;
  float strands = noise(vStrand.x * 6. + noise(vStrand.y * 9.) * .8) * .6 + noise(vStrand.x * 15. + 3.) * .4;
  float light = mix(.42, 1.05, smoothstep(-.5, .9, dot(n, uLight)))
    * mix(.5, 1., pow(clamp(dot(n, v), 0., 1.), .6));
  float sheen = pow(max(dot(n, normalize(uLight + v)), 0.), 9.);
  vec3 colour = uColour * light * mix(.62, 1.22, strands)
    + mix(uColour, vec3(1.), .35) * sheen * .42 * smoothstep(.35, .8, strands);
  gl_FragColor = vec4(colour, 1.);
}
`;

export const EYE_FRAGMENT = /* glsl */ `
precision highp float;
varying vec3 vPosition;
uniform vec3 uIris;
/* 1 for the left eye, -1 for the right, so both look at the same point */
uniform float uSide;

void main() {
  vec3 q = normalize(vPosition);
  float fromCentre = acos(clamp(dot(q, normalize(vec3(uSide * .02, -.03, 1.))), -1., 1.));
  float lid = smoothstep(.62, .18, q.y);
  float white = .86 * mix(.45, 1., lid) * mix(.6, 1., smoothstep(.75, .2, abs(q.x)));
  float angle = atan(q.y, q.x);
  vec3 iris = uIris * mix(.55, 1.25, smoothstep(.12, .38, fromCentre) * (.7 + .3 * sin(angle * 23.) * sin(angle * 7.)));
  iris *= mix(1., .3, smoothstep(.34, .42, fromCentre));
  iris *= smoothstep(.16, .19, fromCentre) * mix(.6, 1., lid);
  vec3 colour = mix(iris, vec3(white), smoothstep(.41, .45, fromCentre));
  colour = mix(colour, vec3(1.), smoothstep(.075, .05, length(q.xy - vec2(-.13, .15))));
  gl_FragColor = vec4(colour, 1.);
}
`;
