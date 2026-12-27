import { MathUtils, Quaternion, Vector3 } from 'three';
import type { Poser, Side } from './figure/poser';

export interface Phase {
  name: string;
  /** Where in the lift this phase ends: 0 is the start position, 1 is the other end. */
  to: number;
  seconds: number;
}

export interface Camera {
  /** Degrees round the figure. 0 is straight in front, positive moves to the figure's left. */
  yaw: number;
  /** Degrees above the horizon. */
  pitch: number;
  /** Metres from the point it looks at. */
  distance: number;
  lookAt: [x: number, y: number, z: number];
}

export interface Exercise {
  name: string;
  cue: string;
  dumbbells?: boolean;
  /** Height of the bench pad, in metres. */
  bench?: number;
  /** The figure lies on its back, on the bench if there is one. */
  lying?: boolean;
  /** How hard each muscle works, from 0 to 1. This is what turns red. */
  muscles: Record<string, number>;
  /** How far a muscle bulges, in metres, at 0 and at 1. */
  bulge?: Record<string, [start: number, end: number]>;
  phases: Phase[];
  camera: Camera;
  /** Puts the body in position for a point in the lift, `t` from 0 to 1. */
  pose: (body: Poser, t: number) => void;
}

/** Left and right, with the sign that mirrors x from one side to the other. */
export const SIDES: [side: Side, mirror: 1 | -1][] = [
  ['L', 1],
  ['R', -1],
];

export const vec = (x: number, y: number, z: number) => new Vector3(x, y, z);
export const lerp = MathUtils.lerp;
export const radians = MathUtils.degToRad;

/**
 * How a foot is turned, in degrees. `toesDown` tips it forward, then `toesOut` turns it about `vertical`.
 * For a figure lying down, straight up from the floor is vec(0, 0, 1).
 */
export const footTurn = (toesDown: number, toesOut = 0, vertical = vec(0, 1, 0)) =>
  new Quaternion()
    .setFromAxisAngle(vertical, radians(toesOut))
    .multiply(new Quaternion().setFromAxisAngle(vec(1, 0, 0), radians(toesDown)));

export const repLength = (exercise: Exercise) =>
  exercise.phases.reduce((total, phase) => total + phase.seconds, 0);

const ease = (x: number) => (1 - Math.cos(Math.PI * MathUtils.clamp(x, 0, 1))) / 2;

/** How far through the lift the figure is, 0 to 1, at a given second of the rep. */
export function liftAt(exercise: Exercise, seconds: number) {
  let from = exercise.phases.at(-1)?.to ?? 0;
  for (const phase of exercise.phases) {
    if (seconds <= phase.seconds) return from + (phase.to - from) * ease(seconds / phase.seconds);
    seconds -= phase.seconds;
    from = phase.to;
  }
  return from;
}
