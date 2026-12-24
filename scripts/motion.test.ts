import assert from "node:assert/strict";
import { test } from "node:test";

import { Document, NodeIO } from "@gltf-transform/core";
import type { Node } from "@gltf-transform/core";
import { Quaternion, Vector3 } from "three";
import type { QuaternionTuple, Vector3Tuple } from "three";

import type { CharacterIndex } from "./character-pipeline-utils.ts";
import { addMotion, readSkeleton } from "./motion-glb.ts";
import {
  REQUIRED_JOINTS,
  airHeights,
  closeLoop,
  correctLean,
  faceFront,
  findLoop,
  mainHeading,
  naturalPace,
  resample,
  solveMotion,
} from "./motion-solve.ts";
import type { BodyFrame, Detection, Joint, Motion, Skeleton } from "./motion-solve.ts";
import { chooseRange, parseMotionArgs, sourceRecord, thinFrames, useMotion } from "./motion-utils.ts";
import type { MovingCharacter } from "./motion-utils.ts";

const DEGREE = Math.PI / 180;
const base = ["stroll", "--url", "https://example.com/v", "--character", "knight", "--as", "walk"];

/** Angles in degrees, left before right; positive swings forward. */
interface Pose {
  thigh?: number[];
  knee?: number[];
  arm?: number[];
  elbow?: number[];
  turn?: number;
}

/** Landmarks of a person facing +Z. Angles in degrees; positive swings forward. */
function person({ thigh = [0, 0], knee = [0, 0], arm = [0, 0], elbow = [0, 0], turn = 0 }: Pose = {}) {
  const points = Array.from({ length: 33 }, () => new Vector3());
  const down = (degrees: number, length: number) => new Vector3(0, -length * Math.cos(degrees * DEGREE), length * Math.sin(degrees * DEGREE));
  [1, -1].forEach((x, side) => {
    points[7 + side].set(x * 0.08, 0.65, 0);
    points[11 + side].set(x * 0.18, 0.5, 0);
    points[13 + side].copy(points[11 + side]).add(down(arm[side], 0.3));
    points[15 + side].copy(points[13 + side]).add(down(arm[side] + elbow[side], 0.25));
    points[23 + side].set(x * 0.1, 0, 0);
    points[25 + side].copy(points[23 + side]).add(down(thigh[side], 0.45));
    points[27 + side].copy(points[25 + side]).add(down(thigh[side] - knee[side], 0.45));
    points[29 + side].copy(points[27 + side]).add(new Vector3(0, -0.05, -0.05));
    points[31 + side].copy(points[29 + side]).add(new Vector3(0, 0, 0.2));
  });
  points[0].set(0, 0.65 + 0.1 * Math.tan(10 * DEGREE), 0.1);
  return points.map((point) => point.applyAxisAngle(new Vector3(0, 1, 0), turn * DEGREE));
}

const frame = (pose?: Pose): BodyFrame => {
  const points = person(pose);
  return { points, image: points.map(({ x, y }) => [x * 100, -y * 100]), visibility: points.map(() => 1) };
};

/** A walk at 1 cycle per second, seen for `seconds`. */
const walk = (seconds: number, fps = 30) =>
  Array.from({ length: seconds * fps + 1 }, (_, i) => {
    const swing = Math.sin((i / fps) * 2 * Math.PI) * 25;
    const lift = (phase: number) => Math.max(0, Math.cos((i / fps) * 2 * Math.PI + phase)) * 40;
    return frame({ thigh: [swing, -swing], knee: [lift(0), lift(Math.PI)], arm: [-swing, swing], elbow: [15, 15] });
  });

