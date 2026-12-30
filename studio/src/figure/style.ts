import { Vector3 } from 'three';

/** The look of every figure: a grey anatomy drawing with the worked muscles in red. */
export const STYLE = {
  /** Shadow, middle and light. */
  skin: ['#4a4a4c', '#a0a0a2', '#ffffff'],
  /** Worked muscles: deep, middle, bright, and the pale edge where a muscle fades out. */
  worked: ['#6b0f08', '#cc381c', '#f0734f', '#ffccbd'],
  line: '#212121',
  outline: '#292929',
  hair: '#2b2b2d',
  iris: '#6f7377',
  top: '#3a3b3f',
  shorts: '#3f4043',
  benchPad: '#54565b',
  benchFrame: '#d9dadd',
  weights: '#1b1c1e',
  background: '#ffffff',
} as const;

/** A colour as three numbers from 0 to 1, passed to the shaders unchanged. */
export const rgb = (hex: string) =>
  new Vector3(...([1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255) as [number, number, number]));

/** Uniforms every material shares. */
export const shared = {
  uLight: { value: new Vector3(-0.45, 0.7, 0.6).normalize() },
  /** Outline width, as a fraction of the picture's height. */
  uLineWidth: { value: 0.001 },
  uAspect: { value: 1 },
};
