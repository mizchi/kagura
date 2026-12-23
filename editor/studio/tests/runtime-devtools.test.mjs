import test from "node:test";
import assert from "node:assert/strict";
import {
  createDevtoolsAPI,
  createPickCycle,
  readDevtools,
  runCameraTool,
  runControlTool,
  sceneBounds,
  sceneHierarchy,
  stepFields,
  stepSimulation,
} from "../runtime/devtools.mjs";
import { validateHierarchy } from "../runtime/hierarchy.mjs";
import { createEditorTools } from "../agent/tools.mjs";
import { createRpcHost } from "../agent/rpc-host.mjs";

/** A game loop with the engine's gate in front of the game's own pause. */
function game() {
  const engine = { paused: false, pending: 0 };
  const state = { paused: false, ticks: 0 };
  const run = {
    apiVersion: 1,
    state: () => ({
      paused: engine.paused,
      pendingSteps: engine.pending,
      updates: 0,
    }),
    pause(value) {
      engine.paused = value;
      engine.pending = 0;
    },
    step(count) {
      if (!engine.paused) throw Error("Pause before stepping");
      engine.pending += count;
    },
  };
  const loop = setInterval(() => {
    if (engine.paused) {
      if (!engine.pending) return;
      engine.pending--;
    }
    if (!state.paused) state.ticks++;
  }, 1);
  const fields = {
    inspect: () => ({ paused: state.paused }),
    pause: () => (state.paused = true),
    resume: () => (state.paused = false),
  };
  return { engine, state, run, fields, stop: () => clearInterval(loop) };
}

test("step runs exactly one update in a game without any debug code", async () => {
  const g = game();
  try {
    await assert.rejects(stepSimulation(g.run), /Pause/);
    g.run.pause(true);
    const before = g.state.ticks;
    await stepSimulation(g.run);
    await new Promise((resolve) => setTimeout(resolve, 20));
    assert.equal(g.state.ticks, before + 1);
  } finally {
    g.stop();
  }
});

test("step passes one update through a game's own pause and restores it", async () => {
  const g = game();
  try {
    await assert.rejects(stepFields(g.run, g.fields), /Pause/);
    g.fields.pause();
    const before = g.state.ticks;
    await stepFields(g.run, g.fields);
    await new Promise((resolve) => setTimeout(resolve, 20));
    assert.equal(g.state.ticks, before + 1);
    assert.equal(g.state.paused, true);
    assert.equal(g.engine.paused, false);
  } finally {
    g.stop();
  }
});

const node = (path, center, radius, extra) => ({
  path,
  position: center,
  sphere: radius ? { center, radius } : null,
  ...extra,
});

test("focus bounds hold every descendant and never match a longer name", () => {
  const nodes = [
    node("world", [0, 0, 0]),
    node("world/a", [-3, 0, 0], 1),
    node("world/b", [3, 0, 0], 1),
    node("world/ab", [90, 0, 0], 1),
    node("empty", [5, 6, 7]),
  ];
  assert.deepEqual(sceneBounds(nodes, ["world/a"]), {
    center: [-3, 0, 0],
    radius: 1,
  });
  const both = sceneBounds(nodes, ["world/a", "world/b"]);
  assert.deepEqual(both.center, [0, 0, 0]);
  assert.ok(both.radius >= 4);
  assert.deepEqual(sceneBounds(nodes, ["empty"]), {
    center: [5, 6, 7],
    radius: 1,
  });
  assert.equal(sceneBounds(nodes, ["missing"]), null);
});

function host(overrides = {}) {
  const calls = [];
  const camera = {
    state: () => ({ detached: calls.length > 0 }),
    ...Object.fromEntries(
      ["detach", "attach", "orbit", "fly", "pan", "dolly", "focus"].map(
        (name) => [name, (...args) => calls.push([name, ...args])],
      ),
    ),
  };
  return {
    calls,
    transport: () => ({ playing: true, paused: true }),
    control: async (action) => calls.push([action]),
    devtools: () => ({ run: {}, camera }),
    sceneNodes: () => [node("world/hero", [1, 2, 3], 2)],
    hierarchy: () => [
      {
        id: "world",
        children: [{ id: "world/hero", subject: "player", children: [] }],
      },
    ],
    ...overrides,
  };
}

