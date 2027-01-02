import { createWorld3d } from './world3d.ts';

// No Node dependencies. A slice is (byte offset, element count), a record is
// flattened in field order. Fallible calls return a status before their value.
function checked(result) {
  const [status, ...values] = Array.isArray(result) ? result : [result];
  if (status !== 0) throw new RangeError('Lyren slice or arithmetic error ' + status);
  return values.length === 1 ? values[0] : values;
}

function dimension(n) {
  if (!Number.isInteger(n) || n <= 0 || n > 0x7fffffff) throw new RangeError('Invalid size');
  return n;
}

function index(i, size) {
  return Number.isInteger(i) && i >= 0 && i < size;
}

function point(p) {
  if (p.length !== 2 || !Number.isFinite(p[0]) || !Number.isFinite(p[1])) {
    throw new TypeError('Expected a pair of coordinates');
  }
  return p;
}

// One node per body/cell overlap, plus an open-addressed hash table. Budget
// extra cells for walls. The solver falls back to all pairs on larger shapes.
export function contactGrid(offset, count, nodeBytes) {
  const visits = 8 * count + 64;
  const slots = 2 ** Math.ceil(Math.log2(visits + 1));
  const nodes = offset + slots * 4;
  return { table: offset, slots, nodes, visits, end: nodes + visits * nodeBytes };
}

/**
 * @param {BufferSource | WebAssembly.Module} bytes
 * @param {{ memory?: WebAssembly.Memory }} [options] Exclusive memory for synchronous scratch calls.
 */
