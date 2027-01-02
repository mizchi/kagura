import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createKagura } from './wasm.mjs';

const root = new URL('../../', import.meta.url);
const core = createKagura(readFileSync(new URL('output/lyren/kagura.wasm', root)));
const { wasm } = core;
const xy = v => v.slice(0, 2);
const optional = ([found, ...values]) => found ? values : [];
const time = ([found, t]) => found ? [t] : null;

function run(name, args) {
  switch (name) {
    case 'rng': {
      const r = core.rng(args);
      return [
        Array.from({ length: 64 }, () => r.below(1000)),
        [r.below(0), r.range(4, 3), r.below(-3)],
        r.shuffle([...Array(20).keys()]), r.unit(), r.between(-2, 3), r.chance(0.625),
        Array.from({ length: 10 }, () => r.weighted([0, 3, 1, 0, 4])),
        [r.percent(0), r.percent(100), r.percent(25)], r.range(-100, 99),
      ];
    }
    case 'step_fixed_timestep':
    case 'pace_updates': {
      const [tps, limit, elapsed] = args;
      let state = [0, 0];
      return elapsed.map(dt => {
        const result = wasm[name](...state, dt, tps, limit);
        state = result.slice(2);
        return result;
      });
    }
    case 'buttons': {
      const [ids, frames] = args;
      const keys = core.buttons();
      return frames.map(([down, pressed]) => {
        keys.update(down, pressed);
        return ids.map(id => [keys.isPressed(id), keys.justPressed(id), keys.justReleased(id), keys.duration(id)]);
      });
    }
    case 'board': {
      const [w, prices, start, endpoints] = args;
      const goal = prices.length - 1;
      const path = core.findPath(w, prices, 0, goal);
      const all = core.spread(w, prices, 0, { diagonal: true });
      const near = core.spread(w, prices, start, { budget: 20 });
      const nearest = near.nearest(i => i % 7 === 0);
      const lines = endpoints.map(([a, b]) => [
        ...core.walkLine(w, prices, a, b), wasm.manhattan(w, a, b)[1], wasm.chebyshev(w, a, b)[1],
      ]);
      return [path ?? [], all.cost, all.order, all.path(goal), near.cost, near.order, near.path(goal),
        near.contains(goal), nearest === null ? null : [nearest], lines];
    }
    case 'pack': return core.pack(...args);
    case 'walls': {
      const [width, tile, cells, spots, moves, lines, views, blocks] = args;
      const walls = core.walls(width, cells, tile);
      const answers = [
        spots.map(([x, y]) => walls.at(x, y)), spots.map(spot => walls.touches(...spot)),
        moves.map(move => walls.slide(...move)),
        lines.map(([ax, ay, bx, by, size]) => walls.sees([ax, ay], [bx, by], size)),
        views.map(([x, y, size, range, others]) =>
          walls.nearestVisible([x, y], others.map(([x, y, valid]) => valid ? [x, y] : null), range, size) ?? -1),
      ];
      for (const block of blocks) walls.block(...block);
      return [...answers, Array.from(walls.cells(), cell => cell === 0)];
    }
    case 'world2d': {
      const [boxes, circles, hertz, moving, bullets, controls, iterations, rods, pins, slabs, crates, movers] = args;
      const [substeps, velocityIterations, relaxIterations] = iterations;
      const bodies = [
        ...boxes.map(box => wasm.static_box(...box)),
        ...moving.map(box => wasm.dynamic_box(...box)),
        ...circles.map(circle => wasm.circle(...circle)),
        ...slabs.map(box => wasm.static_rotated_box(...box)),
        ...crates.map(box => wasm.rotated_box(...box)),
      ];
      const joints = [
        ...pins.map(pin => wasm.revolute_joint(...pin)),
        ...rods.map(rod => wasm.distance_joint(...rod)),
      ];
      const world = core.world2d(bodies, { hertz, substeps, velocityIterations, relaxIterations, joints });
      for (const i of bullets) world.setBullet(i, true);
      for (const [i, vx, vy, spin] of movers) {
        world.setVelocity(i, vx, vy);
        world.setSpin(i, spin);
      }
      const origins = bodies.map((_, i) => world.read(i));
      const last = bodies.length - 1;
      return Array.from({ length: 120 }, (_, i) => {
        const t = (i + 1) / 60;
        for (const [body, vx, vy, spin] of movers) {
          const [, x, y] = origins[body];
          world.setPose(body, x + (i + 1 < 90 ? vx * t : vx * 1.5), y + vy * t, spin * t);
        }
        if (controls) {
          switch (i + 1) {
            case 1:
              world.applyForce(last, 25, 42);
              world.applyForce(last, -5, 1);
              world.applyTorque(last, 3.5);
              break;
            case 4: world.applyImpulse(last, -0.25, 1.2); break;
            case 20: world.applyForce(last, 500, 1000); break;
            case 70: world.setGravity(2, 4); break;
            case 82: world.setVelocity(last, -3, 1.5); break;
          }
        }
        if (i === 19) world.step(0);
        world.step(1 / 60);
        return bodies.map((_, index) => world.read(index));
      });
    }
    case 'world3d': {
      const [blocks, rocks, crates, balls, slopes, turning, rods, pins, settings, controls, stores] = args;
      const [gravity, cell, hertz, substeps, velocityIterations, relaxIterations] = settings;
      const bodies = [
        ...blocks.map(b => wasm.static_block(...b)), ...rocks.map(b => wasm.static_ball(...b)),
        ...crates.map(b => wasm.block(...b)), ...balls.map(b => wasm.ball(...b)),
        ...slopes.map(b => wasm.static_crate(...b)), ...turning.map(b => wasm.crate(...b)),
      ];
      const joints = [...pins.map(pin => wasm.ball_joint3(...pin)), ...rods.map(rod => wasm.distance_joint3(...rod))];
      const world = core.world3d(bodies, { gravity, cell, hertz, substeps, velocityIterations, relaxIterations, joints });
      const last = bodies.length - 1;
      const frames = [];
      for (let frame = 1; frame <= 180; frame++) {
        if (controls) {
          switch (frame) {
            case 1:
              world.applyForce(last, [25, 42, -8]);
              world.applyForce(last, [-5, 1, 3]);
              world.applyTorque(last, [3.5, -1, 2]);
              world.setSpin(last - 1, [0.6, 0, 0.2]);
              break;
            case 4: world.applyImpulse(last, [-0.25, 1.2, 0.5]); break;
            case 20: world.applyForce(last, [500, 1000, 1]); break;
            case 130: world.setGravity([2, 4, -1]); break;
            case 142: world.setVelocity(last, [-3, 1.5, 2]); break;
          }
        }
        if (frame === 20) world.step(0);
        world.step(1 / 60);
        if (frame % stores === 0) frames.push(bodies.map((_, i) => world.read(i)));
      }
      return frames;
    }
    case 'angles': return args.map(x => wasm.sin_cos(x));
    case 'polygon': {
      const [points, probes] = args;
      const crossings = points.slice(3).map((_, i) =>
        optional(wasm.segment_intersection(...points.slice(i, i + 4).flat())));
      return [core.polygonArea(points), core.triangulate(points),
        probes.map(p => core.polygonContains(points, p)), crossings];
    }
    case 'vector': {
      const [a, b, r, t] = args;
      const p = xy(a), q = xy(b);
      return [
        wasm.add(...p, ...q), wasm.sub(...p, ...q), wasm.dot(...p, ...q), wasm.cross(...p, ...q),
        wasm.length(...p), wasm.distance(...p, ...q), wasm.normalize(...p),
        wasm.lerp(...p, ...q, 0.3), wasm.reflect(...p, ...q),
        wasm.cross3(...a, ...b), wasm.dot3(...a, ...b), wasm.normalize3(...a),
        wasm.quat_normalize(...r), wasm.quat_multiply(...r, ...t),
        wasm.rotate_vec3(...wasm.quat_normalize(...r), ...b),
      ];
    }
    case 'sweep': {
      const [a, v, r, b, u, s, lo, hi] = args;
      return [
        time(wasm.sweep_circle_circle(...xy(a), ...xy(v), r, ...xy(b), ...xy(u), s)),
        time(wasm.sweep_circle_aabb(...xy(a), ...xy(v), r, ...xy(lo), ...xy(hi))),
        time(wasm.sweep_sphere_sphere(...a, ...v, r, ...b, ...u, s)),
        time(wasm.sweep_sphere_aabb(...a, ...v, r, ...lo, ...hi)),
        optional(wasm.ray_aabb(...a, ...v, ...lo, ...hi)),
        optional(wasm.ray_sphere(...a, ...v, ...b, s)),
      ];
    }
    default: throw new Error('Unknown example ' + name);
  }
}

