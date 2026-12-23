import { createPickCycle, selectionNodes } from "../runtime/devtools.mjs";

/** Selecting 3D objects in the game image, and outlining the selected one. The
 * engine answers both questions, so Studio repeats no camera math. */
export function installScenePicking({ host, devtools, selection, viewport, setStatus }) {
  const lifetime = new AbortController(),
    { signal } = lifetime;
  const layer = document.createElement("div");
  layer.className = "runtime-scene-pick";
  layer.setAttribute("aria-label", "Scene object picking");
  layer.hidden = true;
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", "runtime-scene-outline");
  svg.setAttribute("viewBox", "0 0 1 1");
  svg.setAttribute("preserveAspectRatio", "none");
  svg.setAttribute("aria-hidden", "true");
  const path = document.createElementNS(svg.namespaceURI, "path");
  svg.append(path);
  svg.toggleAttribute("hidden", true);
  viewport.append(layer, svg);
  const cycle = createPickCycle();

  /** The game image inside the viewport, after the view scale is applied. */
  function imageRect() {
    const frame = viewport.querySelector(".game-frame"),
      canvas = frame?.contentDocument?.querySelector("canvas");
    if (!canvas) return null;
    const outer = frame.getBoundingClientRect(),
      local = canvas.getBoundingClientRect(),
      scale = outer.width / frame.clientWidth;
    const rect = {
      left: outer.left + local.left * scale,
      top: outer.top + local.top * scale,
      width: local.width * scale,
      height: local.height * scale,
    };
    return rect.width > 0 && rect.height > 0 ? rect : null;
  }
  function place(node, rect) {
    const surface = viewport.getBoundingClientRect();
    Object.assign(node.style, {
      left: `${rect.left - surface.left}px`,
      top: `${rect.top - surface.top}px`,
      width: `${rect.width}px`,
      height: `${rect.height}px`,
    });
  }
  function pickAt(clientX, clientY) {
    if (!host.devtools()?.scene)
      throw Error("This game does not publish its scene for picking");
    const rect = imageRect();
    if (!rect) return;
    const x = (clientX - rect.left) / rect.width,
      y = (clientY - rect.top) / rect.height;
    if (x < 0 || x > 1 || y < 0 || y > 1) return;
    const hit = cycle(x, y, devtools.pick(x, y));
    if (!hit) {
      setStatus("No object here");
      return;
    }
    selection.selectNode(hit.node, hit.subject);
    setStatus(
      `Selected ${hit.node}` +
        (hit.count > 1
          ? ` · ${hit.index + 1} / ${hit.count}, click again for the next one behind`
          : ""),
    );
  }
  layer.addEventListener(
    "click",
    (event) => {
      try {
        pickAt(event.clientX, event.clientY);
      } catch (error) {
        setStatus("Error · " + error.message);
      }
    },
    { signal },
  );

  // The outline follows the game and the observer camera, so it is redrawn with
  // the display while something is selected.
  let frame;
  // Finding the nodes of a subject reads the whole tree. Which nodes they are
  // rarely changes, unlike where they are, so that is not done every frame.
  let resolved;
  function nodesOf(target) {
    if (target.node) return [target.node];
    const now = performance.now();
    if (resolved?.subject !== target.subject || now - resolved.at > 250)
      resolved = {
        subject: target.subject,
        at: now,
        ids: selectionNodes(target, host.hierarchy()),
      };
    return resolved.ids;
  }
  function draw() {
    frame = requestAnimationFrame(draw);
    const scene = host.transport().playing ? host.devtools()?.scene : null;
    const target = scene ? selection.target() : undefined;
    const rect = target ? imageRect() : null;
    svg.toggleAttribute("hidden", !rect);
    if (!rect) return;
    place(svg, rect);
    let edges = [];
    try {
      edges = nodesOf(target).flatMap((id) => scene.outline(id));
    } catch {
      // The game may be replaced between two frames.
    }
    const data = edges.map(([a, b, c, d]) => `M${a} ${b}L${c} ${d}`).join("");
    if (path.getAttribute("d") !== data) path.setAttribute("d", data);
  }
  draw();
  return {
    pickAt,
    enable(value) {
      const rect = value ? imageRect() : null;
      layer.hidden = !rect;
      if (rect) place(layer, rect);
    },
    dispose() {
      lifetime.abort();
      cancelAnimationFrame(frame);
      layer.remove();
      svg.remove();
    },
  };
}
