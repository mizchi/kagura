/** Engine-owned controls. Every game started through `engine.run` publishes the
 * simulation gate; games that draw with `devtools3d.view_camera` add a camera. */
export function readDevtools(realm) {
  const run = realm?.kaguraDevtools;
  if (run?.apiVersion !== 1) return null;
  const camera = realm.kaguraDevtoolsCamera;
  return { run, camera: camera?.apiVersion === 1 ? camera : null };
}

/** World transforms published by the running game, or null when it has none. */
export function readSceneNodes(realm) {
  return realm?.__kaguraScene3DSnapshot?.parsed?.nodes ?? null;
}

const STEP_TIMEOUT_MS = 2000;

/** Queue one update and wait until the game's own frame loop has run it. */
export async function stepSimulation(run) {
  run.step(1);
  const deadline = Date.now() + STEP_TIMEOUT_MS;
  while (run.state().pendingSteps > 0) {
    if (Date.now() > deadline) throw Error("The game did not draw a frame");
    await new Promise((resolve) => setTimeout(resolve, 4));
  }
}

/** One step for a game that pauses itself: hold the engine first, so releasing
 * the game's own pause lets exactly one update through. */
export async function stepFields(run, fields) {
  const token = fields.inspect();
  if (!token.paused) throw Error("Pause before stepping");
  run.pause(true);
  try {
    fields.resume(token);
    await stepSimulation(run);
  } finally {
    try {
      fields.pause();
    } finally {
      run.pause(false);
    }
  }
}

/** A ball holding the given render nodes. Groups count through their descendants. */
export function sceneBounds(nodes, ids) {
  const wanted = nodes.filter((node) =>
    ids.some((id) => node.path === id || node.path.startsWith(id + "/")),
  );
  const balls = wanted.filter((node) => node.sphere).map((node) => node.sphere);
  if (!balls.length)
    return wanted.length ? { center: wanted[0].position, radius: 1 } : null;
  const axis = (pick) => {
    const low = Math.min(...balls.map((b) => b.center[pick] - b.radius));
    const high = Math.max(...balls.map((b) => b.center[pick] + b.radius));
    return [(low + high) / 2, (high - low) / 2];
  };
  const [x, y, z] = [0, 1, 2].map(axis);
  if (balls.length === 1) return balls[0];
  return {
    center: [x[0], y[0], z[0]],
    radius: Math.hypot(x[1], y[1], z[1]),
  };
}

/** Render nodes standing for a selection: the node itself, or a subject's visuals. */
export function selectionNodes(selection, hierarchy) {
  if (!selection) return [];
  if (selection.node) return [selection.node];
  const ids = [];
  const visit = (nodes) => {
    for (const node of nodes ?? []) {
      if (node.subject === selection.subject) ids.push(node.id);
      visit(node.children);
    }
  };
  visit(hierarchy);
  return ids;
}

const cameraActions = {
  detach: 0,
  attach: 0,
  orbit: 2,
  fly: 3,
  pan: 2,
  dolly: 1,
};

/** The same operations for window.kagura, WebMCP and the agent. */
export function createDevtoolsAPI(host) {
  const camera = () => {
    const value = host.devtools()?.camera;
    if (!value) throw Error("The running game does not expose a view camera");
    return value;
  };
  return Object.freeze({
    control: Object.freeze({
      state: () => host.transport(),
      pause: () => host.control("pause"),
      resume: () => host.control("resume"),
      step: () => host.control("step"),
    }),
    camera: Object.freeze({
      state: () => camera().state(),
      ...Object.fromEntries(
        Object.entries(cameraActions).map(([name, count]) => [
          name,
          (...values) => {
            if (values.length !== count)
              throw Error(`${name} takes ${count} number(s)`);
            camera()[name](...values);
            return camera().state();
          },
        ]),
      ),
      /** `{node}`, `{subject}` or `{center, radius}`. Detaches the view. */
      focus(target) {
        let ball = target?.center ? target : null;
        if (!ball) {
          const nodes = host.sceneNodes();
          if (!nodes)
            throw Error("The running game does not publish scene transforms");
          ball = sceneBounds(nodes, selectionNodes(target, host.hierarchy()));
        }
        if (!ball) throw Error("Unknown focus target");
        camera().focus(ball.center, ball.radius ?? 1);
        return camera().state();
      },
    }),
    /** World transform and bounds of one render node. */
    node(id) {
      return host.sceneNodes()?.find((node) => node.path === id) ?? null;
    },
  });
}

/** One entry point per tool: `action` names the operation. */
export async function runControlTool(devtools, { action }) {
  if (!["state", "pause", "resume", "step"].includes(action))
    throw Error("Unknown control action");
  await devtools.control[action]();
  return devtools.control.state();
}

export function runCameraTool(devtools, { action, values = [], target }) {
  if (action === "focus") return devtools.camera.focus(target);
  if (action === "state") return devtools.camera.state();
  if (!Object.hasOwn(cameraActions, action))
    throw Error("Unknown camera action");
  return devtools.camera[action](...values);
}
