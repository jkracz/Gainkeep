import * as THREE from 'three';

const VERTEX = /* glsl */ `
varying vec3 vPosition;
void main() {
  vPosition = (modelMatrix * vec4(position, 1.)).xyz;
  gl_Position = projectionMatrix * viewMatrix * vec4(vPosition, 1.);
}
`;

const FRAGMENT = /* glsl */ `
varying vec3 vPosition;
uniform vec3 uFeet[2];
uniform bool uBench;

float blob(vec2 centre, vec2 size) {
  vec2 q = (vPosition.xz - centre) / size;
  return exp(-dot(q, q));
}

void main() {
  float feet = min(blob(uFeet[0].xz, vec2(.09, .17)) + blob(uFeet[1].xz, vec2(.09, .17)), 1.);
  float body = blob((uFeet[0].xz + uFeet[1].xz) * .5, vec2(.42, .34));
  if (uBench) {
    vec2 q = max(abs(vPosition.xz - vec2(0., -.36)) - vec2(.10, .44), 0.) / vec2(.20, .16);
    body = 1.5 * exp(-dot(q, q));
  }
  gl_FragColor = vec4(vec3(0.), .22 * (.75 * feet + .45 * body));
}
`;

/** Soft shadows on the floor, under the feet and the body or bench. */
export function floorShadow(height: number, feet: THREE.Vector3[], bench: boolean) {
  const material = new THREE.ShaderMaterial({
    vertexShader: VERTEX,
    fragmentShader: FRAGMENT,
    transparent: true,
    depthWrite: false,
    uniforms: { uFeet: { value: feet }, uBench: { value: bench } },
  });
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(4, 4), material);
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.y = height;
  mesh.renderOrder = -5;
  return mesh;
}
