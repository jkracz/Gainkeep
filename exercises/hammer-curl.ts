import { type Exercise, footTurn, lerp, radians, SIDES, vec } from '../studio/src/exercise';

const exercise: Exercise = {
  name: 'Hammer curl',
  cue: 'Elbows stay at your sides, thumbs point up.',
  dumbbells: true,
  muscles: { biceps: 1, brachialis: 0.9, brachioradialis: 0.9 },
  bulge: { biceps: [0, 0.011], brachialis: [0, 0.004], brachioradialis: [0, 0.004] },
  phases: [
    { name: 'Lift', to: 1, seconds: 1.0 },
    { name: 'Squeeze', to: 1, seconds: 0.3 },
    { name: 'Lower', to: 0, seconds: 1.5 },
    { name: 'Hang', to: 0, seconds: 0.3 },
  ],
  camera: { yaw: 27, pitch: 9, distance: 7, lookAt: [-0.02, 0.055, 0] },
  pose(body, t) {
    body.hips(vec(0, -0.006, 0));
    body.spin('spine03', vec(1, 0, 0), lerp(1, -2, t));
    body.spin('neck02', vec(1, 0, 0), lerp(2, 0, t));

    const elbowForward = radians(lerp(-2, 10, t));
    const curl = radians(lerp(16, 124, t));
    for (const [side, mirror] of SIDES) {
      body.spin(`clavicle.${side}`, vec(0, 0, 1), mirror * -5);
      body.step(side, vec(mirror * 0.15, -0.746, 0.02), footTurn(0, mirror * 12), vec(mirror * 0.25, 0, 1));
      body.swing(
        side,
        vec(mirror * 0.13, -Math.cos(elbowForward), Math.sin(elbowForward)),
        vec(mirror * 0.1, -Math.cos(curl), Math.sin(curl)),
        vec(-1, 0, 0),
        vec(-mirror, 0, 0),
        lerp(0, 6, t),
      );
    }
  },
};

export default exercise;
