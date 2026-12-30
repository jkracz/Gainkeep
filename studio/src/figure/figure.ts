import * as THREE from 'three';
import { type Garment, GARMENTS } from './garments';
import { Poser } from './poser';
import {
  CLOTH_FRAGMENT,
  EYE_FRAGMENT,
  FIGURE_OUTLINE_FRAGMENT,
  FIGURE_VERTEX,
  FLAT_FRAGMENT,
  HAIR_FRAGMENT,
  PROP_VERTEX,
  SKIN_FRAGMENT,
} from './shaders';
import { rgb, shared, STYLE } from './style';

export type FigureName = 'man' | 'woman';

interface FigureSpec {
  hair: string;
  /** Hair that hangs down needs a second shape for lying on a bench. */
  hairLying: string;
  wears: Garment[];
  /** Muscle bulge compared with what the exercise asks for. */
  bulge: number;
  /** Dumbbell size compared with full size. */
  dumbbells: number;
}

const FIGURES: Record<FigureName, FigureSpec> = {
  man: { hair: 'short', hairLying: 'short', wears: ['shorts'], bulge: 1, dumbbells: 1 },
  woman: {
    hair: 'ponytail',
    hairLying: 'ponytail-lying',
    wears: ['sportsTop', 'shorts'],
    bulge: 0.5,
    dumbbells: 0.78,
  },
};

const ARRAY_TYPES = { float32: Float32Array, uint32: Uint32Array, uint16: Uint16Array, uint8: Uint8Array };

/** What's in a figure's .json file. The arrays are slices of the .bin file next to it. */
interface FigureFile {
  arrays: Record<string, { off: number; len: number; type: keyof typeof ARRAY_TYPES }>;
  groups: string[];
  swell: string[];
  bones: { name: string; parent: number; head: number[]; tail: number[] }[];
  eyes: { center: [number, number, number]; radius: number }[];
}

/** Hair, relative to the head joint: points, normals, triangles, and coordinates along and across the strands. */
interface HairFile {
  p: number[];
  n: number[];
  i: number[];
  a: number[];
}

async function get(path: string) {
  const response = await fetch(path);
  if (!response.ok) throw new Error(`Couldn't load ${path}`);
  return response;
}
const getJson = async <T>(path: string) => (await get(path)).json() as Promise<T>;

async function getTexture(path: string) {
  const texture = await new THREE.TextureLoader().loadAsync(path);
  texture.colorSpace = THREE.NoColorSpace;
  texture.anisotropy = 16;
  return texture;
}

/** Both figures use the same three pictures, so they're loaded once and kept. */
let textures: Promise<Record<string, THREE.Texture>> | undefined;

async function loadTextures() {
  const [tInk, tMask, tShade] = await Promise.all(['/ink.png', '/mask.png', '/shade.png'].map(getTexture));
  return { tInk: tInk!, tMask: tMask!, tShade: tShade! };
}

export class Figure {
  readonly group = new THREE.Group();
  readonly poser: Poser;
  readonly dumbbellSize: number;
  private work = new Float32Array(40);
  private bulges = [new THREE.Vector4(), new THREE.Vector4()];

  static async load(name: FigureName, lying: boolean) {
    const spec = FIGURES[name];
    textures ??= loadTextures();
    const [file, data, hair, pictures] = await Promise.all([
      getJson<FigureFile>(`/${name}.json`),
      get(`/${name}.bin`).then((response) => response.arrayBuffer()),
      getJson<HairFile>(`/${name}-hair-${lying ? spec.hairLying : spec.hair}.json`),
      textures,
    ]);
    return new Figure(spec, file, data, hair, pictures);
  }

  private constructor(
    private spec: FigureSpec,
    private file: FigureFile,
    data: ArrayBuffer,
    hair: HairFile,
    textures: Record<string, THREE.Texture>,
  ) {
    this.dumbbellSize = spec.dumbbells;
    const bones = this.buildBones();
    this.buildBody(bones, this.buildGeometry(data), textures);
    this.poser = new Poser(
      bones,
      file.bones.map((bone) => bone.head),
    );
    this.buildEyes();
    this.buildHair(hair);
  }

  /** Sets which muscles are red, and how strongly, from 0 to 1. */
  setWork(muscles: Record<string, number>) {
    this.work.fill(0);
    for (const [name, amount] of Object.entries(muscles))
      this.work[this.muscle(name, this.file.groups)] = amount;
  }

  /** Sets how far muscles bulge, in metres. */
  setBulge(muscles: Record<string, number>) {
    for (const vector of this.bulges) vector.set(0, 0, 0, 0);
    for (const [name, amount] of Object.entries(muscles)) {
      const i = this.muscle(name, this.file.swell);
      this.bulges[i >> 2]!.setComponent(i & 3, amount * this.spec.bulge);
    }
  }

  /** Where one end of a bone is in the scene. */
  worldPosition(boneName: string, end: 'head' | 'tail' = 'head') {
    const bone = this.poser.bone(boneName);
    const { head, tail } = this.file.bones.find((b) => b.name === boneName)!;
    const local =
      end === 'head' ? new THREE.Vector3() : new THREE.Vector3(...tail).sub(new THREE.Vector3(...head));
    return bone.localToWorld(local);
  }

  private muscle(name: string, names: string[]) {
    const i = names.indexOf(name);
    if (!name || i < 0)
      throw new Error(`No muscle called ${name}. There are: ${names.filter(Boolean).join(', ')}`);
    return i;
  }

