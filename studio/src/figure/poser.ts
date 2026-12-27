import { type Bone, MathUtils, Matrix4, Quaternion, Vector3 } from 'three';

export type Side = 'L' | 'R';

const X = new Vector3(1, 0, 0);
const { degToRad } = MathUtils;

const turnAbout = (axis: Vector3, degrees: number) =>
  new Quaternion().setFromAxisAngle(axis.clone().normalize(), degToRad(degrees));

const basis = (a: Vector3, b: Vector3) => {
  const x = a.clone().normalize();
  const y = b.clone().addScaledVector(x, -b.dot(x)).normalize();
  return new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(x, y, x.clone().cross(y)));
};

/** The rotation that takes direction a0 to a1 and, as nearly as it can, b0 to b1. */
const carry = (a0: Vector3, b0: Vector3, a1: Vector3, b1: Vector3) =>
  basis(a1, b1).multiply(basis(a0, b0).invert());

/** The part of `a` at right angles to `u`. */
const across = (a: Vector3, u: Vector3) => a.clone().addScaledVector(u, -a.dot(u)).normalize();

/** Two sticks of length l1 and l2 joined between `from` and `to`. The joint bends towards `pole`. */
function bend(from: Vector3, to: Vector3, l1: number, l2: number, pole: Vector3) {
  const direction = to.clone().sub(from);
  const reach = Math.min(direction.length(), (l1 + l2) * 0.9992);
  direction.normalize();
  const out = across(pole, direction);
  const along = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach);
  const joint = from
    .clone()
    .addScaledVector(direction, along)
    .addScaledVector(out, Math.sqrt(Math.max(0, l1 * l1 - along * along)));
  const end = from.clone().addScaledVector(direction, reach);
  return {
    upper: joint.clone().sub(from).normalize(),
    lower: end.clone().sub(joint).normalize(),
    hinge: out.clone().cross(direction).normalize(),
  };
}

/**
 * Moves the skeleton. Positions are metres and directions are in the body's own space:
 * x to the figure's left, y towards the head, z out of the chest.
 */
export class Poser {
  private bones = new Map<string, Bone>();
  private restPositions = new Map<string, Vector3>();
  private home: Vector3;

  constructor(bones: Bone[], restPositions: number[][]) {
    bones.forEach((bone, i) => {
      this.bones.set(bone.name, bone);
      this.restPositions.set(bone.name, new Vector3(...restPositions[i]!));
    });
    this.home = this.bone('root').position.clone();
  }

  bone(name: string) {
    const bone = this.bones.get(name);
    if (!bone) throw new Error(`No bone called ${name}. There are: ${[...this.bones.keys()].join(', ')}`);
    return bone;
  }

  /** Where a joint is when the figure stands at rest. */
  rest(name: string) {
    this.bone(name);
    return this.restPositions.get(name)!.clone();
  }

  /** Where a joint is now. */
  at(name: string) {
    let bone = this.bone(name);
    const position = bone.position.clone();
    while ((bone.parent as Bone | null)?.isBone) {
      bone = bone.parent as Bone;
      position.applyQuaternion(bone.quaternion).add(bone.position);
    }
    return position;
  }

  reset() {
    this.bone('root').position.copy(this.home);
    for (const bone of this.bones.values()) bone.quaternion.identity();
  }

  /** Moves the whole body, and tilts it forward from the hips. */
  hips(move: Vector3, tilt = 0) {
    const root = this.bone('root');
    root.position.copy(this.home).add(move);
    root.quaternion.copy(turnAbout(X, tilt));
  }

  /** Turns a joint about an axis, on top of what it inherits from the joints above it. */
  spin(name: string, axis: Vector3, degrees: number) {
    const inherited = this.inherited(name);
    this.bone(name)
      .quaternion.copy(inherited.clone().invert())
      .multiply(turnAbout(axis, degrees))
      .multiply(inherited);
  }

  /**
   * Closes the hand round a handle that passes through `at`. `thumb` is the direction along the handle
   * on the thumb side, and the elbow points towards `elbow`.
   */
  grip(side: Side, at: Vector3, thumb: Vector3, elbow: Vector3) {
    const { knuckles, forward } = this.closeHand(side);
    const fist = this.fist(side);
    const shoulder = this.at(`upperarm01.${side}`);
    const [upper, lower] = this.lengths(`upperarm01.${side}`, `lowerarm01.${side}`, `wrist.${side}`);

    // The hand decides where the wrist is, and the wrist decides the forearm the hand follows. This settles quickly.
    let arm = bend(shoulder, at, upper, lower, elbow);
    let hand = across(arm.lower, thumb);
    for (let i = 0; i < 12; i++) {
      hand = across(arm.lower, thumb);
      const wrist = at.clone().sub(fist.clone().applyQuaternion(carry(knuckles, forward, thumb, hand)));
      arm = bend(shoulder, wrist, upper, lower, elbow);
    }
    this.layArm(side, arm.upper, arm.lower, arm.hinge, hand, thumb);
  }

  /** Points the upper arm and forearm along two directions, palm facing `palm`. `cock` bends the wrist, in degrees. */
  swing(side: Side, upper: Vector3, lower: Vector3, hinge: Vector3, palm: Vector3, cock = 0) {
    this.closeHand(side);
    const mirror = side === 'L' ? 1 : -1;
    const u = upper.clone().normalize();
    const l = lower.clone().normalize();
    const thumb = palm.clone().cross(l).multiplyScalar(mirror).normalize();
    const hand = l.clone().applyQuaternion(turnAbout(palm, cock * mirror));
    this.layArm(side, u, l, across(hinge, u), hand, across(thumb, hand));
  }

