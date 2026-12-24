// Turns body landmarks into bone rotations for one skeleton. Pure calculation:
// no files, no browser.
//
// Coordinates here follow the character: metres, +Y up, facing +Z, its left at +X.
import { Matrix4, Quaternion, Vector3 } from "three";
import type { QuaternionTuple, Vector3Tuple } from "three";

/** The landmarks of one picture, each as x, y, z and visibility in one row. */
export interface PoseLandmarks {
  /** In pixels, +Y down. */
  image: number[];
  /** In metres around the hips, as the camera sees them. */
  world: number[];
}

/** A picture of the source; the landmarks are missing when nobody was found. */
export interface Detection extends Partial<PoseLandmarks> {
  atMs: number;
}

/** The body at one moment, with one entry per landmark in each list. */
export interface BodyFrame {
  /** In character coordinates. */
  points: Vector3[];
  /** Pixels, +Y down. */
  image: [number, number][];
  visibility: number[];
}

/** A bone in its rest pose, in world space. */
export interface Joint {
  position: Vector3Tuple;
  rotation: QuaternionTuple;
  parent: string | null;
  /** Rotation of whatever the first bone hangs on, when that is not a bone. */
  base?: QuaternionTuple;
}

/** Bones by name. */
export type Skeleton = Record<string, Joint>;

export interface Motion {
  /** Local rotations by bone name, one per frame. */
  tracks: Record<string, Quaternion[]>;
  /** Height of the hips bone in world space, one per frame. */
  hipsHeight: number[];
  /** Length of the rig's legs over that of the person's. */
  scale: number;
}

/** Frames; the pose at `end` is the one at `start` again. */
export interface Loop {
  start: number;
  end: number;
  seam: number;
}

/** Joint positions of one side of the rig at rest. */
interface SideJoints {
  arm: Vector3;
  fore: Vector3;
  hand: Vector3;
  thigh: Vector3;
  shin: Vector3;
  foot: Vector3;
  toe: Vector3;
}

interface RestPose {
  /** Left, right. */
  sides: SideJoints[];
  hips: Quaternion;
  chest: Quaternion;
  /** Length from the thigh to the foot. */
  leg: number;
}

/** World turns away from the rest pose, by bone name. */
type Turns = Record<string, Quaternion>;

/** Indices of the 33 landmarks MediaPipe reports. */
const NOSE = 0;
const EAR = [7, 8];
const SHOULDER = [11, 12];
const ELBOW = [13, 14];
const WRIST = [15, 16];
const HIP = [23, 24];
const KNEE = [25, 26];
const ANKLE = [27, 28];
const HEEL = [29, 30];
const TOE = [31, 32];
const SIDES = ["Left", "Right"];
const LANDMARKS = 33;

export const REQUIRED_JOINTS = [
  "Hips", "Spine2", "Neck", "Head",
  ...SIDES.flatMap((side) =>
    ["Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"].map((part) => side + part),
  ),
];

const UP = new Vector3(0, 1, 0);
const DEGREE = Math.PI / 180;
// The model puts the nose this much above the ears on a level head.
const NOSE_RISE = 10 * DEGREE;

const middle = (a: Vector3, b: Vector3) => a.clone().add(b).multiplyScalar(0.5);
const between = (from: Vector3, to: Vector3) => to.clone().sub(from).normalize();
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

/** Rotation whose X axis is `side` and whose Y axis is as near `up` as possible. */
function facing(side: Vector3, up: Vector3) {
  const x = side.clone().normalize();
  const z = x.clone().cross(up).normalize();
  return new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(x, z.clone().cross(x), z));
}

/** Rotation with Y along `direction` and X as near `hinge` as possible. */
function along(direction: Vector3, hinge: Vector3) {
  const y = direction.clone().normalize();
  const z = hinge.clone().cross(y).normalize();
  return new Quaternion().setFromRotationMatrix(new Matrix4().makeBasis(y.clone().cross(z), y, z));
}

const turnFrom = (rest: Quaternion, target: Quaternion) => target.clone().multiply(rest.clone().invert());

