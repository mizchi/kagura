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

export function createKagura(bytes) {
  const module = new WebAssembly.Module(bytes);
  /** @type {WebAssembly.Exports & {
   *   circle(x: number, y: number, vx: number, vy: number, radius: number, mass: number, friction: number, spin: number): number[],
   *   dynamic_box(x: number, y: number, vx: number, vy: number, hx: number, hy: number, mass: number, friction: number, spin: number): number[],
   *   static_box(x: number, y: number, hx: number, hy: number): number[],
   *   static_circle(x: number, y: number, radius: number): number[]
   * }} */
  const wasm = new WebAssembly.Instance(module).exports;
  const { buffer } = wasm.memory;

  // No Lyren heap allocations. Leave page zero for the compiler and reuse
  // the rest for one synchronous call. Returned arrays own their contents.
  function scratch() {
    let cursor = 65536;
    return (size, stride = 1, Type = Uint32Array) => {
      const view = new Type(buffer, cursor, size * stride);
      const args = [cursor, size];
      cursor += Math.ceil(view.byteLength / 8) * 8;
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

  function grid(width, prices) {
    const size = prices.length;
    if (!size || size % dimension(width)) throw new RangeError('Incomplete grid');
    const alloc = scratch();
    const map = alloc(size);
    for (let i = 0; i < size; i++) {
      const price = prices[i];
      if (!index(price, 0x80000000)) throw new RangeError('Invalid cell price');
      map.view[i] = price;
    }
    return { size, alloc, map };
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
        seen.view.set(visits);
        const n = checked(wasm.path(...seen.args, to, false, ...order.args));
        return Array.from(order.view.subarray(0, n));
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
    wasm, rng, buttons,
    world2d(bodies, {
      gravity = [0, -9.8], hertz = 30, damping = 1,
      substeps = 4, velocityIterations = 1, relaxIterations = 0,
    } = {}) {
      // A world owns its memory across ticks. The two constraint arrays
      // alternate as the solver's current contacts and warm-start cache.
      const w = new WebAssembly.Instance(module).exports;
      let [gx, gy] = point(gravity);
      let lastX = gx, lastY = gy;
      if (![hertz, damping].every(n => Number.isFinite(n) && n >= 0)) throw new RangeError('Invalid spring');
      dimension(substeps);
      if (![velocityIterations, relaxIterations].every(n => index(n, 0x80000000))) {
        throw new RangeError('Invalid solver iterations');
      }
      const base = 65536;
      const count = bodies.length;
      const [bodyBytes, constraintBytes] = w.world_strides().map(Number);
      const drawBase = base + count * bodyBytes;
      const drawBytes = count * Number(w.draw_stride());
      const first = drawBase + drawBytes;
      const capacity = Math.floor((w.memory.buffer.byteLength - first) / (2 * constraintBytes));
      if (capacity < 1) throw new RangeError('Too many bodies');
      const shapes = new Float64Array(w.memory.buffer, drawBase, drawBytes / 8);
      let current = first, old = first + capacity * constraintBytes, contacts = 0;
      for (const [i, body] of bodies.entries()) {
        // The first three parameters are the slice and the body index.
        if (body?.length !== w.put_body.length - 3 || !Array.from(body).every(Number.isFinite)) {
          throw new TypeError('Expected a finite circle, dynamic_box or static_box');
        }
        checked(w.put_body(base, count, i, ...body));
        checked(w.set_paint(drawBase, count, i, 0xffffff, 0));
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
          contacts = checked(w.step_2d(base, count, current, capacity, old, contacts,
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
      const capacity = Math.floor((buffer.byteLength - 65536) / (5 * 16));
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
