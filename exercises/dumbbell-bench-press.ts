import { type Exercise, footTurn, lerp, SIDES, vec } from '../studio/src/exercise';

const exercise: Exercise = {
  name: 'Dumbbell bench press',
  cue: 'Lower until your elbows are level with the bench.',
  dumbbells: true,
  bench: 0.45,
  lying: true,
  muscles: { pec: 1, triceps: 0.75, delt: 0.55 },
  bulge: { triceps: [0.006, 0], pec: [0.006, 0] },
  phases: [
    { name: 'Lower', to: 1, seconds: 1.5 },
    { name: 'Bottom', to: 1, seconds: 0.2 },
    { name: 'Press', to: 0, seconds: 1.0 },
    { name: 'Top', to: 0, seconds: 0.3 },
  ],
  camera: { yaw: 7, pitch: 40, distance: 6.7, lookAt: [0, 0.5, -0.16] },
  pose(body, t) {
    body.spin('neck01', vec(1, 0, 0), -8);
    body.spin('neck02', vec(1, 0, 0), -5);
    body.spin('head', vec(1, 0, 0), 9);

    for (const [side, mirror] of SIDES) {
      body.spin(`clavicle.${side}`, vec(0, 1, 0), mirror * lerp(-4, 6, t));

      const shoulder = body.at(`upperarm01.${side}`);
      const upperArm = body.rest(`upperarm01.${side}`).distanceTo(body.rest(`lowerarm01.${side}`));
      const forearm = body.rest(`lowerarm01.${side}`).distanceTo(body.rest(`wrist.${side}`));
      // Hands start above the shoulders, just wide enough that the dumbbells don't touch, and end beside the chest.
      const hand = vec(
        mirror * lerp(0.21, Math.abs(shoulder.x) + upperArm * 0.86, t),
        lerp(shoulder.y - 0.03, shoulder.y - 0.12, t),
        shoulder.z + lerp((upperArm + forearm) * 1.08, forearm + 0.02, t),
      );
      body.grip(side, hand, vec(-mirror, lerp(0, 0.25, t), 0), vec(mirror, -0.45, -0.5));

      // Feet flat on the floor, turned out a little. The body lies along y, so the floor is behind it.
      const foot = footTurn(90, mirror * 14, vec(0, 0, 1));
      body.step(side, vec(mirror * 0.25, -0.4, -0.457), foot, vec(mirror * 0.45, -1, 0.55));
    }
  },
};

export default exercise;