  private buildBones() {
    const bones = this.file.bones.map(({ name }) => Object.assign(new THREE.Bone(), { name }));
    this.file.bones.forEach(({ head, parent }, i) => {
      const from = this.file.bones[parent]?.head ?? [0, 0, 0];
      bones[i]!.position.set(head[0]! - from[0]!, head[1]! - from[1]!, head[2]! - from[2]!);
      (bones[parent] ?? this.group).add(bones[i]!);
    });
    this.group.updateMatrixWorld(true);
    return bones;
  }

  private buildGeometry(data: ArrayBuffer) {
    const geometry = new THREE.BufferGeometry();
    const array = (name: string) => {
      const { type, off, len } = this.file.arrays[name]!;
      return new ARRAY_TYPES[type](data, off, len);
    };
    const add = (attribute: string, name: string, size: number, normalized = false) =>
      geometry.setAttribute(attribute, new THREE.BufferAttribute(array(name), size, normalized));
    add('position', 'position', 3);
    add('normal', 'normal', 3);
    add('uv', 'uv', 2);
    add('smoothPosition', 'smooth', 3);
    add('smoothNormal', 'smoothN', 3);
    add('chart', 'canon', 4);
    add('skinIndex', 'joint0', 4);
    add('skinWeight', 'weight0', 4, true);
    add('skinIndexB', 'joint1', 4);
    add('skinWeightB', 'weight1', 4, true);
    add('bulge0', 'swell0', 4, true);
    add('bulge1', 'swell1', 4, true);
    geometry.setIndex(new THREE.BufferAttribute(array('index'), 1));
    return geometry;
  }

  private buildBody(
    bones: THREE.Bone[],
    geometry: THREE.BufferGeometry,
    textures: Record<string, THREE.Texture>,
  ) {
    const skeleton = new THREE.Skeleton(bones);
    const worn = [0, 1].map((i) => (this.spec.wears[i] ? GARMENTS[this.spec.wears[i]] : 0));
    const uniforms = {
      ...shared,
      ...Object.fromEntries(Object.entries(textures).map(([name, value]) => [name, { value }])),
      uWork: { value: this.work },
      uBulge: { value: this.bulges },
      uWorn: { value: worn },
      uLine: { value: rgb(STYLE.line) },
      uHair: { value: rgb(STYLE.hair) },
      uSkin: { value: STYLE.skin.map(rgb) },
      uWorked: { value: STYLE.worked.map(rgb) },
      uOutlineColour: { value: rgb(STYLE.outline) },
    };
    const addLayer = (garment: number, fragmentShader: string, outline: boolean, cloth?: string) => {
      const material = new THREE.ShaderMaterial({
        vertexShader: FIGURE_VERTEX,
        fragmentShader,
        side: outline ? THREE.BackSide : THREE.DoubleSide,
        uniforms: {
          ...uniforms,
          uGarment: { value: garment },
          uOutline: { value: outline },
          ...(cloth && { uCloth: { value: rgb(cloth) } }),
        },
      });
      const mesh = new THREE.SkinnedMesh(geometry, material);
      mesh.bind(skeleton, new THREE.Matrix4());
      mesh.frustumCulled = false;
      this.group.add(mesh);
    };
    addLayer(0, SKIN_FRAGMENT, false);
    addLayer(0, FIGURE_OUTLINE_FRAGMENT, true);
    for (const garment of this.spec.wears) {
      addLayer(GARMENTS[garment], CLOTH_FRAGMENT, false, garment === 'shorts' ? STYLE.shorts : STYLE.top);
      addLayer(GARMENTS[garment], FIGURE_OUTLINE_FRAGMENT, true);
    }
  }

  private buildEyes() {
    for (const { center, radius } of this.file.eyes) {
      const material = new THREE.ShaderMaterial({
        vertexShader: PROP_VERTEX,
        fragmentShader: EYE_FRAGMENT,
        uniforms: {
          ...shared,
          uOutline: { value: false },
          uSide: { value: Math.sign(center[0]) },
          uIris: { value: rgb(STYLE.iris) },
        },
      });
      const eye = new THREE.Mesh(new THREE.SphereGeometry(radius * 0.985, 48, 32), material);
      eye.position.set(...center).sub(this.poser.rest('head'));
      this.poser.bone('head').add(eye);
    }
  }

  private buildHair(hair: HairFile) {
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(hair.p, 3));
    geometry.setAttribute('normal', new THREE.Float32BufferAttribute(hair.n, 3));
    geometry.setAttribute('strand', new THREE.Float32BufferAttribute(hair.a, 2));
    geometry.setIndex(new THREE.Uint32BufferAttribute(hair.i, 1));
    const material = new THREE.ShaderMaterial({
      defines: { STRANDS: true },
      vertexShader: PROP_VERTEX,
      fragmentShader: HAIR_FRAGMENT,
      side: THREE.DoubleSide,
      uniforms: { ...shared, uOutline: { value: false }, uColour: { value: rgb(STYLE.hair) } },
    });
    this.poser
      .bone('head')
      .add(new THREE.Mesh(geometry, material), new THREE.Mesh(geometry, outlineMaterial()));
  }
}

/** Draws a prop's outline: its back faces, pushed outwards. */
export const outlineMaterial = () =>
  new THREE.ShaderMaterial({
    vertexShader: PROP_VERTEX,
    fragmentShader: FLAT_FRAGMENT,
    side: THREE.BackSide,
    uniforms: { ...shared, uOutline: { value: true }, uColour: { value: rgb(STYLE.outline) } },
  });