/** A rig whose bones point every way, as those of the rigging service do. */
function rig() {
  const joint = (parent: string | null, position: Vector3Tuple, axis: Vector3Tuple = [0, 0, 1], angle = 0): Joint => ({
    parent, position, base: [0, 0, 0, 1],
    rotation: new Quaternion().setFromAxisAngle(new Vector3(...axis).normalize(), angle).toArray() as QuaternionTuple,
  });
  const joints: Skeleton = {
    Hips: joint(null, [0, 1, 0]),
    Spine: joint("Hips", [0, 1.1, 0], [1, 0, 0], 0.2),
    Spine1: joint("Spine", [0, 1.2, 0]),
    Spine2: joint("Spine1", [0, 1.3, 0]),
    Neck: joint("Spine2", [0, 1.5, 0]),
    Head: joint("Neck", [0, 1.6, 0], [0, 1, 0], 0.3),
  };
  for (const [side, x] of [["Left", 1], ["Right", -1]] as const) {
    Object.assign(joints, {
      [`${side}Shoulder`]: joint("Spine2", [x * 0.05, 1.45, 0], [0, 0, 1], x * 1.5),
      [`${side}Arm`]: joint(`${side}Shoulder`, [x * 0.18, 1.45, 0], [1, 2, 0], x * 1.2),
      [`${side}ForeArm`]: joint(`${side}Arm`, [x * 0.35, 1.2, 0], [0, 1, 1], 2),
      [`${side}Hand`]: joint(`${side}ForeArm`, [x * 0.5, 0.98, 0.02], [1, 0, 1], 1),
      [`${side}UpLeg`]: joint("Hips", [x * 0.1, 0.95, 0], [0, 0, 1], Math.PI),
      [`${side}Leg`]: joint(`${side}UpLeg`, [x * 0.11, 0.5, 0.01], [0, 1, 3], 3),
      [`${side}Foot`]: joint(`${side}Leg`, [x * 0.12, 0.08, 0], [1, 0, 0], 1),
      [`${side}ToeBase`]: joint(`${side}Foot`, [x * 0.14, 0, 0.12], [1, 0, 0], 1.5),
    });
  }
  return joints;
}

/** Direction from joint `a` to its child `b` once the motion is applied. */
function posed(joints: Skeleton, tracks: Motion["tracks"], index: number, a: string, b: string) {
  const rest = (name: string) => new Quaternion(...joints[name].rotation);
  const world = (name: string): Quaternion => {
    const { parent } = joints[name];
    const up = parent ? world(parent) : new Quaternion();
    const local = tracks[name]?.[index] ?? (parent ? rest(parent).invert().multiply(rest(name)) : rest(name));
    return up.clone().multiply(local);
  };
  return new Vector3(...joints[b].position)
    .sub(new Vector3(...joints[a].position))
    .applyQuaternion(rest(a).invert())
    .applyQuaternion(world(a))
    .normalize();
}

const near = (actual: number, expected: number, tolerance: number, message?: string) =>
  assert.ok(Math.abs(actual - expected) <= tolerance, `${message ?? ""} ${actual} is not near ${expected}`);

test("the limbs of any rig point the way the person's do", () => {
  const joints = rig();
  const pose = { thigh: [80, -20], knee: [100, 5], arm: [120, -30], elbow: [60, 10] };
  const frames = [frame(pose)];
  const { tracks } = solveMotion(frames, joints);
  const { points } = frames[0];
  for (const [side, name] of [[0, "Left"], [1, "Right"]] as const) {
    for (const [a, b, from, to] of [
      ["Arm", "ForeArm", 11, 13], ["ForeArm", "Hand", 13, 15], ["UpLeg", "Leg", 23, 25], ["Leg", "Foot", 25, 27],
    ] as const) {
      const expected = points[to + side].clone().sub(points[from + side]).normalize();
      near(posed(joints, tracks, 0, name + a, name + b).angleTo(expected), 0, 1e-5, `${name}${a}`);
    }
  }
});

test("standing straight keeps the head, the feet and the height of the rest pose", () => {
  const joints = rig();
  const { tracks, hipsHeight } = solveMotion([frame()], joints);
  near(posed(joints, tracks, 0, "Neck", "Head").angleTo(new Vector3(0, 1, 0)), 0, 0.02);
  near(posed(joints, tracks, 0, "LeftFoot", "LeftToeBase").y, new Vector3(0.02, -0.08, 0.12).normalize().y, 0.02);
  near(hipsHeight[0], 1, 0.02);
});

test("bending the knees lowers the hips instead of lifting the feet", () => {
  const { hipsHeight } = solveMotion([frame(), frame({ thigh: [70, 70], knee: [110, 110] })], rig());
  assert.ok(hipsHeight[1] < hipsHeight[0] - 0.2, String(hipsHeight));
});

test("a skeleton without the needed bones is refused by name", () => {
  const joints = rig();
  delete joints.LeftFoot;
  assert.throws(() => solveMotion([frame()], joints), /LeftFoot/);
  assert.ok(REQUIRED_JOINTS.includes("LeftFoot"));
});

test("the walking direction does not depend on where the camera stood", () => {
  const frames = [-20, 0, 20].map((wobble) => frame({ turn: 70 + wobble }));
  near(mainHeading(frames) / DEGREE, 70, 0.01);
  near(mainHeading(faceFront(frames)), 0, 1e-6);
});

