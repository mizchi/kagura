import { selectionNodes } from "../runtime/devtools.mjs";

const number = (value) =>
  value == null ? "—" : String(Math.round(value * 1000) / 1000);
const vector = (values) => values.map(number).join(", ");

/** What the engine computed for the selected render node. Always read only:
 * these are results of the game's code, so changes belong in that code. */
export function installSceneNodeInspector({ host, devtools, selection, container, setStatus }) {
  const panel = document.createElement("section");
  panel.className = "runtime-scene-node";
  panel.setAttribute("aria-label", "Selected scene node");
  panel.hidden = true;
  container.append(panel);
  let signature;
  function focus() {
    const current = selection();
    if (!current) throw Error("Select an object first");
    devtools.camera.focus(current);
  }
  function render() {
    const nodes = host.transport().playing ? host.sceneNodes() : null;
    const ids = nodes ? selectionNodes(selection(), host.hierarchy()) : [];
    const node = nodes?.find((value) => value.path === ids[0]);
    const canFocus = !!host.devtools()?.camera;
    const next = JSON.stringify([node, ids, canFocus]);
    if (next === signature) return;
    signature = next;
    panel.hidden = !node;
    panel.replaceChildren();
    if (!node) return;
    const heading = document.createElement("h3");
    heading.textContent = "Scene node · " + node.name;
    const list = document.createElement("dl");
    for (const [label, value] of [
      ["Path", node.path],
      ["Kind", node.kind],
      ["World position", vector(node.position)],
      ["World rotation (xyzw)", vector(node.rotation)],
      ["World scale", vector(node.scale)],
      ...(node.box
        ? [["Size", vector(node.box.half_extents.map((v) => v * 2))]]
        : []),
      ...(ids.length > 1 ? [["Other nodes", ids.slice(1).join("\n")]] : []),
    ]) {
      const term = document.createElement("dt"),
        detail = document.createElement("dd");
      term.textContent = label;
      detail.textContent = value;
      list.append(term, detail);
    }
    panel.append(heading, list);
    if (canFocus) {
      const button = document.createElement("button");
      button.type = "button";
      button.textContent = "Focus camera";
      button.addEventListener("click", () => {
        try {
          focus();
        } catch (error) {
          setStatus("Error · " + error.message);
        }
      });
      panel.append(button);
    }
  }
  const unsubscribe = host.subscribe(render),
    timer = setInterval(render, 250);
  render();
  return {
    focus,
    dispose() {
      unsubscribe();
      clearInterval(timer);
      panel.remove();
    },
  };
}