/**
 * Detections at uneven times -> landmarks at a steady rate, in character
 * coordinates. Short gaps are bridged; `speed` 4 plays the source 4 times faster.
 */
export function resample(detections: Detection[], { fps = 30, smoothMs = 50, speed = 1 } = {}) {
  const found = detections.filter(({ world }) => world) as (Detection & PoseLandmarks)[];
  if (found.length < 3) throw new Error("no person was found in the video");
  const start = found[0].atMs;
  const seconds = (found.at(-1)!.atMs - start) / 1000 / speed;
  const count = Math.floor(seconds * fps + 1e-6) + 1;
  const times = found.map(({ atMs }) => (atMs - start) / 1000 / speed);
  let longestGap = 0;
  for (let i = 1; i < found.length; i += 1) longestGap = Math.max(longestGap, (times[i] - times[i - 1]) * speed);

  // A weighted line fit follows quick moves better than an average of the same width.
  const sigma = smoothMs / 1000;
  const frames: BodyFrame[] = [];
  let from = 0;
  for (let frame = 0; frame < count; frame += 1) {
    const at = frame / fps;
    let nearest = from;
    while (nearest + 1 < times.length && Math.abs(times[nearest + 1] - at) <= Math.abs(times[nearest] - at)) nearest += 1;
    from = nearest;
    let first = Math.max(0, nearest - 1);
    let last = Math.min(times.length - 1, nearest + 1);
    while (first > 0 && at - times[first] < 3 * sigma) first -= 1;
    while (last < times.length - 1 && times[last] - at < 3 * sigma) last += 1;
    let [s0, s1, s2] = [0, 0, 0];
    const parts: [number, number, number][] = [];
    for (let i = first; i <= last; i += 1) {
      const offset = times[i] - at;
      const weight = Math.exp((-offset * offset) / (2 * Math.max(sigma, 1e-4) ** 2)) + 1e-9;
      parts.push([i, offset, weight]);
      s0 += weight;
      s1 += weight * offset;
      s2 += weight * offset * offset;
    }
    const spread = s0 * s2 - s1 * s1;
    const weights = parts.map(([i, offset, weight]): [number, number] => [
      i,
      spread > 1e-15 ? (weight * (s2 - s1 * offset)) / spread : weight / s0,
    ]);
    const read = (list: keyof PoseLandmarks, index: number) => weights.reduce((sum, [i, w]) => sum + w * found[i][list][index], 0);
    frames.push({
      // The camera sees +X to the right, +Y down and +Z away.
      points: Array.from({ length: LANDMARKS }, (_, p) =>
        new Vector3(read("world", p * 4), -read("world", p * 4 + 1), -read("world", p * 4 + 2))),
      image: Array.from({ length: LANDMARKS }, (_, p) => [read("image", p * 4), read("image", p * 4 + 1)]),
      visibility: Array.from({ length: LANDMARKS }, (_, p) => found[nearest].world[p * 4 + 3]),
    });
  }
  return { fps, frames, longestGap };
}

/** Radians around +Y between the camera and the direction the body mostly faces. */
export function mainHeading(frames: BodyFrame[]) {
  const sum = new Vector3();
  const directions = frames.map(({ points }) => {
    const side = between(points[HIP[1]], points[HIP[0]]).add(between(points[SHOULDER[1]], points[SHOULDER[0]]));
    return new Vector3(-side.z, 0, side.x).normalize();
  });
  for (const direction of directions) sum.add(direction);
  // Someone spinning has no main direction; start from the first one.
  const main = sum.length() > frames.length * 0.3 ? sum : directions[0];
  return Math.atan2(main.x, main.z);
}

/**
 * The model leans an upright torso and straight shins forward, more so the more
 * the body faces the camera. Measured on clips that show one moment from the
 * side and from the front; see docs/tools/motion-capture.md.
 */