export function createKagura(bytes, { memory } = {}) {
  const module = bytes instanceof WebAssembly.Module ? bytes : new WebAssembly.Module(bytes);
  const [layout] = WebAssembly.Module.customSections(module, 'lyren.memory');
  if (layout?.byteLength !== 4) throw new TypeError('Rebuild kagura.wasm with --import-memory');
  const initial = new DataView(layout).getUint32(0, true);

  // Each persistent world owns its guest state and its host buffer.
  function instantiate(memory = new WebAssembly.Memory({ initial })) {
    const instance = new WebAssembly.Instance(module, { env: { memory } });
    const wasm = /** @type {import('../../output/lyren/kagura.js').CoreExports} */ (instance.exports);
    const [base, length] = wasm.host_buffer().map(n => n >>> 0);
    return { wasm, base, length };
  }

  const { wasm, base, length } = instantiate(memory);
  // Extra pages are contiguous with our page-aligned host buffer. Never
  // include padding if a different build requests a partial final page.
  function scratchBytes() {
    return base + length === initial * 65536 ? wasm.memory.buffer.byteLength - base : length;
  }

  function scratch() {
    // A grow between calls detaches the previous buffer and its views.
    const buffer = wasm.memory.buffer;
    const end = base + scratchBytes();
    let cursor = base;
    return (size, stride = 1, Type = Uint32Array) => {
      const bytes = size * stride * Type.BYTES_PER_ELEMENT;
      if (cursor + bytes > end) throw new RangeError('Lyren host buffer exhausted');
      const view = new Type(buffer, cursor, size * stride);
      const args = [cursor, size];
      cursor += Math.ceil(bytes / 8) * 8;
      return { view, args };
    };
  }

  function rng(seed) {
    let state = wasm.rng_seed(seed);
    function draw([next, value]) {
      state = next;
      return value;
    }
    return {
      below: n => draw(wasm.rng_below(state, n)),
      range: (a, b) => draw(wasm.rng_range(state, a, b)),
      unit: () => draw(wasm.rng_unit(state)),
      between: (a, b) => draw(wasm.rng_between(state, a, b)),
      chance: p => Boolean(draw(wasm.rng_chance(state, p))),
      percent: p => Boolean(draw(wasm.rng_percent(state, p))),
      weighted(weights) {
        const data = scratch()(weights.length);
        data.view.set(weights);
        return draw(wasm.rng_weighted(state, ...data.args));
      },
      shuffle(items) {
        // Shuffle indices so items never have to be converted to Wasm integers.
        const data = scratch()(items.length);
        for (let i = 0; i < items.length; i++) data.view[i] = i;
        state = checked(wasm.rng_shuffle(state, ...data.args));
        return Array.from(data.view, i => items[i]);
      },
    };
  }

  function buttons() {
    const saved = new Uint32Array(512 * 3);
    return {
      update(down, pressed = []) {
        const alloc = scratch();
        const keys = alloc(512, 3);
        const held = alloc(down.length);
        const fresh = alloc(pressed.length);
        keys.view.set(saved);
        held.view.set(down);
        fresh.view.set(pressed);
        checked(wasm.update_buttons(...keys.args, ...held.args, ...fresh.args));
        saved.set(keys.view);
      },
      duration: key => saved[key * 3] ?? 0,
      isPressed: key => saved[key * 3] > 0,
      justPressed: key => saved[key * 3] === 1,
      justReleased: key => saved[key * 3 + 1] === 1,
    };
  }

  function ecs(capacity = 256) {
    if (dimension(capacity) > 4096) throw new RangeError('Too many entity slots');
    const { wasm: w, base, length } = instantiate();
    const slots = [base, capacity];
    const offset = base + capacity * Number(w.entity_stride());
    if (offset + capacity * 4 > base + length) throw new RangeError('Too many entity slots');
    const ids = new Uint32Array(w.memory.buffer, offset, capacity);
    const bits = { position: 1, velocity: 2, health: 4, sprite: 8, body: 16 };
    function checkId(id) {
      if (!index(id, 0x100000000)) throw new RangeError('Invalid entity');
      return id;
    }
    function query(components = [], tag = 0) {
      let mask = 1;
      for (const key of components) {
        if (!Object.hasOwn(bits, key)) throw new RangeError('Unknown component');
        mask |= bits[key];
      }
      const count = checked(w.ecs_query(...slots, mask, checkId(tag), offset, capacity, 0, 0));
      return Array.from(ids.subarray(0, count));
    }
    function read(id) {
      const [hp, sprite, body, tag, mask, x, y, vx, vy] = checked(w.ecs_read(...slots, checkId(id)));
      return {
        position: [x, y], velocity: mask & bits.velocity ? [vx, vy] : undefined,
        health: mask & bits.health ? hp : undefined, sprite: mask & bits.sprite ? sprite >>> 0 : undefined,
        body: mask & bits.body ? body >>> 0 : undefined, tag: tag >>> 0,
      };
    }
    return {
      query, read,
      /** @param {{position?: [number, number], velocity?: [number, number], health?: number,
       *           sprite?: number, body?: number, tag?: number}} components */
      spawn({ position = [0, 0], velocity, health, sprite, body, tag = 0 }) {
        const mask = 1 | (velocity ? bits.velocity : 0) | (health == null ? 0 : bits.health) |
          (sprite == null ? 0 : bits.sprite) | (body == null ? 0 : bits.body);
        if (health != null && !index(health, 0x80000000)) throw new RangeError('Invalid health');
        return checked(w.ecs_spawn(...slots, mask, checkId(tag), ...point(position), ...point(velocity ?? [0, 0]),
          health ?? 0, checkId(sprite ?? 0), checkId(body ?? 0))) >>> 0;
      },
      destroy(id) { checked(w.ecs_destroy(...slots, checkId(id))); },
      damage(id, amount) { checked(w.ecs_damage(...slots, checkId(id), dimension(amount))); },
      step(dt) {
        if (!Number.isFinite(dt) || dt < 0) throw new RangeError('Invalid timestep');
        checked(w.ecs_step(...slots, dt, 0));
      },
      syncTo(world) {
        for (const id of query(['body', 'velocity'])) {
          const { body, velocity } = read(id);
          world.setVelocity(body, ...velocity);
        }
      },
      syncFrom(world) {
        for (const id of query(['body'])) {
          const [, x, y, vx, vy] = world.read(read(id).body);
          checked(w.ecs_sync(...slots, id, x, y, vx, vy));
        }
      },
    };
  }

  function survivor(width = 320, height = 240) {
    if (dimension(width) > 960 || dimension(height) > 720) throw new RangeError('Viewport exceeds the arena');
    const { wasm: w, base, length } = instantiate();
    const rows = base + Number(w.survival_stride());
    // One player, up to 100 enemies, 128 gems, 16 orbiters and 6 projectiles.
    const capacity = 256;
    const cards = rows + capacity * Number(w.entity_stride());
    const frame = cards + 8 * 4;
    const stride = Number(w.sprite_stride());
    const max = Math.floor((base + length - frame) / stride);
    if (max < 1) throw new RangeError('Not enough sprite storage');
    const sprites = new Float64Array(w.memory.buffer, frame, max * stride / 8);
    const state = [base, 1, rows, capacity];
    const args = [...state, cards, 8];
    const phases = ['title', 'playing', 'upgrade', 'over'];
    let dx = 0, dy = 0, pressed = 0;
    function reset() {
      dx = dy = pressed = 0;
      checked(w.survivor_init(...state, width, height));
    }
    reset();
    return {
      reset,
      move(x, y) { [dx, dy] = point([x, y]); },
      press(action = 1) {
        if (!index(action - 1, 3)) throw new RangeError('Expected a choice from 1 to 3');
        pressed = action;
      },
      step() {
        checked(w.survivor_tick(...args, dx, dy, pressed));
        pressed = 0;
      },
      read() {
        const [phase, tick, score, hp, level, xp, next, enemies, a, b, c, x, y] =
          checked(w.survivor_status(...args));
        return { phase: phases[phase], tick, score, hp, level, xp, next, enemies, x, y,
          choices: phase === 2 ? [a, b, c] : [] };
      },
      drawList(alpha = 1) {
        if (!Number.isFinite(alpha) || alpha < 0 || alpha > 1) throw new RangeError('Invalid alpha');
        const n = checked(w.survivor_draw(...state, frame, max, alpha));
        return sprites.subarray(0, n * stride / 8);
      },
    };
  }

  function fillGrid(alloc, width, prices) {
    const size = prices.length;
    if (!size || size % dimension(width)) throw new RangeError('Incomplete grid');
    const map = alloc(size);
    for (let i = 0; i < size; i++) {
      const price = prices[i];
      if (!index(price, 0x80000000)) throw new RangeError('Invalid cell price');
      map.view[i] = price;
    }
    return map;
  }

  function grid(width, prices) {
    const alloc = scratch();
    return { size: prices.length, alloc, map: fillGrid(alloc, width, prices) };
  }

  // The board stays in its own memory, so a query does not copy it.
  function walls(width, prices, tile = 1) {
    if (!Number.isFinite(tile) || tile <= 0) throw new RangeError('Invalid tile size');
    const { wasm: w, base, length } = instantiate();
    const map = fillGrid(size => {
      if (size * 4 > length) throw new RangeError('Too many cells');
      return { view: new Uint32Array(w.memory.buffer, base, size), args: [base, size] };
    }, width, prices);
    const size = prices.length;
    const offset = base + Math.ceil(size / 2) * 8;
    const points = new Float64Array(w.memory.buffer, offset, Math.floor((base + length - offset) / 8));
    const board = [width, size / width, tile, ...map.args];
    function extent(n) {
      if (!Number.isFinite(n) || n < 0) throw new RangeError('Invalid size');
      return n;
    }
    return {
      at: (x, y) => Boolean(checked(w.wall_at(...board, ...point([x, y])))),
      touches: (x, y, size) => Boolean(checked(w.touches_wall(...board, ...point([x, y]), extent(size)))),
      sees: (a, b, size = 0) => !checked(w.segment_hits_wall(...board, ...point(a), ...point(b), extent(size))),
      slide: (x, y, dx, dy, size) =>
        checked(w.slide_move(...board, ...point([x, y]), ...point([dx, dy]), extent(size))),
      /** @param {[number, number]} from @param {([number, number] | null)[]} targets null is skipped */
      nearestVisible(from, targets, range, size = 0) {
        const ids = [];
        for (const [i, target] of targets.entries()) {
          if (!target) continue;
          if (ids.length * 2 + 2 > points.length) throw new RangeError('Too many targets');
          points.set(point(target), ids.length * 2);
          ids.push(i);
        }
        const found = checked(w.nearest_visible(...board, ...point(from), extent(size), extent(range),
          offset, ids.length));
        return ids[found >>> 0] ?? null;
      },
      block(x, y, radius) { checked(w.block_circle(...board, ...point([x, y]), extent(radius))); },
      set(cell, price) {
        if (!index(cell, size)) throw new RangeError('Invalid cell');
        if (!index(price, 0x80000000)) throw new RangeError('Invalid cell price');
        map.view[cell] = price;
      },
      cells: () => map.view.slice(),
    };
  }

  function search(width, prices, start, goal, budget, directions) {
    const { size, alloc, map } = grid(width, prices);
    const seen = alloc(size, 2, Int32Array);
    const heap = alloc(size * 2, 3);
    const order = alloc(size);
    const count = checked(wasm.search_grid(width, goal, budget, directions,
      ...map.args, start, ...seen.args, ...heap.args, ...order.args));
    if (goal !== -1) {
      if (!count) return null;
      const n = checked(wasm.path(...seen.args, goal, true, ...order.args));
      return Array.from(order.view.subarray(0, n));
    }
    const visits = seen.view.slice();
    const orderCopy = Array.from(order.view.subarray(0, count));
    return {
      cost: Array.from({ length: size }, (_, i) => visits[i * 2]),
      order: orderCopy,
      contains: i => index(i, size) && visits[i * 2] >= 0,
      nearest: wanted => orderCopy.find(wanted) ?? null,
      path(to) {
        if (!index(to, size)) return [];
        // The caller may have grown or reused scratch memory since the search.
        const alloc = scratch();
        const saved = alloc(size, 2, Int32Array);
        const route = alloc(size);
        saved.view.set(visits);
        const n = checked(wasm.path(...saved.args, to, false, ...route.args));
        return Array.from(route.view.subarray(0, n));
      },
    };
  }

  function polygon(points) {
    const alloc = scratch();
    const data = alloc(points.length, 2, Float64Array);
    for (let i = 0; i < points.length; i++) data.view.set(point(points[i]), i * 2);
    return { alloc, data };
  }

  return {
    wasm, rng, buttons, ecs, survivor, walls,
    world3d: (bodies, options) => createWorld3d(instantiate(), bodies, options),
    world2d(bodies, {
      gravity = [0, -9.8], hertz = 30, damping = 1,
      substeps = 4, velocityIterations = 1, relaxIterations = 0, joints = [],
    } = {}) {
      // A world owns its memory across ticks. The two constraint arrays
      // alternate as the solver's current contacts and warm-start cache.
      const { wasm: w, base, length } = instantiate();
      let [gx, gy] = point(gravity);
      let lastX = gx, lastY = gy;
      if (![hertz, damping].every(n => Number.isFinite(n) && n >= 0)) throw new RangeError('Invalid spring');
      dimension(substeps);
      if (![velocityIterations, relaxIterations].every(n => index(n, 0x80000000))) {
        throw new RangeError('Invalid solver iterations');
      }
      const count = bodies.length;
      const [bodyBytes, constraintBytes] = w.world_strides().map(Number);
      const drawBase = base + count * bodyBytes;
      const drawBytes = count * Number(w.draw_stride());
      // As MoonBit does, solve all rods before the pins. The third field tells them apart.
      const links = [...joints].sort((a, b) => a[2] - b[2]);
      const jointBase = drawBase + drawBytes;
      const first = jointBase + links.length * Number(w.joint_stride());
      const available = Math.floor((base + length - first) / (2 * constraintBytes));
      if (available < 1) throw new RangeError('Too many bodies');
      // No pair can produce more than one constraint. Reuse the remaining
      // space for the grid and grow only before creating any borrowed views.
      const capacity = Math.min(available, Math.max(1, count * (count - 1) / 2));
      const grid = contactGrid(first + 2 * capacity * constraintBytes, count, Number(w.cell_node_stride()));
      const extra = grid.end - w.memory.buffer.byteLength;
      if (extra > 0) w.memory.grow(Math.ceil(extra / 65536));
      const shapes = new Float64Array(w.memory.buffer, drawBase, drawBytes / 8);
      let current = first, old = first + capacity * constraintBytes, contacts = 0;
      for (const [i, body] of bodies.entries()) {
        // The first three parameters are the slice and the body index.
        if (body?.length !== w.put_body.length - 3 || !Array.from(body).every(Number.isFinite)) {
          throw new TypeError('Expected a finite body such as circle or dynamic_box');
        }
        checked(w.put_body(base, count, i, ...body));
        checked(w.set_paint(drawBase, count, i, 0xffffff, 0));
      }
      for (const [i, joint] of links.entries()) {
        if (joint?.length !== w.put_joint.length - 3 || !Array.from(joint).every(Number.isFinite)) {
          throw new TypeError('Expected a finite distance_joint or revolute_joint');
        }
        const [a, b, , , , , , rest, frequency, ratio] = joint;
        if (!index(a, count) || !index(b, count) || a === b) throw new RangeError('Invalid joint bodies');
        if (rest < 0 || frequency < 0 || ratio < 0) throw new RangeError('Invalid joint spring');
        checked(w.put_joint(jointBase, links.length, i, ...joint));
      }
      function bodyIndex(i) {
        if (!index(i, count)) throw new RangeError('Invalid body index');
        return i;
      }
      function vectorCommand(fn) {
        return (i, x, y) => {
          checked(fn(base, count, bodyIndex(i), ...point([x, y])));
        };
      }
      return {
        applyForce: vectorCommand(w.apply_force),
        applyImpulse: vectorCommand(w.apply_impulse),
        setVelocity: vectorCommand(w.set_velocity),
        setSpin(i, spin) {
          if (!Number.isFinite(spin)) throw new RangeError('Invalid spin');
          checked(w.set_spin(base, count, bodyIndex(i), spin));
        },
        setPose(i, x, y, angle = 0) {
          if (!Number.isFinite(angle)) throw new RangeError('Invalid angle');
          checked(w.set_pose(base, count, bodyIndex(i), ...point([x, y]), angle));
        },
        setRestitution(i, value) {
          if (!Number.isFinite(value) || value < 0 || value > 1) throw new RangeError('Invalid restitution');
          checked(w.set_restitution(base, count, bodyIndex(i), value));
        },
        burst(x, y, radius, strength) {
          if (!Number.isFinite(radius) || radius <= 0 || !Number.isFinite(strength)) {
            throw new RangeError('Invalid radial impulse');
          }
          checked(w.radial_impulse(base, count, ...point([x, y]), radius, strength, 0));
        },
        setPaint(i, rgb, style = 0) {
          if (!index(rgb, 0x1000000) || !index(style, 256)) throw new RangeError('Invalid paint');
          checked(w.set_paint(drawBase, count, bodyIndex(i), rgb, style));
        },
        // Borrowed until the next drawList or setPaint call.
        drawList(alpha = 1) {
          if (!Number.isFinite(alpha) || alpha < 0 || alpha > 1) throw new RangeError('Invalid alpha');
          checked(w.draw_shapes(base, count, drawBase, count, alpha, 0));
          return shapes;
        },
        applyTorque(i, torque) {
          if (!Number.isFinite(torque)) throw new RangeError('Invalid torque');
          checked(w.apply_torque(base, count, bodyIndex(i), torque));
        },
        setGravity(x, y) {
          [gx, gy] = point([x, y]);
        },
        setBullet(i, enabled) {
          checked(w.set_bullet(base, count, bodyIndex(i), Boolean(enabled)));
        },
        step(dt) {
          if (!Number.isFinite(dt) || dt < 0) throw new RangeError('Invalid timestep');
          contacts = checked(w.step_2d_grid(base, count, current, capacity, old, contacts,
            grid.table, grid.slots, grid.nodes, grid.visits, jointBase, links.length,
            gx, gy, dt, hertz, damping, substeps, velocityIterations, relaxIterations,
            gx !== lastX || gy !== lastY));
          if (dt > 0) [lastX, lastY] = [gx, gy];
          [old, current] = [current, old];
          return contacts;
        },
        read: i => checked(w.read_body(base, count, bodyIndex(i))),
      };
    },
    findPath(width, prices, start, goal) {
      if (!index(start, prices.length) || !index(goal, prices.length)) return null;
      return search(width, prices, start, goal, 0x3fffffff, 4);
    },
    spread(width, prices, start, { diagonal = false, budget = 0x3fffffff } = {}) {
      if (!index(start, prices.length)) throw new RangeError('Invalid start cell');
      if (!index(budget, 0x80000000)) throw new RangeError('Invalid budget');
      return search(width, prices, start, -1, budget, diagonal ? 8 : 4);
    },
    walkLine(width, prices, a, b) {
      const { size, alloc, map } = grid(width, prices);
      if (!index(a, size) || !index(b, size)) throw new RangeError('Invalid endpoint');
      const out = alloc(size);
      const [n, ok] = checked(wasm.walk_line(width, ...map.args, a, b, ...out.args));
      return [Array.from(out.view.subarray(0, n)), Boolean(ok)];
    },
    pack(width, height, sizes) {
      const alloc = scratch();
      const capacity = Math.floor(scratchBytes() / (5 * 16));
      const free = alloc(capacity, 4);
      const fresh = alloc(capacity * 4, 4);
      free.view.set([0, 0, dimension(width), dimension(height)]);
      let n = 1;
      return sizes.map(([w, h]) => {
        const [count, x, y] = checked(wasm.insert(...free.args, ...fresh.args, n, dimension(w), dimension(h)));
        n = count;
        return x === -1 ? [] : [x, y];
      });
    },
    polygonArea(points) {
      return checked(wasm.polygon_area(...polygon(points).data.args));
    },
    polygonContains(points, p) {
      return Boolean(checked(wasm.polygon_contains(...polygon(points).data.args, ...point(p))));
    },
    triangulate(points) {
      const { alloc, data } = polygon(points);
      const ids = alloc(points.length);
      const out = alloc(points.length * 3);
      const n = checked(wasm.triangulate(...data.args, ...ids.args, ...out.args));
      return Array.from(out.view.subarray(0, n));
    },
  };
}
