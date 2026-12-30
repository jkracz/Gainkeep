/**
 * Clothes are described once, on the body chart: the position in cm each point of the skin has on the base figure.
 * The chart is the same for everyone, so the clothes fit every figure.
 */
export const GARMENTS = { sportsTop: 1, shorts: 2 } as const;
export type Garment = keyof typeof GARMENTS;

export const GARMENT_GLSL = /* glsl */ `
const int SPORTS_TOP = 1;
const int SHORTS = 2;
/* how far cloth stands off the skin, in metres */
const float CLOTH = .0055;

float ellipse(vec2 p, vec2 centre, vec2 radius) {
  return (length((p - centre) / radius) - 1.) * min(radius.x, radius.y);
}

float waist(vec3 c) {
  return 16.9 + 3. * (.5 - .5 * cos(atan(c.x, c.z + 2.)));
}

/* How far inside a garment a point on the body is, in cm. Negative is bare skin. chart.w is how much the arm moves it. */
float inside(int garment, vec4 chart) {
  vec3 c = chart.xyz;
  if (garment == SHORTS) return min(chart.w < .42 ? 99. : -9., min(waist(c) - c.y, c.y + 5.8));
  if (garment == SPORTS_TOP) {
    vec2 p = vec2(abs(c.x), c.y);
    float front = smoothstep(-3., 3., c.z);
    float neck = mix(
      ellipse(p, vec2(0., 68.), vec2(6.4, 9.)),
      ellipse(p, vec2(0., 66.), vec2(7.4, 13.)),
      front
    );
    float armhole = mix(
      ellipse(p, vec2(21., 55.), vec2(12.5, 13.)),
      ellipse(p, vec2(22.5, 56.), vec2(11., 13.5)),
      front
    );
    return min(chart.w < .62 && c.y < 71. ? 99. : -9., min(c.y - 37.5, min(neck, armhole)));
  }
  return -9.;
}
`;