test("one cycle is cut out of a longer walk and closes without a jump", () => {
  const frames = walk(3);
  const loop = findLoop(frames, 30)!;
  near(loop.end - loop.start, 30, 1, "frames per cycle");
  const closed = closeLoop(solveMotion(frames, rig()), loop);
  for (const [name, track] of Object.entries(closed.tracks)) {
    near(track[0].angleTo(track.at(-1)!), 0, 1e-6, name);
  }
  near(closed.hipsHeight[0], closed.hipsHeight.at(-1)!, 1e-9);
});

test("a movement that never returns has no loop", () => {
  const frames = Array.from({ length: 60 }, (_, i) => frame({ arm: [i * 2.5, i * 2.5], thigh: [i, 0] }));
  assert.equal(findLoop(frames, 30), null);
});

test("a person who stands still for the whole range has a loop", () => {
  const still = Array.from({ length: 900 }, () => frame());
  assert.ok(findLoop(still, 30, { max: 10 }));
});

test("the pace is the speed of the standing foot under the hips", () => {
  // The low foot moves back 0.02 a frame while the other hangs higher.
  const frames = Array.from({ length: 10 }, (_, i) => {
    const one = frame({ thigh: [0, 30], knee: [0, 80] });
    for (const k of [29, 31]) one.points[k].z -= i * 0.02;
    return one;
  });
  near(naturalPace(frames, 30), 0.02 * 30, 1e-6);
});

test("a jump is read from the picture and small lifts are ignored", () => {
  const frames = Array.from({ length: 21 }, (_, i) => {
    const one = frame();
    const lift = i >= 8 && i <= 12 ? 0.3 : i === 4 ? 0.02 : 0;
    one.image = one.image.map(([x, y]) => [x, y - lift * 100]);
    return one;
  });
  const heights = airHeights(frames);
  near(heights[10], 0.3, 1e-6);
  assert.equal(heights[4], 0);
  assert.equal(heights[0], 0);
});

test("the lean correction is larger when the person faces the camera", () => {
  const lean = (turn: number) => {
    const { points } = correctLean([frame({ turn })])[0];
    const neck = points[11].clone().add(points[12]).multiplyScalar(0.5);
    return neck.angleTo(new Vector3(0, 1, 0)) / DEGREE;
  };
  near(lean(0), 15, 0.1);
  near(lean(90), 3, 0.1);
});

test("resampling bridges a gap, plays slow motion faster and turns the axes", () => {
  const flat = (list: number[][]) => list.flatMap((values) => [...values, 1]);
  const detections = Array.from({ length: 41 }, (_, i): Detection => {
    const world = flat(Array.from({ length: 33 }, () => [i * 0.01, 0.5, 0.25]));
    return i > 10 && i < 14 ? { atMs: i * 50 } : { atMs: i * 50, world, image: world };
  });
  const { frames, longestGap } = resample(detections, { fps: 30, speed: 2 });
  assert.equal(frames.length, 31);
  near(longestGap, 0.2, 1e-9);
  // One second of motion covers two of the video, also across the gap.
  near(frames[9].points[0].x, 0.12, 1e-6);
  near(frames[15].points[0].x, 0.2, 1e-6);
  near(frames[0].points[0].y, -0.5, 1e-6);
  near(frames[0].points[0].z, -0.25, 1e-6);
  assert.throws(() => resample([{ atMs: 0 }]), /no person/);
});

test("a motion is written into a model and replaces an older one of the same name", async () => {
  const document = new Document();
  document.createBuffer();
  const joints = rig();
  const nodes: Record<string, Node> = {};
  const holder = document.createNode("Armature").setTranslation([0, 0.5, 0]).setScale([2, 2, 2]);
  document.createScene().addChild(holder);
  const skin = document.createSkin();
  for (const [name, { parent, position, rotation }] of Object.entries(joints)) {
    const from: Pick<Joint, "position" | "rotation"> = parent ? joints[parent] : { position: [0, 0, 0], rotation: [0, 0, 0, 1] };
    const back = new Quaternion(...from.rotation).invert();
    nodes[name] = document.createNode(name)
      .setTranslation(new Vector3(...position).sub(new Vector3(...from.position)).applyQuaternion(back).toArray() as Vector3Tuple)
      .setRotation(back.clone().multiply(new Quaternion(...rotation)).toArray() as QuaternionTuple);
    (nodes[parent!] ?? holder).addChild(nodes[name]);
    skin.addJoint(nodes[name]);
  }
  holder.setSkin(skin);
  const plain = await new NodeIO().writeBinary(document);
  const read = await readSkeleton(plain);
  near(read.Hips.position[1], 2.5, 1e-5);
  const motion = { fps: 30, ...solveMotion(walk(1), read) };
  const once = await addMotion(plain, "stroll", motion);
  const twice = await addMotion(once, "stroll", motion);
  near(twice.length, once.length, 16, "size after replacing");
  const [animation, ...others] = (await new NodeIO().readBinary(twice)).getRoot().listAnimations();
  assert.equal(others.length, 0);
  assert.equal(animation.getName(), "stroll");
  const hips = animation.listChannels().find((channel) => channel.getTargetPath() === "translation")!;
  // Stored in the space of the parent, which is moved and scaled.
  near(hips.getSampler()!.getOutput()!.getElement<number[]>(0, [])[1], (motion.hipsHeight[0] - 0.5) / 2, 1e-5);
});