export function correctLean(frames: BodyFrame[]): BodyFrame[] {
  return frames.map((frame) => {
    const points = frame.points.map((point) => point.clone());
    const pelvis = middle(points[HIP[0]], points[HIP[1]]);
    const side = between(points[HIP[1]], points[HIP[0]]);
    const towardsCamera = Math.max(0, new Vector3(-side.z, 0, side.x).normalize().z);
    const neck = middle(points[SHOULDER[0]], points[SHOULDER[1]]);
    const lean = (3 + 12 * towardsCamera) * DEGREE;
    const moved = neck.clone().sub(pelvis).applyAxisAngle(side, -lean).add(pelvis).sub(neck);
    // Arms and head are not off by this much, so they move without turning.
    for (let i = 0; i < HIP[0]; i += 1) points[i].add(moved);
    for (const leg of [0, 1]) {
      const [knee, ankle] = [points[KNEE[leg]], points[ANKLE[leg]].clone()];
      const bend = between(points[HIP[leg]], knee).angleTo(between(knee, ankle)) / DEGREE;
      const straight = Math.min(1, Math.max(0, (75 - bend) / 45));
      const tilt = (6 + 11 * towardsCamera * straight) * DEGREE;
      const shift = ankle.clone().sub(knee).applyAxisAngle(side, -tilt).add(knee).sub(ankle);
      for (const list of [ANKLE, HEEL, TOE]) points[list[leg]].add(shift);
      // Toes of a flat foot come out too high from the side and too low from the
      // front. On tiptoe the error goes either way, so leave that alone.
      const toes = points[TOE[leg]].sub(points[HEEL[leg]]);
      const rise = Math.asin(toes.y / toes.length()) / DEGREE;
      const level = Math.min(1, Math.max(0, (rise + 35) / 25));
      toes.applyAxisAngle(side, (8 - 16 * towardsCamera) * level * DEGREE).add(points[HEEL[leg]]);
    }
    return { ...frame, points };
  });
}

/** Turn every frame so that the body mostly faces +Z. */
export function faceFront(frames: BodyFrame[], heading = mainHeading(frames)): BodyFrame[] {
  return frames.map((frame) => ({
    ...frame,
    points: frame.points.map((point) => point.clone().applyAxisAngle(UP, -heading)),
  }));
}

const footPoints = [...HEEL, ...TOE];

/** Metres the feet are off the ground, read from the picture of a still camera. */
export function airHeights(frames: BodyFrame[]) {
  const low = frames.map(({ image }) => Math.max(...footPoints.map((i) => image[i][1])));
  const metre = frames.map(({ points, image }) => {
    let [pixels, metres] = [0, 0];
    for (const pairs of [[SHOULDER, HIP], [HIP, KNEE], [KNEE, ANKLE]]) {
      for (const side of [0, 1]) {
        const [a, b] = [pairs[0][side], pairs[1][side]];
        pixels += Math.hypot(image[a][0] - image[b][0], image[a][1] - image[b][1]);
        metres += Math.hypot(points[a].x - points[b].x, points[a].y - points[b].y);
      }
    }
    return pixels / metres;
  });
  const ends = Math.max(1, Math.floor(frames.length * 0.08));
  const mean = (list: number[]) => list.reduce((a, b) => a + b, 0) / list.length;
  const [first, last] = [mean(low.slice(0, ends)), mean(low.slice(-ends))];
  return low.map((y, i) => {
    const ground = lerp(first, last, frames.length < 2 ? 0 : i / (frames.length - 1));
    const height = (ground - y) / metre[i];
    // Less than this is a heel lifting, or noise.
    return height > 0.04 ? height : 0;
  });
}

/** What the rig looks like at rest, in the terms the solver uses. */
function restPose(joints: Skeleton): RestPose {
  const at = (name: string) => new Vector3(...joints[name].position);
  const [left, right] = SIDES.map((side) => ({
    arm: at(`${side}Arm`), fore: at(`${side}ForeArm`), hand: at(`${side}Hand`),
    thigh: at(`${side}UpLeg`), shin: at(`${side}Leg`), foot: at(`${side}Foot`), toe: at(`${side}ToeBase`),
  }));
  const hips = middle(left.thigh, right.thigh);
  const up = between(hips, middle(left.arm, right.arm));
  return {
    sides: [left, right],
    hips: facing(between(right.thigh, left.thigh), up),
    chest: facing(between(right.arm, left.arm), up),
    leg: ((["thigh", "shin", "foot"] as const).reduce((sum, part, i, list) =>
      i === 0 ? 0 : sum + left[list[i - 1]].distanceTo(left[part]), 0)),
  };
}

