import * as THREE from 'three';
import { PROP_VERTEX } from '../figure/shaders';
import { rgb, shared, STYLE } from '../figure/style';

/** Half of the outline, turned round the handle: [radius, distance from the middle], in metres. */
const PROFILE: [number, number][] = [
  [0, 0],
  [0.014, 0],
  [0.014, 0.062],
  [0.05, 0.064],
  [0.078, 0.07],
  [0.088, 0.078],
  [0.088, 0.098],
  [0.084, 0.103],
  [0.083, 0.108],
  [0.087, 0.112],
  [0.087, 0.13],
  [0.082, 0.135],
  [0.081, 0.14],
  [0.084, 0.144],
  [0.084, 0.16],
  [0.074, 0.17],
  [0.058, 0.174],
  [0.056, 0.17],
  [0.034, 0.17],
  [0.033, 0.176],
  [0.016, 0.178],
  [0.015, 0.184],
  [0, 0.185],
];

const FRAGMENT = /* glsl */ `
varying vec3 vNormal2, vView, vPosition;
uniform vec3 uLight, uColour;
void main() {
  vec3 n = normalize(vNormal2), v = normalize(vView);
  if (!gl_FrontFacing) n = -n;
  float shine = pow(max(dot(n, normalize(uLight + v)), 0.), 26.);
  float diffuse = max(dot(n, uLight), 0.);
  bool handle = length(vPosition.xz) <= .0145;
  vec3 colour = handle ? vec3(.34 + .45 * diffuse + .5 * shine) : uColour * (.55 + .62 * diffuse) + .26 * shine;
  gl_FragColor = vec4(colour, 1.);
}
`;

/** A round dumbbell with its handle along x. It's 37 cm long at size 1. The handle keeps its size so hands always fit. */
export function dumbbell(size: number) {
  const profile = PROFILE.map(
    ([radius, y]) =>
      new THREE.Vector2(radius > 0.02 ? radius * size : radius, y < 0.063 ? y : 0.062 + (y - 0.062) * size),
  );
  const geometry = new THREE.LatheGeometry(profile, 72);
  const material = new THREE.ShaderMaterial({
    vertexShader: PROP_VERTEX,
    fragmentShader: FRAGMENT,
    side: THREE.DoubleSide,
    uniforms: { ...shared, uOutline: { value: false }, uColour: { value: rgb(STYLE.weights) } },
  });
  const group = new THREE.Group();
  for (const end of [1, -1]) {
    const half = new THREE.Mesh(geometry, material);
    half.rotation.z = (-end * Math.PI) / 2;
    group.add(half);
  }
  return group;
}