test("options are read and mistakes are named", () => {
  const options = parseMotionArgs([...base, "--from", "1:02.5", "--to", "70", "--crop", "1,2,30,40", "--speed", "4"]);
  assert.equal(options.from, 62.5);
  assert.equal(options.to, 70);
  assert.deepEqual(options.crop, [1, 2, 30, 40]);
  assert.equal(options.loop, true);
  assert.equal(parseMotionArgs([...base, "--no-loop"]).loop, false);
  assert.equal(parseMotionArgs([...base.slice(0, -1), "jump"]).loop, false);
  for (const [extra, message] of [
    [["--from", "x"], /--from/],
    [["--from", "5", "--to", "4"], /later/],
    [["--crop", "1,2,3"], /--crop/],
    [["--speed", "0"], /--speed/],
    [["--video", "a.mp4"], /either/],
    [["--url", "--exec"], /needs a value/],
    [["--url", "file:///etc/passwd"], /web address/],
    [["--as", "swim"], /--as/],
    [["--character", "../x"], /--character/],
    [["--nope", "1"], /unknown option/],
  ] satisfies [string[], RegExp][]) {
    assert.throws(() => parseMotionArgs([...base, ...extra]), message);
  }
});

test("options in one argument keep a URL with & whole", () => {
  const url = "https://www.youtube.com/watch?v=abc&t=2";
  const together = parseMotionArgs(["stroll", `--url ${url} --character knight --as walk`]);
  assert.equal(together.url, url);
  assert.deepEqual(parseMotionArgs(["stroll", "--url", url, "--character", "knight", "--as", "walk"]), together);
  const spaced = parseMotionArgs(["stroll", "--video", "my walk.mp4", "--character", "knight", "--as", "walk"]);
  assert.equal(spaced.video, "my walk.mp4");
});

test("a long video needs a range and a long range is refused", () => {
  assert.deepEqual(chooseRange({ from: 0, to: null, ranged: false }, 9), { from: 0, to: 9 });
  assert.equal(chooseRange({ from: 0, to: null, ranged: false }, 600), null);
  assert.deepEqual(chooseRange({ from: 5, to: 99, ranged: true }, 12), { from: 5, to: 12 });
  assert.throws(() => chooseRange({ from: 0, to: 60, ranged: true }, 600), /within/);
  assert.throws(() => chooseRange({ from: 20, to: null, ranged: true }, 12), /after the end/);
});

test("60 fps sources are halved and 24 fps ones kept", () => {
  const frames = (fps: number) => Array.from({ length: fps }, (_, i) => ({ atMs: (i * 1000) / fps }));
  assert.equal(thinFrames(frames(60)).length, 30);
  assert.equal(thinFrames(frames(30)).length, 30);
  assert.equal(thinFrames(frames(24)).length, 24);
});

test("the character list records the clip, its pace and where it came from", () => {
  const index: CharacterIndex<MovingCharacter> = {
    version: 1,
    characters: [
      { id: "a", motions: { idle: "x" } },
      { id: "knight", motions: { idle: "x", walk: "y" }, paces: { walk: 1, run: 2 } },
    ],
  };
  const info = { title: "Walk", author: "Someone", url: "https://example.com/v", license: null };
  const source = sourceRecord(info, { url: "https://example.com/v" }, { from: 1, to: 2 });
  assert.equal(source.license, "not stated");
  const next = useMotion(index, { character: "knight", as: "walk", clip: "stroll", pace: 0.6, source });
  assert.deepEqual(next.characters[0], index.characters[0]);
  assert.deepEqual(next.characters[1].motions, { idle: "x", walk: "stroll" });
  assert.deepEqual(next.characters[1].paces, { walk: 0.6, run: 2 });
  assert.equal(next.characters[1].sources!.walk.author, "Someone");
  const still = useMotion(next, { character: "knight", as: "walk", clip: "z", pace: 0, source });
  assert.deepEqual(still.characters[1].paces, { run: 2 });
});