/**
 * Turns of an upper and a lower limb bone away from the rest pose. The bend
 * decides how the limb is rolled; a nearly straight one follows its parent.
 */
function limb(
  parent: Quaternion,
  restUpper: Vector3,
  restLower: Vector3,
  upper: Vector3,
  lower: Vector3,
  restHinge: Vector3,
) {
  const carried = restUpper.clone().applyQuaternion(parent);
  const swing = new Quaternion().setFromUnitVectors(carried, upper).multiply(parent);
  const usual = restHinge.clone().applyQuaternion(swing);
  const bend = upper.clone().cross(lower);
  const amount = bend.length();
  const hinge = usual.clone();
  if (amount > 1e-6) {
    bend.divideScalar(amount);
    const sure = Math.min(1, Math.max(0, (amount - 0.15) / 0.35)) * Math.max(0, bend.dot(usual));
    hinge.lerp(bend, sure);
  }
  return {
    hinge,
    upper: turnFrom(along(restUpper, restHinge), along(upper, hinge)),
    lower: turnFrom(along(restLower, restHinge), along(lower, hinge)),
  };
}

/** World turns away from the rest pose for the bones of one frame. */
function solveFrame({ points }: BodyFrame, rest: RestPose) {
  const p = (list: number[], side: number) => points[list[side]];
  const up = between(middle(p(HIP, 0), p(HIP, 1)), middle(p(SHOULDER, 0), p(SHOULDER, 1)));
  const hips = turnFrom(rest.hips, facing(between(p(HIP, 1), p(HIP, 0)), up));
  const chest = turnFrom(rest.chest, facing(between(p(SHOULDER, 1), p(SHOULDER, 0)), up));

  const ears = between(p(EAR, 1), p(EAR, 0));
  const nose = between(middle(p(EAR, 0), p(EAR, 1)), points[NOSE]);
  const forward = nose.applyAxisAngle(ears, NOSE_RISE);
  const head = facing(ears, forward.clone().cross(ears));

  const turns: Turns = {
    Hips: hips,
    Spine: hips.clone().slerp(chest, 1 / 3),
    Spine1: hips.clone().slerp(chest, 2 / 3),
    Spine2: chest,
    Neck: chest.clone().slerp(head, 0.5),
    Head: head,
  };
  SIDES.forEach((name, side) => {
    const bone = rest.sides[side];
    const arm = limb(
      chest,
      between(bone.arm, bone.fore),
      between(bone.fore, bone.hand),
      between(p(SHOULDER, side), p(ELBOW, side)),
      between(p(ELBOW, side), p(WRIST, side)),
      new Vector3(-1, 0, 0),
    );
    turns[`${name}Arm`] = arm.upper;
    turns[`${name}ForeArm`] = arm.lower;
    const leg = limb(
      hips,
      between(bone.thigh, bone.shin),
      between(bone.shin, bone.foot),
      between(p(HIP, side), p(KNEE, side)),
      between(p(KNEE, side), p(ANKLE, side)),
      new Vector3(1, 0, 0),
    );
    turns[`${name}UpLeg`] = leg.upper;
    turns[`${name}Leg`] = leg.lower;
    // The rig stands on flat feet, and heel to toe is level then.
    const flat = bone.toe.clone().sub(bone.foot).setY(0).normalize();
    const across = UP.clone().cross(flat);
    turns[`${name}Foot`] = turnFrom(
      along(flat, across),
      along(between(p(HEEL, side), p(TOE, side)), leg.hinge),
    );
  });
  return turns;
}

/**
 * Bone rotations for `joints`: `{ name: { position, rotation, parent } }` with
 * the rest pose in world space. Returns local rotations and the hips' height.
 */