test("camera tool focuses by node or subject and rejects bad calls", async () => {
  const h = host(),
    api = createDevtoolsAPI(h);
  runCameraTool(api, { action: "focus", target: { subject: "player" } });
  runCameraTool(api, { action: "focus", target: { node: "world/hero" } });
  assert.deepEqual(h.calls, [
    ["focus", [1, 2, 3], 2],
    ["focus", [1, 2, 3], 2],
  ]);
  assert.throws(
    () => runCameraTool(api, { action: "focus", target: { subject: "x" } }),
    /Unknown focus/,
  );
  assert.throws(
    () => runCameraTool(api, { action: "orbit", values: [1] }),
    /takes 2/,
  );
  assert.throws(() => runCameraTool(api, { action: "constructor" }), /Unknown/);
  await assert.rejects(runControlTool(api, { action: "stop" }), /Unknown/);
  assert.equal(api.node("world/hero").position[0], 1);
  const flat = createDevtoolsAPI(
    host({ devtools: () => ({ run: {}, camera: null }) }),
  );
  assert.throws(() => flat.camera.detach(), /does not expose/);
});

test("the agent reaches devtools through the RPC boundary", async () => {
  const pending = new Map(),
    sent = [];
  const tools = Object.fromEntries(
    createEditorTools(createRpcHost((m) => sent.push(m), pending)).map((t) => [
      t.name,
      t,
    ]),
  );
  const reply = tools.runtime_camera.execute({ action: "dolly", values: [2] });
  assert.deepEqual(sent[0].args, { action: "dolly", values: [2] });
  assert.equal(sent[0].name, "runtime_camera");
  pending.get(sent[0].id).resolve({ detached: true });
  assert.deepEqual((await reply).details, { detached: true });
});

test("only a matching engine contract is used", () => {
  assert.equal(readDevtools({}), null);
  assert.equal(readDevtools({ kaguraDevtools: { apiVersion: 2 } }), null);
  assert.equal(readDevtools({ kaguraDevtools: { apiVersion: 1 } }).camera, null);
});

test("pick names the subject of the mesh or of the group it belongs to", () => {
  const scene = {
    pick: (x, y) => [
      { path: "world/player/arm", distance: x },
      { path: "world/floor", distance: y },
    ],
  };
  const host = {
    devtools: () => ({ scene }),
    hierarchy: () => [
      {
        id: "world",
        children: [
          {
            id: "world/player",
            subject: "player",
            children: [{ id: "world/player/arm", children: [] }],
          },
          { id: "world/floor", children: [] },
        ],
      },
    ],
  };
  assert.deepEqual(createDevtoolsAPI(host).pick(0.25, 0.5), [
    { node: "world/player/arm", subject: "player", distance: 0.25 },
    { node: "world/floor", subject: null, distance: 0.5 },
  ]);
  assert.throws(
    () => createDevtoolsAPI({ devtools: () => ({ scene: null }) }).pick(0, 0),
    /does not publish/,
  );
});

test("clicking the same spot walks through what is behind it", () => {
  const cycle = createPickCycle();
  const hits = [{ node: "a" }, { node: "b" }];
  const nodes = (...clicks) => clicks.map(([x, h]) => cycle(x, 0.5, h)?.node);
  assert.deepEqual(
    nodes([0.5, hits], [0.505, hits], [0.5, hits]),
    ["a", "b", "a"],
  );
  // Somewhere else, or once the scene has moved, start from the front again.
  assert.deepEqual(nodes([0.7, hits], [0.7, [hits[1]]]), ["a", "b"]);
  assert.equal(cycle(0.7, 0.5, []), null);
});

test("a game without a hierarchy gets one from the nodes it draws", () => {
  const node = (path, kind = "mesh", subject) => ({
    path,
    name: path.split("/").at(-1),
    kind,
    ...(subject ? { subject } : {}),
  });
  const tree = sceneHierarchy([
    node("ground"),
    node("player", "group", "player"),
    node("player/body"),
    node("enemies", "group"),
    node("enemies/7", "group"),
    node("enemies/7/wing"),
  ]);
  assert.deepEqual(
    tree.map((n) => n.id),
    ["ground", "player", "enemies"],
  );
  assert.equal(tree[1].subject, "player");
  assert.equal(tree[2].children[0].children[0].id, "enemies/7/wing");
  assert.ok(validateHierarchy(tree));
  assert.equal(sceneHierarchy(null), undefined);
  assert.equal(sceneHierarchy([]), undefined);
});
