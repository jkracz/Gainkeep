import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { outlineMaterial } from '../figure/figure';
import { PROP_VERTEX } from '../figure/shaders';
import { rgb, shared, STYLE } from '../figure/style';

const FRAGMENT = /* glsl */ `
varying vec3 vNormal2, vView;
uniform vec3 uLight, uColour;
void main() {
  vec3 n = normalize(vNormal2), v = normalize(vView);
  float light = mix(.55, 1.08, smoothstep(-.6, .9, dot(n, uLight)));
  gl_FragColor = vec4(uColour * light + .10 * pow(max(dot(n, normalize(uLight + v)), 0.), 18.), 1.);
}
`;

const material = (colour: string) =>
  new THREE.ShaderMaterial({
    vertexShader: PROP_VERTEX,
    fragmentShader: FRAGMENT,
    uniforms: { ...shared, uOutline: { value: false }, uColour: { value: rgb(colour) } },
  });

/** A flat bench, a metre long. `height` is the top of the pad, and `headEnd` is where it starts along z. */
export function bench(height: number, headEnd: number) {
  const group = new THREE.Group();
  const pad = material(STYLE.benchPad);
  const frame = material(STYLE.benchFrame);
  const outline = outlineMaterial();
  const box = (
    width: number,
    tall: number,
    deep: number,
    corner: number,
    fill: THREE.Material,
    y: number,
    z: number,
  ) => {
    const geometry = new RoundedBoxGeometry(width, tall, deep, 6, corner);
    for (const layer of [fill, outline]) {
      const mesh = new THREE.Mesh(geometry, layer);
      mesh.position.set(0, y, z);
      group.add(mesh);
    }
  };
  const middle = headEnd + 0.5;
  box(0.27, 0.065, 1, 0.028, pad, height - 0.0325, middle);
  box(0.055, 0.05, 0.86, 0.008, frame, height - 0.092, middle);
  for (const z of [headEnd + 0.16, headEnd + 0.84]) {
    box(0.055, height - 0.13, 0.055, 0.008, frame, (height - 0.1) / 2 + 0.015, z);
    box(0.46, 0.045, 0.06, 0.012, frame, 0.0225, z);
  }
  return group;
}