export function solveMotion(
  frames: BodyFrame[],
  joints: Skeleton,
  { air = null }: { air?: number[] | null } = {},
): Motion {
  const missing = REQUIRED_JOINTS.filter((name) => !joints[name]);
  if (missing.length > 0) throw new Error(`the skeleton has no ${missing.join(", ")}`);
  const rest = restPose(joints);
  const restRotation = (name: string) => new Quaternion(...joints[name].rotation);
  const legs = frames.map(({ points }) =>
    [0, 1].reduce((sum, side) =>
      sum + points[HIP[side]].distanceTo(points[KNEE[side]]) + points[KNEE[side]].distanceTo(points[ANKLE[side]]), 0) / 2);
  const leg = legs.reduce((a, b) => a + b, 0) / legs.length;
  const scale = rest.leg / leg;
  const tracks: Motion["tracks"] = {};
  const hipsHeight: number[] = [];
  frames.forEach((frame, i) => {
    const turns = solveFrame(frame, rest);
    const world: Record<string, Quaternion> = {};
    const worldOf = (name: string): Quaternion => {
      if (world[name]) return world[name];
      const { parent } = joints[name];
      if (turns[name]) world[name] = turns[name].clone().multiply(restRotation(name));
      else if (parent == null || !joints[parent]) world[name] = restRotation(name);
      else {
        // Bones without a landmark keep their place on the parent.
        const local = restRotation(parent).invert().multiply(restRotation(name));
        world[name] = worldOf(parent).clone().multiply(local);
      }
      return world[name];
    };
    for (const name of Object.keys(turns)) {
      if (!joints[name]) continue;
      const { parent } = joints[name];
      const base = joints[parent!] ? worldOf(parent!) : new Quaternion(...(joints[name].base ?? [0, 0, 0, 1]));
      const local = base.clone().invert().multiply(worldOf(name)).normalize();
      const track = (tracks[name] ??= []);
      const before = track.at(-1);
      if (before && before.dot(local) < 0) local.set(-local.x, -local.y, -local.z, -local.w);
      track.push(local);
    }
    hipsHeight.push(plantedHeight(turns, joints, rest) + (air?.[i] ?? 0) * scale);
  });
  return { tracks, hipsHeight, scale };
}

/** Height of the hips bone that puts the lower foot of the posed rig on the ground. */
function plantedHeight(turns: Turns, joints: Skeleton, rest: RestPose) {
  const ground = Math.min(...SIDES.map((side) => joints[`${side}ToeBase`].position[1]));
  const hips = new Vector3(...joints.Hips.position);
  let lowest = Infinity;
  rest.sides.forEach((bone, side) => {
    const name = SIDES[side];
    const step = (from: Vector3, to: Vector3, turn: Quaternion) => to.clone().sub(from).applyQuaternion(turn);
    const ankle = step(hips, bone.thigh, turns.Hips)
      .add(step(bone.thigh, bone.shin, turns[`${name}UpLeg`]))
      .add(step(bone.shin, bone.foot, turns[`${name}Leg`]));
    // The heel is under the ankle, as low as the ball of the foot.
    const heel = bone.foot.clone().setY(bone.toe.y);
    for (const end of [bone.toe, heel]) {
      lowest = Math.min(lowest, ankle.clone().add(step(bone.foot, end, turns[`${name}Foot`])).y);
    }
  });
  return ground - lowest;
}

/** Directions that say what the pose looks like, for comparing two moments. */
function shape({ points }: BodyFrame) {
  const pairs = [0, 1].flatMap((side) => [
    [SHOULDER, ELBOW], [ELBOW, WRIST], [HIP, KNEE], [KNEE, ANKLE],
  ].map(([a, b]) => between(points[a[side]], points[b[side]])));
  pairs.push(between(points[HIP[1]], points[HIP[0]]), between(points[SHOULDER[1]], points[SHOULDER[0]]));
  return pairs.flatMap((v) => v.toArray());
}

const distance = (a: number[], b: number[]) => Math.sqrt(a.reduce((sum, value, i) => sum + (value - b[i]) ** 2, 0));

/**
 * The shortest stretch that ends in the pose it began with. `null` when nothing
 * repeats. `seam` compares the jump at the loop with the size of the motion.
 */