  /** Puts the ankle at a point, with the foot turned as given. The knee points towards `knee`. */
  step(side: Side, ankle: Vector3, foot: Quaternion, knee: Vector3) {
    const names = [`upperleg01.${side}`, `lowerleg01.${side}`, `foot.${side}`] as const;
    const [hip0, knee0, ankle0] = names.map((name) => this.rest(name)) as [Vector3, Vector3, Vector3];
    const leg = bend(this.at(names[0]), ankle, ...this.lengths(...names), knee);
    this.layUpperLimb(`upperleg01.${side}`, `upperleg02.${side}`, knee0.clone().sub(hip0), X, leg, 0.5);
    this.setTurn(`lowerleg01.${side}`, carry(ankle0.sub(knee0).normalize(), X, leg.lower, leg.hinge));
    this.bone(`lowerleg02.${side}`).quaternion.identity();
    this.setTurn(`foot.${side}`, foot);
  }

  /** The rotation a joint gets from the joints above it. */
  private inherited(name: string) {
    const total = new Quaternion();
    let parent = this.bone(name).parent as Bone | null;
    while (parent?.isBone) {
      total.premultiply(parent.quaternion);
      parent = parent.parent as Bone | null;
    }
    return total;
  }

  /** Gives a joint a total rotation away from rest, whatever the joints above it are doing. */
  private setTurn(name: string, turn: Quaternion) {
    this.bone(name).quaternion.copy(this.inherited(name).invert().multiply(turn));
  }

  private lengths(a: string, b: string, c: string): [number, number] {
    return [this.rest(a).distanceTo(this.rest(b)), this.rest(b).distanceTo(this.rest(c))];
  }

  /** Two directions in the resting hand: across the knuckles towards the thumb, and wrist to knuckles. */
  private handAxes(side: Side) {
    return {
      knuckles: this.rest(`finger2-1.${side}`)
        .sub(this.rest(`finger5-1.${side}`))
        .normalize(),
      forward: this.rest(`finger3-1.${side}`)
        .sub(this.rest(`wrist.${side}`))
        .normalize(),
    };
  }

  private closeHand(side: Side) {
    const mirror = side === 'L' ? 1 : -1;
    const { knuckles, forward } = this.handAxes(side);
    const palm = forward.clone().cross(knuckles).normalize();
    const curl = (name: string, axis: Vector3, degrees: number) =>
      this.bone(`${name}.${side}`).quaternion.copy(turnAbout(axis, degrees));
    for (let finger = 2; finger <= 5; finger++) {
      const extra = 3 * (finger - 2);
      curl(`finger${finger}-1`, knuckles, -mirror * (62 + extra));
      curl(`finger${finger}-2`, knuckles, -mirror * (78 + extra));
      curl(`finger${finger}-3`, knuckles, -mirror * (42 + extra));
    }
    curl('finger1-1', forward, mirror * 30);
    curl('finger1-2', palm, -30);
    curl('finger1-3', palm, -35);
    return { knuckles, forward };
  }

  /** The middle of the closed fist, measured from the wrist. */
  private fist(side: Side) {
    const wrist = this.at(`wrist.${side}`);
    const turn = this.inherited(`wrist.${side}`).multiply(this.bone(`wrist.${side}`).quaternion);
    return this.at(`finger3-1.${side}`)
      .lerp(this.at(`finger3-3.${side}`), 0.5)
      .lerp(wrist, 0.06)
      .sub(wrist)
      .applyQuaternion(turn.invert());
  }

  /** Twist is shared between a limb's two upper bones, so the skin doesn't wring like a cloth. */
  private layUpperLimb(
    first: string,
    second: string,
    along: Vector3,
    hinge0: Vector3,
    to: { upper: Vector3; hinge: Vector3 },
    share: number,
  ) {
    const along0 = along.normalize();
    const inherited = this.inherited(first);
    const full = carry(along0, hinge0, to.upper, to.hinge);
    const untwisted = new Quaternion()
      .setFromUnitVectors(along0.clone().applyQuaternion(inherited), to.upper)
      .multiply(inherited);
    this.setTurn(first, untwisted.slerp(full, share));
    this.setTurn(second, full);
  }

  private layArm(side: Side, upper: Vector3, lower: Vector3, hinge: Vector3, hand: Vector3, thumb: Vector3) {
    const elbow = this.rest(`lowerarm01.${side}`);
    const upper0 = elbow
      .clone()
      .sub(this.rest(`upperarm01.${side}`))
      .normalize();
    const lower0 = this.rest(`wrist.${side}`).sub(elbow).normalize();
    const hinge0 = upper0.clone().cross(lower0).normalize();
    const { knuckles, forward } = this.handAxes(side);

    this.layUpperLimb(`upperarm01.${side}`, `upperarm02.${side}`, upper0, hinge0, { upper, hinge }, 0.45);

    const straight = carry(lower0, hinge0, lower, hinge);
    const turned = carry(lower0, knuckles, lower, thumb);
    this.setTurn(`lowerarm01.${side}`, straight.clone().slerp(turned, 0.12));
    this.setTurn(`lowerarm02.${side}`, straight.clone().slerp(turned, 0.62));
    this.setTurn(`wrist.${side}`, carry(knuckles, forward, thumb, hand));
  }
}
