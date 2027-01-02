type Point = readonly [number, number, number];
type Body = readonly number[];
type Joint = readonly number[];
type Command = (...args: number[]) => number;
type Query = (...args: number[]) => readonly number[];
/** The exports used here. The generated types are not in the repository. */
interface Exports {
  memory: WebAssembly.Memory;
  world3_strides(): readonly [bigint, bigint];
  cell_node3_stride(): bigint;
  joint3_stride(): bigint;
  put_joint3: Command;
  put_body3: Command;
  read_body3: Query;
  apply_force3: Command;
  apply_torque3: Command;
  apply_impulse3: Command;
  set_velocity3: Command;
  set_spin3: Command;
  set_restitution3: Command;
  step_3d: Query;
}
interface Guest { wasm: Exports; base: number }
interface Options {
  gravity?: Point;
  /** Edge of a broadphase cell. About the size of a common body is best. */
  cell?: number;
  hertz?: number;
  damping?: number;
  substeps?: number;
  velocityIterations?: number;
  relaxIterations?: number;
  /** Of distance_joint3 and ball_joint3. Bodies with a joint still collide. */
  joints?: readonly Joint[];
}

const NOWHERE = 0xffffffff;
// Enough for a floor of 1000 by 1000 cells. Larger ones need a larger cell.
const MAX_CELLS = 2 ** 22;

function checked(result: readonly number[] | number): readonly number[] {
  const [status, ...values] = typeof result === 'number' ? [result] : result;
  if (status !== 0) throw new RangeError('Lyren slice or arithmetic error ' + status);
  return values;
}

function triple(p: readonly number[]): Point {
  if (p.length !== 3 || !p.every(Number.isFinite)) throw new TypeError('Expected three coordinates');
  return p as Point;
}

function count(n: number, least: number): number {
  if (!Number.isInteger(n) || n < least || n > 0x7fffffff) throw new RangeError('Invalid count');
  return n;
}

/** A world of bodies such as ball, block and crate with its own memory. */
export function createWorld3d({ wasm, base }: Guest, bodies: readonly Body[], {
  gravity = [0, -9.8, 0], cell = 1, hertz = 30, damping = 1,
  substeps = 4, velocityIterations = 1, relaxIterations = 0, joints = [],
}: Options = {}) {
  let [gx, gy, gz] = triple(gravity);
  let last = [gx, gy, gz];
  if (!(cell > 0) || !Number.isFinite(cell)) throw new RangeError('Invalid cell size');
  if (![hertz, damping].every(n => Number.isFinite(n) && n >= 0)) throw new RangeError('Invalid spring');
  count(substeps, 1);
  count(velocityIterations, 0);
  count(relaxIterations, 0);

  const size = bodies.length;
  const [bodyBytes, contactBytes] = wasm.world3_strides().map(Number);
  const nodeBytes = Number(wasm.cell_node3_stride());
  // Two lists of contacts take turns as those of this step and of the one before.
  const jointBase = base + size * bodyBytes;
  const first = jointBase + joints.length * Number(wasm.joint3_stride());
  // Two crates can touch at four points.
  const most = Math.max(1, 2 * size * (size - 1));
  let pairs = Math.min(most, 8 * size + 16);
  let cells = 16 * size + 64;
  let contacts = 0;
  let front = 0;

  const list = (i: number) => first + i * pairs * contactBytes;
  function layout() {
    const slots = 2 ** Math.ceil(Math.log2(cells + 1));
    const table = list(2);
    return { table, slots, nodes: table + slots * 4 };
  }
  function reserve() {
    const extra = layout().nodes + cells * nodeBytes - wasm.memory.buffer.byteLength;
    if (extra > 0) wasm.memory.grow(Math.ceil(extra / 65536));
  }
  // The step did not say which of the two was too small. Only the old contacts matter.
  function expand() {
    if (cells * 2 > MAX_CELLS) throw new RangeError('The bodies cover too many cells');
    const from = list(1 - front);
    pairs = Math.min(most, pairs * 2);
    cells *= 2;
    reserve();
    const to = list(1 - front);
    new Uint8Array(wasm.memory.buffer).copyWithin(to, from, from + contacts * contactBytes);
  }

  reserve();
  for (const [i, body] of bodies.entries()) {
    // The first three parameters are the slice and the body index.
    if (body?.length !== wasm.put_body3.length - 3 || !Array.from(body).every(Number.isFinite)) {
      throw new TypeError('Expected a finite body such as ball or static_block');
    }
    checked(wasm.put_body3(base, size, i, ...body));
  }

  // Like MoonBit, solve the rods before the pins.
  const links = [...joints].sort((a, b) => a[2] - b[2]);
  for (const [i, joint] of links.entries()) {
    if (joint?.length !== wasm.put_joint3.length - 3 || !Array.from(joint).every(Number.isFinite)) {
      throw new TypeError('Expected a finite distance_joint3 or ball_joint3');
    }
    const [a, b] = joint;
    if (body(a) === body(b)) throw new RangeError('A joint needs two bodies');
    if (joint.slice(9, 12).some(n => n < 0)) throw new RangeError('Invalid joint spring');
    checked(wasm.put_joint3(jointBase, links.length, i, ...joint));
  }

  function body(i: number): number {
    if (!Number.isInteger(i) || i < 0 || i >= size) throw new RangeError('Invalid body index');
    return i;
  }
  const command = (fn: Command) => (i: number, value: Point) => {
    checked(fn(base, size, body(i), ...triple(value)));
  };

  return {
    applyForce: command(wasm.apply_force3),
    applyTorque: command(wasm.apply_torque3),
    applyImpulse: command(wasm.apply_impulse3),
    setVelocity: command(wasm.set_velocity3),
    setSpin: command(wasm.set_spin3),
    setRestitution(i: number, value: number) {
      if (!(value >= 0 && value <= 1)) throw new RangeError('Invalid restitution');
      checked(wasm.set_restitution3(base, size, body(i), value));
    },
    setGravity(value: Point) {
      [gx, gy, gz] = triple(value);
    },
    /** Returns the number of contacts. */
    step(dt: number): number {
      if (!Number.isFinite(dt) || dt < 0) throw new RangeError('Invalid timestep');
      const turned = gx !== last[0] || gy !== last[1] || gz !== last[2];
      for (;;) {
        const { table, slots, nodes } = layout();
        const [n] = checked(wasm.step_3d(base, size, list(front), pairs, list(1 - front), contacts,
          table, slots, nodes, cells, jointBase, links.length, cell, gx, gy, gz, dt, hertz, damping,
          substeps, velocityIterations, relaxIterations, Number(turned)));
        if (n >>> 0 !== NOWHERE) {
          contacts = n;
          break;
        }
        expand();
      }
      if (dt > 0) last = [gx, gy, gz];
      front = 1 - front;
      return contacts;
    },
    /** Sleeping, position, velocity, rotation as x y z w and spin. */
    read: (i: number) => checked(wasm.read_body3(base, size, body(i))),
  };
}
