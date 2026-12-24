// Find which way a generated character faces. Image-to-3D services choose the
// direction themselves, and some choose a different one for each subject.
import type { CharacterKind } from "./character-pipeline-utils.ts";

export type Vec3 = [number, number, number];
/** Corner positions. */
export type Triangle = [Vec3, Vec3, Vec3];

const CELLS = 40;
const SAMPLES = 4000;
// Heights of the sole and of the lower leg, as shares of the body height. These
// gave the right direction for 14 human and robot models from seven services.
const SOLE = 0.06;
const LOWER_LEG: [number, number] = [0.12, 0.25];
// Below this share of the body height the front and the back look alike.
const UNCERTAIN = 0.01;

const rotate = ([x, y, z]: Vec3, degrees: number): Vec3 => {
  const angle = (degrees * Math.PI) / 180;
  const [c, s] = [Math.cos(angle), Math.sin(angle)];
  return [x * c + z * s, y, -x * s + z * c];
};

const mean = (values: number[]) => values.reduce((a, b) => a + b, 0) / Math.max(1, values.length);

const quantile = (values: number[], q: number) => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor((sorted.length - 1) * q)];
};

const range = (values: number[]): [number, number] => {
  let [lo, hi] = [Infinity, -Infinity];
  for (const value of values) {
    if (value < lo) lo = value;
    if (value > hi) hi = value;
  }
  return [lo, hi];
};

/** Points spread evenly over the surface, however uneven the triangles are. */
function sampleSurface(triangles: Triangle[]) {
  const areas = triangles.map(([a, b, c]) => {
    const u = a.map((value, i) => b[i] - value);
    const v = a.map((value, i) => c[i] - value);
    return Math.hypot(u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]);
  });
  const step = areas.reduce((sum, area) => sum + area, 0) / SAMPLES;
  const points: Vec3[] = [];
  let next = step / 2;
  let walked = 0;
  triangles.forEach(([a, b, c], index) => {
    walked += areas[index];
    for (; next < walked && points.length < SAMPLES; next += step) {
      // A low-discrepancy pair keeps the result the same on every run.
      let s = (points.length * 0.754877666) % 1;
      let t = (points.length * 0.569840291) % 1;
      if (s + t > 1) [s, t] = [1 - s, 1 - t];
      points.push(a.map((value, i) => value + (b[i] - value) * s + (c[i] - value) * t) as Vec3);
    }
  });
  return points;
}

/** Share of points whose mirror image across x = center lands on the model. */
function mirrorScore(points: Vec3[], center: number, cell: number) {
  const occupied = new Set();
  const key = (x: number, y: number, z: number) => `${x},${y},${z}`;
  const at = (value: number) => Math.floor(value / cell);
  for (const [x, y, z] of points) occupied.add(key(at(x - center), at(y), at(z)));
  let hits = 0;
  for (const [x, y, z] of points) {
    if (occupied.has(key(at(center - x), at(y), at(z)))) hits += 1;
  }
  return hits / points.length;
}

function bestCenter(points: Vec3[], cell: number) {
  const xs = points.map((point) => point[0]);
  const [from, to] = [quantile(xs, 0.3), quantile(xs, 0.7)];
  let best = { score: -1, center: 0 };
  for (let i = 0; i <= 12; i += 1) {
    const center = from + ((to - from) * i) / 12;
    const score = mirrorScore(points, center, cell);
    if (score > best.score) best = { score, center };
  }
  return best;
}

function symmetryTurn(points: Vec3[], cell: number) {
  let best = { score: -1, turn: 0, center: 0 };
  const consider = (turn: number) => {
    const { score, center } = bestCenter(points.map((point) => rotate(point, turn)), cell);
    if (score > best.score) best = { score, turn, center };
  };
  // Most models are square to an axis, so a tie keeps the straight answer.
  consider(0);
  consider(90);
  for (let turn = 6; turn < 180; turn += 6) if (turn !== 90) consider(turn);
  const coarse = best.turn;
  for (let offset = -4; offset <= 4; offset += 2) if (offset !== 0) consider(coarse + offset);
  return best;
}

/** How clearly the model faces +Z, as a share of its height. Negative means -Z. */
function frontSign(points: Vec3[], center: number, kind: CharacterKind) {
  const [low, high] = range(points.map((point) => point[1]));
  const height = high - low;
  if (kind === "dragon") {
    // The head end is raised and the tail end is low. Skip the wings.
    const [left, right] = range(points.map((point) => point[0]));
    const body = points.filter((point) => Math.abs(point[0] - center) < (right - left) * 0.08);
    const zs = body.map((point) => point[2]);
    const [back, front] = [quantile(zs, 0.15), quantile(zs, 0.85)];
    const head = mean(body.filter((point) => point[2] > front).map((point) => point[1]));
    const tail = mean(body.filter((point) => point[2] < back).map((point) => point[1]));
    return (head - tail) / height;
  }
  // Toes reach further from the ankle than the heel does.
  const slice = (from: number, to: number) =>
    points
      .filter((point) => point[1] >= low + height * from && point[1] < low + height * to)
      .map((point) => point[2]);
  const [heel, toe] = range(slice(0, SOLE));
  return ((heel + toe) / 2 - mean(slice(...LOWER_LEG))) / height;
}

/**
 * Degrees around +Y that turn the model to face +Z, and whether the front could
 * be told from the back.
 */
export function turnToFront(triangles: Triangle[], kind: CharacterKind) {
  const points = sampleSurface(triangles);
  if (points.length === 0) return { turn: 0, certain: false };
  const extents = [0, 1, 2].map((axis) => {
    const [lo, hi] = range(points.map((point) => point[axis]));
    return hi - lo;
  });
  const { turn, center } = symmetryTurn(points, Math.max(...extents) / CELLS);
  const turned = points.map((point) => rotate(point, turn));
  const front = frontSign(turned, center, kind);
  const facing = front >= 0 ? turn : turn + 180;
  return {
    turn: ((((facing + 180) % 360) + 360) % 360) - 180,
    certain: Math.abs(front) >= UNCERTAIN,
  };
}
