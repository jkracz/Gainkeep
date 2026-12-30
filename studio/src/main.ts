import { liftAt, repLength } from './exercise';
import { EXERCISES } from './exercises';
import type { FigureName } from './figure/figure';
import { createRenderer, ExerciseScene } from './scene';

/** Half the size of the finished picture, which is drawn at two pixels per point. */
const WIDTH = 720;
const HEIGHT = 900;

const canvas = document.querySelector<HTMLCanvasElement>('#view')!;
const renderer = createRenderer(canvas, WIDTH, HEIGHT);

let current: ExerciseScene | undefined;

/** What scripts/render.mjs uses to draw. */
const studio = {
  exercises: [...EXERCISES.keys()],

  async load(id: string, who: FigureName) {
    const exercise = EXERCISES.get(id);
    if (!exercise) throw new Error(`No exercise called ${id}`);
    const scene = await ExerciseScene.load(exercise, who, WIDTH / HEIGHT);
    current?.dispose();
    current = scene;
    const picture = (t: number) => {
      scene.pose(t);
      scene.draw(renderer);
      return canvas.toDataURL('image/png').split(',')[1]!;
    };
    this.atLift = picture;
    this.atSecond = (seconds) => picture(liftAt(exercise, seconds));
    return { seconds: repLength(exercise) };
  },

  /** Draws a moment and returns it as a base64 PNG. Call load first. */
  atLift: (_t: number): string => '',
  atSecond: (_seconds: number): string => '',
};

declare global {
  interface Window {
    studio: typeof studio;
  }
}
window.studio = studio;
