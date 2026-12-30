import { type Exercise, footTurn, lerp, SIDES, vec } from '../studio/src/exercise';

const exercise: Exercise = {
  name: 'Dumbbell squat',
  cue: 'Sit down between your heels, chest up.',
  dumbbells: true,
  muscles: { quads: 1, quad: 1, adductor: 0.6 },
  bulge: { quads: [0.004, 0] },
  phases: [
    { name: 'Lower', to: 1, seconds: 1.5 },
    { name: 'Bottom', to: 1, seconds: 0.2 },
    { name: 'Stand up', to: 0, seconds: 1.1 },
    { name: 'Breathe', to: 0, seconds: 0.3 },
  ],
  camera: { yaw: 33, pitch: 10, distance: 7, lookAt: [0.02, 0.055, 0] },
  pose(body, t) {
    body.hips(vec(0, lerp(-0.008, -0.4, t), lerp(0, -0.2, t)), lerp(0, 34, t));
    body.spin('spine04', vec(1, 0, 0), lerp(0, -4, t));
    body.spin('spine02', vec(1, 0, 0), lerp(0, -4, t));
    body.spin('neck02', vec(1, 0, 0), lerp(0, -12, t));
    body.spin('head', vec(1, 0, 0), lerp(0, -8, t));

    for (const [side, mirror] of SIDES) {
      body.step(side, vec(mirror * 0.15, -0.746, 0.02), footTurn(0, mirror * 14), vec(mirror * 0.24, 0, 1));
      body.swing(
        side,
        vec(mirror * lerp(0.16, 0.3, t), -1, 0.02),
        vec(mirror * lerp(0.1, 0.22, t), -1, lerp(0.16, 0.05, t)),
        vec(-1, 0, 0),
        vec(-mirror, 0, 0),
      );
    }
  },
};

export default exercise;
