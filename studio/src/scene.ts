import * as THREE from 'three';
import { bench } from './equipment/bench';
import { dumbbell } from './equipment/dumbbell';
import { type Exercise, radians, SIDES, vec } from './exercise';
import { Figure, type FigureName } from './figure/figure';
import { shared, STYLE } from './figure/style';
import { floorShadow } from './floor';

/** Height of the floor under a standing figure's bare feet. The figure's origin is near its waist. */
const STANDING_FLOOR = -0.818;
/** From the back's surface to the figure's origin when it lies on a bench or on the floor. */
const LYING_ON_BENCH = 0.095;
const LYING_ON_FLOOR = 0.13;

/** One figure doing one exercise. */
export class ExerciseScene {
  private scene = new THREE.Scene();
  private camera: THREE.PerspectiveCamera;
  private dumbbells: THREE.Group[] = [];

  static async load(exercise: Exercise, who: FigureName, aspect: number) {
    return new ExerciseScene(exercise, await Figure.load(who, !!exercise.lying), aspect);
  }

  private constructor(
    private exercise: Exercise,
    private figure: Figure,
    aspect: number,
  ) {
    this.scene.background = new THREE.Color(STYLE.background);
    this.scene.add(figure.group);
    figure.setWork(exercise.muscles);
    if (exercise.lying) {
      figure.group.rotation.x = -Math.PI / 2;
      figure.group.position.y = exercise.bench ? exercise.bench + LYING_ON_BENCH : LYING_ON_FLOOR;
    }
    if (exercise.dumbbells) {
      this.dumbbells = SIDES.map(() => dumbbell(figure.dumbbellSize));
      this.scene.add(...this.dumbbells);
    }

    this.pose(0);
    if (exercise.bench) this.scene.add(bench(exercise.bench, figure.worldPosition('head', 'tail').z + 0.05));
    const feet = SIDES.map(([side]) =>
      figure.worldPosition(`foot.${side}`).add(vec(0, 0, exercise.bench ? 0.06 : 0.05)),
    );
    this.scene.add(floorShadow(exercise.lying ? 0 : STANDING_FLOOR, feet, !!exercise.bench));

    const { yaw, pitch, distance, lookAt } = exercise.camera;
    this.camera = new THREE.PerspectiveCamera(16, aspect, 0.5, 40);
    this.camera.position
      .setFromSphericalCoords(distance, radians(90 - pitch), radians(yaw))
      .add(new THREE.Vector3(...lookAt));
    this.camera.lookAt(...lookAt);
  }

  /** Puts everything in place for a point in the lift, from 0 to 1. */
  pose(t: number) {
    const { exercise, figure } = this;
    figure.poser.reset();
    exercise.pose(figure.poser, t);
    figure.setBulge(
      Object.fromEntries(
        Object.entries(exercise.bulge ?? {}).map(([name, [start, end]]) => [name, start + (end - start) * t]),
      ),
    );
    figure.group.updateMatrixWorld(true);
    this.dumbbells.forEach((weight, i) => this.putInHand(weight, SIDES[i]![0]));
  }

  draw(renderer: THREE.WebGLRenderer) {
    renderer.render(this.scene, this.camera);
  }

  /** Frees the graphics memory. The textures stay, because every figure shares them. */
  dispose() {
    this.scene.traverse((object) => {
      if (!(object instanceof THREE.Mesh)) return;
      object.geometry.dispose();
      object.material.dispose();
      if (object instanceof THREE.SkinnedMesh) object.skeleton.dispose();
    });
  }

  private putInHand(weight: THREE.Group, side: string) {
    const at = (bone: string, end?: 'tail') => this.figure.worldPosition(`${bone}.${side}`, end);
    weight.position.copy(at('finger3-1')).lerp(at('finger3-2', 'tail'), 0.5).lerp(at('wrist'), 0.06);
    const alongKnuckles = at('finger2-1').sub(at('finger5-1')).normalize();
    weight.quaternion.setFromUnitVectors(vec(1, 0, 0), alongKnuckles);
  }
}

export function createRenderer(canvas: HTMLCanvasElement, width: number, height: number) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: true });
  renderer.outputColorSpace = THREE.LinearSRGBColorSpace;
  renderer.setPixelRatio(2);
  renderer.setSize(width, height);
  shared.uLineWidth.value = 1.7 / height;
  shared.uAspect.value = height / width;
  return renderer;
}