// Report the first differing frame, body and field without dumping the entire scene.
function compare(actual, expected, where) {
  if (actual === expected) return; // JSON serializes both signs of zero as 0.
  if (!Array.isArray(expected)) assert.equal(actual, expected, where);
  assert(Array.isArray(actual), where);
  assert.equal(actual.length, expected.length, where + '.length');
  expected.forEach((value, i) => compare(actual[i], value, where + '[' + i + ']'));
}

// MoonBit takes the sine from the host on the js target. On Wasm it has its own, as Lyren does.
const output = execFileSync('moon', ['run', 'experiments/lyren/moonbit', '--target', 'wasm-gc', '--release'], {
  cwd: root, encoding: 'utf8', maxBuffer: 32 << 20,
});
const counts = new Map();
for (const line of output.trim().split('\n')) {
  const [name, args, expected] = JSON.parse(line);
  const n = (counts.get(name) ?? 0) + 1;
  compare(run(name, args), expected, name + ' #' + n);
  counts.set(name, n);
}
for (const [name, count] of counts) console.log('ok', name, count);

// JS adapter boundaries and ownership of results across calls.
const cells = [1, 0, 1, 1, 0, 1, 1, 0, 1];
const reach = core.spread(3, cells, 0);
assert.equal(core.findPath(3, cells, 0, 8), null);
assert.equal(core.findPath(3, cells, 1, 0), null);
assert.deepEqual(core.pack(2, 2, [[3, 1], [2, 2]]), [[], [0, 0]]);
assert.deepEqual(reach.path(6), [3, 6]);
assert.deepEqual(reach.path(8), []);
assert.equal(reach.nearest(i => i === 8), null);
assert.deepEqual(core.rng(5).shuffle(['a', 'b', 'c']).sort(), ['a', 'b', 'c']);
assert.deepEqual(core.triangulate([]), []);
assert.throws(() => core.spread(3, cells, 0, { budget: -1 }), RangeError);
assert.throws(() => core.spread(257, new Uint8Array(257 * 257), 0), RangeError);
assert.equal(core.findPath(3, cells, 2 ** 32, 6), null);
assert.throws(() => core.walkLine(3, cells, 0, 1.5), RangeError);
assert.throws(() => core.polygonArea([[0, 0], [1], [0, 1]]), TypeError);

const ball = wasm.circle(0, 0, 0, 0, 0.5, 1, 0, 0);
const still = core.world2d([ball], { gravity: [0, 0] });
assert.throws(() => core.world2d([ball], { substeps: 0 }), RangeError);
assert.throws(() => core.world2d([ball], { relaxIterations: -1 }), RangeError);
assert.throws(() => core.world2d(Array(1)), TypeError);
assert.throws(() => still.applyForce(1, 1, 2), RangeError);
assert.throws(() => still.setVelocity(0, NaN, 1), TypeError);
assert.throws(() => still.step(-1), RangeError);
for (let i = 0; i < 60; i++) still.step(1 / 60);
assert.equal(still.read(0)[0], 1);
still.setGravity(0, -10);
still.step(0);
assert.equal(still.read(0)[0], 1);
still.step(1 / 60);
assert.equal(still.read(0)[0], 0);
assert(still.read(0)[2] < 0);
console.log('ok JS adapter');