export function findLoop(frames: BodyFrame[], fps: number, { min = 0.4, max = 3 } = {}): Loop | null {
  const shapes = frames.map(shape);
  const change = shapes.map((value, i) => {
    const [a, b] = [shapes[Math.max(0, i - 1)], shapes[Math.min(shapes.length - 1, i + 1)]];
    return value.map((_, k) => (b[k] - a[k]) * fps * 0.05);
  });
  const states = shapes.map((value, i) => [...value, ...change[i]]);
  let best: Loop | null = null;
  const candidates: Loop[] = [];
  for (let length = Math.ceil(min * fps); length <= Math.min(max * fps, frames.length - 1); length += 1) {
    for (let start = 0; start + length < frames.length; start += 1) {
      const gap = distance(states[start], states[start + length]);
      let reach = 0;
      for (let i = start; i < start + length; i += 2) reach = Math.max(reach, distance(states[start], states[i]));
      const candidate = { start, end: start + length, seam: gap / Math.max(reach, 0.2) };
      candidates.push(candidate);
      if (!best || candidate.seam < best.seam) best = candidate;
    }
  }
  if (!best || best.seam > 0.45) return null;
  // Two strides close about as well as one; keep one.
  const close = candidates.filter(({ seam }) => seam <= best.seam + 0.08);
  // A still person gives more candidates than a call can take as arguments.
  const shortest = close.reduce((least, { start, end }) => Math.min(least, end - start), Infinity);
  return close
    .filter(({ start, end }) => end - start <= shortest * 1.15)
    .reduce((a, b) => (a.seam <= b.seam ? a : b));
}

/** Cut a motion to `[start, end]` and spread the leftover jump over the loop. */
export function closeLoop({ tracks, hipsHeight, ...rest }: Motion, { start, end }: Pick<Loop, "start" | "end">): Motion {
  const length = end - start;
  const closed: Motion["tracks"] = {};
  for (const [name, track] of Object.entries(tracks)) {
    const fix = track[end].clone().invert().multiply(track[start]);
    if (fix.w < 0) fix.set(-fix.x, -fix.y, -fix.z, -fix.w);
    closed[name] = track.slice(start, end + 1).map((rotation, i) =>
      rotation.clone().multiply(new Quaternion().slerp(fix, i / length)).normalize());
    for (let i = 1; i < closed[name].length; i += 1) {
      const q = closed[name][i];
      if (closed[name][i - 1].dot(q) < 0) q.set(-q.x, -q.y, -q.z, -q.w);
    }
  }
  const jump = hipsHeight[start] - hipsHeight[end];
  return {
    ...rest,
    tracks: closed,
    hipsHeight: hipsHeight.slice(start, end + 1).map((height, i) => height + (jump * i) / length),
  };
}

/** Metres per second the standing foot slides back under the hips. */
export function naturalPace(frames: BodyFrame[], fps: number) {
  const speeds: number[] = [];
  for (let i = 1; i < frames.length - 1; i += 1) {
    const low = [0, 1].map((side) => (frames[i].points[HEEL[side]].y + frames[i].points[TOE[side]].y) / 2);
    const side = low[0] < low[1] ? 0 : 1;
    // With both feet near the ground neither is sure to be the standing one.
    if (Math.abs(low[0] - low[1]) < 0.02) continue;
    const foot = (frame: BodyFrame) => middle(frame.points[HEEL[side]], frame.points[TOE[side]]);
    speeds.push((-(foot(frames[i + 1]).z - foot(frames[i - 1]).z) * fps) / 2);
  }
  if (speeds.length === 0) return 0;
  speeds.sort((a, b) => a - b);
  return Math.max(0, speeds[Math.floor(speeds.length / 2)]);
}

/** Share of frames in which each limb was hidden from the camera. */
export function hiddenLimbs(frames: BodyFrame[]) {
  const limbs = { "left arm": [13, 15], "right arm": [14, 16], "left leg": [25, 27], "right leg": [26, 28] };
  return Object.fromEntries(
    Object.entries(limbs).map(([name, indices]) => [
      name,
      frames.filter(({ visibility }) => indices.some((i) => visibility[i] < 0.5)).length / frames.length,
    ]),
  );
}
