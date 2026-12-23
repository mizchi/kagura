/** Observer camera input. While detached this layer covers the game, so moving
 * the view never reaches the game as player input. */
const FLY_KEYS = {
  KeyW: [0, 0, 1],
  KeyS: [0, 0, -1],
  KeyA: [-1, 0, 0],
  KeyD: [1, 0, 0],
  KeyE: [0, 1, 0],
  KeyQ: [0, -1, 0],
};
const RADIANS_PER_PIXEL = 0.005;

export function installCameraControls({ host, devtools, controls, viewport, setStatus, focusSelection, pickAt }) {
  const lifetime = new AbortController(),
    { signal } = lifetime;
  const toggle = document.createElement("button");
  toggle.type = "button";
  toggle.className = "runtime-camera-toggle";
  toggle.textContent = "Free camera";
  controls.append(toggle);
  const layer = document.createElement("div");
  layer.className = "runtime-camera-layer";
  layer.tabIndex = 0;
  layer.hidden = true;
  layer.setAttribute("role", "application");
  layer.setAttribute("aria-label", "Free camera");
  const help = document.createElement("p");
  help.textContent =
    "クリック: 選択 / ドラッグ: 回転 / 右ドラッグ: 平行移動 / ホイール: 距離 / WASD・QE: 移動 / F: 選択対象 / Esc: プレーヤー視点";
  layer.append(help);
  viewport.append(layer);

  const attempt = (action) => {
    try {
      action();
    } catch (error) {
      setStatus("Error · " + error.message);
    }
    render();
  };
  const detached = () => !!host.devtools()?.camera?.state().detached;
  toggle.addEventListener(
    "click",
    () =>
      attempt(() => {
        if (detached()) devtools.camera.attach();
        else {
          devtools.camera.detach();
          render();
          layer.focus();
        }
      }),
    { signal },
  );

  // A press that barely moves is a click on the scene, not a camera drag.
  const CLICK_PIXELS = 4;
  let press;
  layer.addEventListener("contextmenu", (e) => e.preventDefault(), { signal });
  layer.addEventListener(
    "pointerdown",
    (e) => {
      layer.focus();
      layer.setPointerCapture(e.pointerId);
      press = e.button === 0 && !e.shiftKey ? { x: e.clientX, y: e.clientY } : null;
      e.preventDefault();
    },
    { signal },
  );
  layer.addEventListener(
    "pointermove",
    (e) => {
      if (!layer.hasPointerCapture(e.pointerId)) return;
      if (press) {
        if (Math.hypot(e.clientX - press.x, e.clientY - press.y) <= CLICK_PIXELS)
          return;
        press = null;
      }
      attempt(() => {
        if (e.buttons & 2 || e.shiftKey) {
          const height = viewport.clientHeight || 1;
          devtools.camera.pan(-e.movementX / height, e.movementY / height);
        } else
          devtools.camera.orbit(
            -e.movementX * RADIANS_PER_PIXEL,
            e.movementY * RADIANS_PER_PIXEL,
          );
      });
    },
    { signal },
  );
  layer.addEventListener(
    "pointerup",
    (e) => {
      if (press) attempt(() => pickAt(e.clientX, e.clientY));
      press = null;
    },
    { signal },
  );
  layer.addEventListener("pointercancel", () => (press = null), { signal });
  layer.addEventListener(
    "wheel",
    (e) => {
      e.preventDefault();
      attempt(() => devtools.camera.dolly(Math.exp(e.deltaY * 0.001)));
    },
    { signal, passive: false },
  );

  const held = new Set();
  let frame, last;
  function fly(now) {
    frame = undefined;
    if (!held.size || layer.hidden) return;
    // A stalled tab must not turn into one long jump.
    const seconds = Math.min((now - last) / 1000, 0.1);
    last = now;
    attempt(() => {
      const { view } = devtools.camera.state();
      const distance = Math.hypot(
        ...view.position.map((v, i) => v - view.target[i]),
      );
      const step = Math.max(distance, 2) * seconds;
      const sum = [0, 0, 0];
      for (const code of held)
        FLY_KEYS[code].forEach((v, i) => (sum[i] += v * step));
      devtools.camera.fly(...sum);
    });
    frame = requestAnimationFrame(fly);
  }
  layer.addEventListener(
    "keydown",
    (e) => {
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      if (FLY_KEYS[e.code]) {
        held.add(e.code);
        if (!frame) {
          last = performance.now();
          frame = requestAnimationFrame(fly);
        }
      } else if (e.code === "KeyF") attempt(focusSelection);
      else if (e.code === "Escape") attempt(() => devtools.camera.attach());
      else return;
      e.preventDefault();
      e.stopPropagation();
    },
    { signal },
  );
  layer.addEventListener("keyup", (e) => held.delete(e.code), { signal });
  layer.addEventListener("blur", () => held.clear(), { signal });

  function render() {
    const camera = host.transport().playing ? host.devtools()?.camera : null;
    const active = !!camera?.state().detached;
    toggle.disabled = !camera?.state().player;
    toggle.title = toggle.disabled
      ? "This game does not draw through devtools3d.view_camera"
      : "Move the view without moving the player's camera";
    toggle.setAttribute("aria-pressed", String(active));
    layer.hidden = !active;
    if (!active) held.clear();
  }
  return {
    render,
    dispose() {
      lifetime.abort();
      if (frame) cancelAnimationFrame(frame);
      toggle.remove();
      layer.remove();
    },
  };
}
