///|
let web_canvas_selector : Ref[String] = Ref("#app")

///|
let web_hooks_installed : Ref[Bool] = Ref(false)

///|
priv struct SyncedSourceGeneration {
  image_id : Int32
  generation : Int32
}

///|
priv struct SourceImageCacheEntry {
  image_id : Int32
  width : Int32
  height : Int32
  pixels_rgba8 : Array[Int32]
}

///|
let synced_source_generations : Ref[Array[SyncedSourceGeneration]] = Ref([])

///|
let source_image_cache : Ref[Array[SourceImageCacheEntry]] = Ref([])

///|
let gpu_texture_dirty : Ref[Array[Int32]] = Ref([])

///|
fn should_prevent_canvas_scroll_key(key : Int32) -> Bool {
  key == 32 ||
  key == 33 ||
  key == 34 ||
  key == 35 ||
  key == 36 ||
  key == 37 ||
  key == 38 ||
  key == 39 ||
  key == 40
}

///|
fn mark_gpu_texture_dirty(image_id : Int32) -> Unit {
  for id in gpu_texture_dirty.val {
    if id == image_id {
      return
    }
  }
  gpu_texture_dirty.val.push(image_id)
}

///|
fn clear_gpu_texture_dirty() -> Unit {
  gpu_texture_dirty.val = []
}

///|
fn normalized_size(value : Int32) -> Int32 {
  if value <= 0 {
    1
  } else {
    value
  }
}

///|
fn normalized_source_generation(generation : Int32) -> Int32 {
  if generation <= 0 {
    1
  } else {
    generation
  }
}

///|
fn synced_source_generation_at(image_id : Int32) -> Int32 {
  let mut generation = 0
  for entry in synced_source_generations.val {
    if entry.image_id == image_id {
      generation = entry.generation
    }
  }
  generation
}

///|
fn set_synced_source_generation(image_id : Int32, generation : Int32) -> Unit {
  let next : Array[SyncedSourceGeneration] = []
  let mut replaced = false
  let safe_generation = normalized_source_generation(generation)
  for entry in synced_source_generations.val {
    if entry.image_id == image_id {
      next.push({ image_id, generation: safe_generation, })
      replaced = true
    } else {
      next.push(entry)
    }
  }
  if !replaced {
    next.push({ image_id, generation: safe_generation, })
  }
  synced_source_generations.val = next
}

///|
fn clear_synced_source_generations() -> Unit {
  synced_source_generations.val = []
}

///|
fn drop_synced_source_generation(image_id : Int32) -> Unit {
  let next : Array[SyncedSourceGeneration] = []
  for entry in synced_source_generations.val {
    if entry.image_id != image_id {
      next.push(entry)
    }
  }
  synced_source_generations.val = next
}

///|
fn expected_rgba8_channel_count(width : Int32, height : Int32) -> Int32 {
  normalized_size(width) * normalized_size(height) * 4
}

///|
fn has_valid_rgba8_payload(
  rgba8_channels : Array[Int32],
  width : Int32,
  height : Int32,
) -> Bool {
  let expected = expected_rgba8_channel_count(width, height)
  expected > 0 && rgba8_channels.length() >= expected
}

///|
fn clamp_u8_channel(value : Int32) -> Int32 {
  if value < 0 {
    0
  } else if value > 255 {
    255
  } else {
    value
  }
}

///|
fn normalized_rgba8_channels(
  rgba8_channels : Array[Int32],
  width : Int32,
  height : Int32,
) -> Array[Int32] {
  let expected = expected_rgba8_channel_count(width, height)
  let out : Array[Int32] = []
  if expected <= 0 || rgba8_channels.length() < expected {
    out
  } else {
    for i in 0..<expected {
      out.push(clamp_u8_channel(rgba8_channels[i]))
    }
    out
  }
}

///|
fn source_image_cache_entry_at(image_id : Int32) -> SourceImageCacheEntry? {
  let mut out : SourceImageCacheEntry? = None
  for entry in source_image_cache.val {
    if entry.image_id == image_id {
      out = Some(entry)
    }
  }
  out
}

///|
fn set_source_image_cache_entry(next_entry : SourceImageCacheEntry) -> Unit {
  let next : Array[SourceImageCacheEntry] = []
  let mut replaced = false
  for entry in source_image_cache.val {
    if entry.image_id == next_entry.image_id {
      next.push(next_entry)
      replaced = true
    } else {
      next.push(entry)
    }
  }
  if !replaced {
    next.push(next_entry)
  }
  source_image_cache.val = next
  publish_source_image_for_headless(next_entry)
}

///|
/// Mirror a source image out to the headless frame renderer.
///
/// The CPU rasterizer that renders a frame without a GPU lives in
/// `kagura_engine`, and it cannot reach these pixels directly: `platform/` sits
/// below `engine/` in the dependency order, and `kagura_platform` has no
/// texture seam because the real upload path runs from here straight to
/// `__kaguraGfx`. So the pixels cross on a global, the same way `engine/ui`'s
/// snapshot reaches the Node tooling.
///
/// Every register and patch lands here, so this is the one place that sees the
/// final pixel state of an image whatever route produced it.
fn publish_source_image_for_headless(entry : SourceImageCacheEntry) -> Unit {
  if !js_headless_render_requested() {
    return
  }
  let pixels : Array[Byte] = []
  for channel in entry.pixels_rgba8 {
    pixels.push(
      if channel < 0 {
        b'\x00'
      } else if channel > 255 {
        b'\xFF'
      } else {
        channel.to_byte()
      },
    )
  }
  js_publish_source_image(
    entry.image_id,
    entry.width,
    entry.height,
    Bytes::from_array(pixels),
  )
}

///|
/// True only while a headless frame render is in flight. A shipping page must
/// not pay to mirror every atlas page into a JS object on every upload.
extern "js" fn js_headless_render_requested() -> Bool =
  #| () => globalThis.__kaguraHeadless != null

///|
extern "js" fn js_publish_source_image(
  image_id : Int32,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Unit =
  #| (image_id, width, height, pixels) => {
  #|   const images = (globalThis.__kaguraSourceImages ??= []);
  #|   const entry = { image_id, width, height, pixels };
  #|   const at = images.findIndex((image) => image.image_id === image_id);
  #|   if (at < 0) images.push(entry); else images[at] = entry;
  #| }

///|
fn clear_source_image_cache() -> Unit {
  source_image_cache.val = []
}

///|
extern "js" fn js_prepare_surface(
  selector : String,
  fallback_width : Int32,
  fallback_height : Int32,
) -> Bool =
  #| (selector, fallbackWidth, fallbackHeight) => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {
  #|     nextSurfaceId: 100,
  #|     selector: "#app",
  #|     canvas: null,
  #|     surfaceId: 0,
  #|     width: fallbackWidth,
  #|     height: fallbackHeight,
  #|     dpr: 1,
  #|     webgpu: {
  #|       context: null,
  #|       device: null,
  #|       format: "bgra8unorm",
  #|       pending: null,
  #|       _pipeline: null,
  #|       _pipelineFormat: "",
  #|       _uniformBGL: null,
  #|       _texBGL: null,
  #|       _defaultTexture: null,
  #|       _defaultTexView: null,
  #|       _defaultSampler: null,
  #|       _drawResourceCache: null,
  #|       _currentDraw: null,
  #|       _pendingTexture: null,
  #|       presentScheduled: false,
  #|       clear: [0, 0, 0, 1],
  #|       commands: [],
  #|       textures: null,
  #|       lastError: "",
  #|     },
  #|   });
  #|   state.selector = selector;
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   if (doc == null || typeof doc.querySelector !== "function") {
  #|     state.canvas = null;
  #|     state.width = fallbackWidth;
  #|     state.height = fallbackHeight;
  #|     state.dpr = 1;
  #|     state.surfaceId = 1;
  #|     return true;
  #|   }
  #|   const canvas = doc.querySelector(selector);
  #|   if (canvas == null || typeof canvas.getContext !== "function") {
  #|     return false;
  #|   }
  #|   const CanvasType = typeof HTMLCanvasElement === "undefined" ? null : HTMLCanvasElement;
  #|   if (CanvasType != null && !(canvas instanceof CanvasType)) {
  #|     return false;
  #|   }
  #|   const dpr = Math.min(Number(root.devicePixelRatio ?? 1) || 1, Number(state.maxDevicePixelRatio) || Infinity);
  #|   const rect = typeof canvas.getBoundingClientRect === "function"
  #|     ? canvas.getBoundingClientRect()
  #|     : { width: fallbackWidth, height: fallbackHeight };
  #|   const cssWidth = rect.width > 0 ? rect.width : fallbackWidth;
  #|   const cssHeight = rect.height > 0 ? rect.height : fallbackHeight;
  #|   const pixelWidth = Math.max(1, Math.round(cssWidth * dpr));
  #|   const pixelHeight = Math.max(1, Math.round(cssHeight * dpr));
  #|   if (canvas.width !== pixelWidth) {
  #|     canvas.width = pixelWidth;
  #|   }
  #|   if (canvas.height !== pixelHeight) {
  #|     canvas.height = pixelHeight;
  #|   }
  #|   if (canvas.__kaguraSurfaceId == null) {
  #|     canvas.__kaguraSurfaceId = state.nextSurfaceId++;
  #|   }
  #|   if ((Number(canvas.tabIndex ?? -1) | 0) < 0) {
  #|     canvas.tabIndex = 0;
  #|   }
  #|   state.canvas = canvas;
  #|   state.surfaceId = Number(canvas.__kaguraSurfaceId) | 0;
  #|   state.width = pixelWidth;
  #|   state.height = pixelHeight;
  #|   state.dpr = dpr;
  #|   return true;
  #| }

///|
extern "js" fn js_surface_id() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   return state == null ? 1 : (Number(state.surfaceId ?? 1) | 0);
  #| }

///|
extern "js" fn js_surface_width(fallback_width : Int32) -> Int32 =
  #| (fallbackWidth) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return fallbackWidth;
  #|   return Math.max(1, Number(state.width ?? fallbackWidth) | 0);
  #| }

///|
extern "js" fn js_surface_height(fallback_height : Int32) -> Int32 =
  #| (fallbackHeight) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return fallbackHeight;
  #|   return Math.max(1, Number(state.height ?? fallbackHeight) | 0);
  #| }

///|
extern "js" fn js_surface_dpr() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 1;
  #|   return Number(state.dpr ?? 1) || 1;
  #| }

///|
extern "js" fn js_ensure_window_state(selector : String) -> Unit =
  #| (selector) => {
  #|   const root = globalThis;
  #|   const ensureState = root.__kaguraEnsureWindowState ?? (root.__kaguraEnsureWindowState = (nextSelector) => {
  #|     const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {
  #|       nextSurfaceId: 100,
  #|       selector: "#app",
  #|       canvas: null,
  #|       surfaceId: 0,
  #|       width: 1,
  #|       height: 1,
  #|       dpr: 1,
  #|       shouldClose: false,
  #|       fullscreen: false,
  #|       cursorMode: 0,
  #|       deviceScaleOverride: 0,
  #|       vsyncEnabled: true,
  #|       attentionRequests: 0,
  #|       interactionHooksInstalled: false,
  #|       webgpu: { context: null, device: null, format: "bgra8unorm", pending: null, _pipeline: null, _pipelineFormat: "", _configuredFormat: "", _uniformBGL: null, _texBGL: null, _defaultTexture: null, _defaultTexView: null, _defaultSampler: null, _drawResourceCache: null, _currentDraw: null, _pendingTexture: null, presentScheduled: false, clear: [0, 0, 0, 1], commands: [], textures: null, lastError: "" },
  #|     });
  #|     if (typeof nextSelector === "string" && nextSelector.length > 0) {
  #|       state.selector = nextSelector;
  #|     }
  #|     if (state.shouldClose == null) state.shouldClose = false;
  #|     if (state.fullscreen == null) state.fullscreen = false;
  #|     if (state.cursorMode == null) state.cursorMode = 0;
  #|     if (state.deviceScaleOverride == null) state.deviceScaleOverride = 0;
  #|     if (state.vsyncEnabled == null) state.vsyncEnabled = true;
  #|     if (state.attentionRequests == null) state.attentionRequests = 0;
  #|     if (typeof state.cursorX !== "number") state.cursorX = 0;
  #|     if (typeof state.cursorY !== "number") state.cursorY = 0;
  #|     if (typeof state.wheelX !== "number") state.wheelX = 0;
  #|     if (typeof state.wheelY !== "number") state.wheelY = 0;
  #|     if (!Array.isArray(state.pressedKeys)) state.pressedKeys = [];
  #|     if (!Array.isArray(state.pressedMouseButtons)) state.pressedMouseButtons = [];
  #|     if (!Array.isArray(state.touches)) state.touches = [];
  #|     if (!Array.isArray(state.testGamepads)) state.testGamepads = [];
  #|     if (state.inputHooksInstalled == null) state.inputHooksInstalled = false;
  #|     if (state.webgpu == null) {
  #|       state.webgpu = { context: null, device: null, format: "bgra8unorm", pending: null, _pipeline: null, _pipelineFormat: "", _configuredFormat: "", _uniformBGL: null, _texBGL: null, _defaultTexture: null, _defaultTexView: null, _defaultSampler: null, _drawResourceCache: null, _currentDraw: null, _pendingTexture: null, presentScheduled: false, clear: [0, 0, 0, 1], commands: [], textures: null, lastError: "" };
  #|     } else {
  #|       if (!Array.isArray(state.webgpu.clear)) state.webgpu.clear = [0, 0, 0, 1];
  #|       if (!Array.isArray(state.webgpu.commands)) state.webgpu.commands = [];
  #|       if (state.webgpu._pipeline == null) state.webgpu._pipeline = null;
  #|       if (typeof state.webgpu._pipelineFormat !== "string") state.webgpu._pipelineFormat = "";
  #|       if (typeof state.webgpu._configuredFormat !== "string") state.webgpu._configuredFormat = "";
  #|       if (state.webgpu._uniformBGL == null) state.webgpu._uniformBGL = null;
  #|       if (state.webgpu._texBGL == null) state.webgpu._texBGL = null;
  #|       if (state.webgpu._defaultTexture == null) state.webgpu._defaultTexture = null;
  #|       if (state.webgpu._defaultTexView == null) state.webgpu._defaultTexView = null;
  #|       if (state.webgpu._defaultSampler == null) state.webgpu._defaultSampler = null;
  #|       if (state.webgpu._drawResourceCache == null) state.webgpu._drawResourceCache = null;
  #|       if (state.webgpu._currentDraw == null) state.webgpu._currentDraw = null;
  #|       if (state.webgpu._pendingTexture == null) state.webgpu._pendingTexture = null;
  #|       if (state.webgpu.presentScheduled == null) state.webgpu.presentScheduled = false;
  #|       if (state.webgpu.lastError == null) state.webgpu.lastError = "";
  #|     }
  #|     const doc = typeof document === "undefined" ? null : document;
  #|     if (doc != null && typeof doc.querySelector === "function") {
  #|       const canvas = doc.querySelector(state.selector);
  #|       if (canvas != null) {
  #|         state.canvas = canvas;
  #|         const dpr = Math.min(Number(root.devicePixelRatio ?? state.dpr ?? 1) || 1, Number(state.maxDevicePixelRatio) || Infinity);
  #|         state.dpr = dpr > 0 ? dpr : 1;
  #|         state.fullscreen = doc.fullscreenElement === canvas;
  #|         let mode = Number(state.cursorMode ?? 0) | 0;
  #|         if (doc.pointerLockElement === canvas) {
  #|           mode = 2;
  #|         } else if (mode === 2) {
  #|           mode = canvas.style != null && canvas.style.cursor === "none" ? 1 : 0;
  #|         }
  #|         if (mode !== 1 && mode !== 2) mode = 0;
  #|         state.cursorMode = mode;
  #|         if (canvas.style != null) {
  #|           canvas.style.cursor = mode === 0 ? "" : "none";
  #|         }
  #|       }
  #|       if (!state.interactionHooksInstalled && typeof doc.addEventListener === "function") {
  #|         doc.addEventListener("fullscreenchange", () => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null || current.canvas == null) return;
  #|           current.fullscreen = doc.fullscreenElement === current.canvas;
  #|         });
  #|         doc.addEventListener("pointerlockchange", () => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           const canvas = current.canvas;
  #|           let mode = Number(current.cursorMode ?? 0) | 0;
  #|           if (canvas != null && doc.pointerLockElement === canvas) {
  #|             mode = 2;
  #|           } else if (mode === 2) {
  #|             mode = canvas != null && canvas.style != null && canvas.style.cursor === "none" ? 1 : 0;
  #|           }
  #|           if (mode !== 1 && mode !== 2) mode = 0;
  #|           current.cursorMode = mode;
  #|           if (canvas != null && canvas.style != null) {
  #|             canvas.style.cursor = mode === 0 ? "" : "none";
  #|           }
  #|         });
  #|         // Keep InputSnapshot's numeric contract, but derive it exclusively
  #|         // from physical positions. key/keyCode depend on Dvorak/AZERTY/IME.
  #|         const physicalKeyCodes = {
  #|           Backspace: 8, Tab: 9, Enter: 13, NumpadEnter: 13,
  #|           ShiftLeft: 16, ShiftRight: 16, ControlLeft: 17, ControlRight: 17,
  #|           AltLeft: 18, AltRight: 18, Pause: 19, CapsLock: 20,
  #|           Escape: 27, Space: 32, PageUp: 33, PageDown: 34, End: 35, Home: 36,
  #|           ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40,
  #|           PrintScreen: 44, Insert: 45, Delete: 46,
  #|           MetaLeft: 91, MetaRight: 92, ContextMenu: 93,
  #|           NumpadMultiply: 106, NumpadAdd: 107, NumpadComma: 108,
  #|           NumpadSubtract: 109, NumpadDecimal: 110, NumpadDivide: 111,
  #|           NumLock: 144, ScrollLock: 145, Semicolon: 186, Equal: 187,
  #|           NumpadEqual: 187, Comma: 188, Minus: 189, Period: 190, Slash: 191,
  #|           Backquote: 192, BracketLeft: 219, Backslash: 220,
  #|           BracketRight: 221, Quote: 222, IntlBackslash: 226,
  #|         };
  #|         const normalizeKeyCode = (event) => {
  #|           const code = event?.code ?? "";
  #|           if (/^Key[A-Z]$/.test(code)) return code.charCodeAt(3);
  #|           if (/^Digit[0-9]$/.test(code)) return code.charCodeAt(5);
  #|           if (/^Numpad[0-9]$/.test(code)) return 96 + Number(code.slice(6));
  #|           if (/^F([1-9]|1[0-9]|2[0-4])$/.test(code)) return 111 + Number(code.slice(1));
  #|           return Object.hasOwn(physicalKeyCodes, code) ? physicalKeyCodes[code] : 0;
  #|         };
  #|         const eventTargetsCanvas = (current, event) => {
  #|           const canvas = current?.canvas;
  #|           const target = event?.target;
  #|           if (canvas == null || target == null) return false;
  #|           return target === canvas || (typeof canvas.contains === "function" && canvas.contains(target));
  #|         };
  #|         const focusCanvas = (current) => {
  #|           const canvas = current?.canvas;
  #|           if (canvas == null || typeof canvas.focus !== "function") return;
  #|           if ((Number(canvas.tabIndex ?? -1) | 0) < 0) {
  #|             canvas.tabIndex = 0;
  #|           }
  #|           try {
  #|             canvas.focus({ preventScroll: true });
  #|           } catch (_) {
  #|             try { canvas.focus(); } catch (_focusError) {}
  #|           }
  #|         };
  #|         const isCanvasFocused = (current, documentRef) => {
  #|           return current?.canvas != null && documentRef?.activeElement === current.canvas;
  #|         };
  #|         const shouldPreventCanvasKeyDefault = (current, documentRef, event) => {
  #|           const key = normalizeKeyCode(event);
  #|           // A focused game canvas consumes text keys as well as scrolling.
  #|           // Otherwise native text input can ring the macOS warning bell.
  #|           return isCanvasFocused(current, documentRef) &&
  #|             (event.key?.length === 1 || key === 32 || key === 33 || key === 34 || key === 35 || key === 36 || key === 37 || key === 38 || key === 39 || key === 40);
  #|         };
  #|         const addPressedKey = (current, key) => {
  #|           if (key <= 0) return;
  #|           if (!Array.isArray(current.pressedKeys)) current.pressedKeys = [];
  #|           for (let i = 0; i < current.pressedKeys.length; i++) {
  #|             if ((Number(current.pressedKeys[i]) | 0) === key) return;
  #|           }
  #|           current.pressedKeys.push(key);
  #|         };
  #|         const removePressedKey = (current, key) => {
  #|           if (key <= 0) return;
  #|           if (!Array.isArray(current.pressedKeys)) {
  #|             current.pressedKeys = [];
  #|             return;
  #|           }
  #|           const next = [];
  #|           for (let i = 0; i < current.pressedKeys.length; i++) {
  #|             const value = Number(current.pressedKeys[i]) | 0;
  #|             if (value !== key) next.push(value);
  #|           }
  #|           current.pressedKeys = next;
  #|         };
  #|         const normalizeMouseButton = (event) => {
  #|           if (event == null) return -1;
  #|           const raw = Number(event.button ?? -1) | 0;
  #|           return raw >= 0 ? raw : -1;
  #|         };
  #|         const addPressedMouseButton = (current, button) => {
  #|           if (button < 0) return;
  #|           if (!Array.isArray(current.pressedMouseButtons)) current.pressedMouseButtons = [];
  #|           for (let i = 0; i < current.pressedMouseButtons.length; i++) {
  #|             if ((Number(current.pressedMouseButtons[i]) | 0) === button) return;
  #|           }
  #|           current.pressedMouseButtons.push(button);
  #|         };
  #|         const removePressedMouseButton = (current, button) => {
  #|           if (button < 0) return;
  #|           if (!Array.isArray(current.pressedMouseButtons)) {
  #|             current.pressedMouseButtons = [];
  #|             return;
  #|           }
  #|           const next = [];
  #|           for (let i = 0; i < current.pressedMouseButtons.length; i++) {
  #|             const value = Number(current.pressedMouseButtons[i]) | 0;
  #|             if (value !== button) next.push(value);
  #|           }
  #|           current.pressedMouseButtons = next;
  #|         };
  #|         const syncTouches = (current, event) => {
  #|           if (current == null) return;
  #|           const list = event?.touches;
  #|           if (list == null || typeof list.length !== "number") {
  #|             current.touches = [];
  #|             return;
  #|           }
  #|           const next = [];
  #|           for (let i = 0; i < list.length; i++) {
  #|             const touch = list[i];
  #|             if (touch == null) continue;
  #|             let x = Number(touch.clientX ?? 0);
  #|             let y = Number(touch.clientY ?? 0);
  #|             if (current.canvas != null && typeof current.canvas.getBoundingClientRect === "function") {
  #|               const rect = current.canvas.getBoundingClientRect();
  #|               x = x - Number(rect.left ?? 0);
  #|               y = y - Number(rect.top ?? 0);
  #|             }
  #|             next.push({
  #|               id: Number(touch.identifier ?? 0) | 0,
  #|               x: Number.isFinite(x) ? x : 0,
  #|               y: Number.isFinite(y) ? y : 0,
  #|             });
  #|           }
  #|           current.touches = next;
  #|         };
  #|         const updateCursor = (current, event) => {
  #|           if (current == null || event == null) return;
  #|           let x = Number(event.clientX ?? 0);
  #|           let y = Number(event.clientY ?? 0);
  #|           if (current.canvas != null && typeof current.canvas.getBoundingClientRect === "function") {
  #|             const rect = current.canvas.getBoundingClientRect();
  #|             x = x - Number(rect.left ?? 0);
  #|             y = y - Number(rect.top ?? 0);
  #|           }
  #|           current.cursorX = Number.isFinite(x) ? x : 0;
  #|           current.cursorY = Number.isFinite(y) ? y : 0;
  #|         };
  #|         doc.addEventListener("mousemove", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           updateCursor(current, event);
  #|         });
  #|         doc.addEventListener("mousedown", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           if (eventTargetsCanvas(current, event)) {
  #|             focusCanvas(current);
  #|           }
  #|           updateCursor(current, event);
  #|           addPressedMouseButton(current, normalizeMouseButton(event));
  #|         });
  #|         doc.addEventListener("mouseup", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           updateCursor(current, event);
  #|           removePressedMouseButton(current, normalizeMouseButton(event));
  #|         });
  #|         doc.addEventListener("wheel", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           const dx = Number(event?.deltaX ?? 0);
  #|           const dy = Number(event?.deltaY ?? 0);
  #|           current.wheelX = Number(current.wheelX ?? 0) + (Number.isFinite(dx) ? dx : 0);
  #|           current.wheelY = Number(current.wheelY ?? 0) + (Number.isFinite(dy) ? dy : 0);
  #|         }, { passive: true });
  #|         doc.addEventListener("touchstart", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           if (eventTargetsCanvas(current, event)) {
  #|             focusCanvas(current);
  #|           }
  #|           syncTouches(current, event);
  #|         }, { passive: true });
  #|         doc.addEventListener("touchmove", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           syncTouches(current, event);
  #|         }, { passive: true });
  #|         doc.addEventListener("touchend", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           syncTouches(current, event);
  #|         }, { passive: true });
  #|         doc.addEventListener("touchcancel", (event) => {
  #|           const current = root.__kaguraWebRuntime;
  #|           if (current == null) return;
  #|           syncTouches(current, event);
  #|         }, { passive: true });
  #|         const targetWindow = typeof window === "undefined" ? null : window;
  #|         if (targetWindow != null && typeof targetWindow.addEventListener === "function") {
  #|           targetWindow.addEventListener("keydown", (event) => {
  #|             const current = root.__kaguraWebRuntime;
  #|             if (current == null) return;
  #|             // Browser shortcuts and editing controls are not game input.
  #|             if (event.ctrlKey || event.metaKey || event.altKey || event.target?.isContentEditable || event.target?.closest?.("input,textarea,select")) return;
  #|             if (shouldPreventCanvasKeyDefault(current, doc, event) && typeof event.preventDefault === "function") {
  #|               event.preventDefault();
  #|             }
  #|             addPressedKey(current, normalizeKeyCode(event));
  #|           });
  #|           targetWindow.addEventListener("keyup", (event) => {
  #|             const current = root.__kaguraWebRuntime;
  #|             if (current == null) return;
  #|             removePressedKey(current, normalizeKeyCode(event));
  #|           });
  #|           targetWindow.addEventListener("blur", () => {
  #|             const current = root.__kaguraWebRuntime;
  #|             if (current == null) return;
  #|             current.pressedKeys = [];
  #|             current.pressedMouseButtons = [];
  #|             current.touches = [];
  #|             current.wheelX = 0;
  #|             current.wheelY = 0;
  #|           });
  #|         }
  #|         state.interactionHooksInstalled = true;
  #|         state.inputHooksInstalled = true;
  #|       }
  #|     }
  #|     return state;
  #|   });
  #|   ensureState(selector);
  #| }

///|
extern "js" fn js_set_should_close(value : Bool) -> Unit =
  #| (value) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState("#app");
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   state.shouldClose = !!value;
  #| }

///|
extern "js" fn js_should_close_state() -> Bool =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return false;
  #|   return !!state.shouldClose;
  #| }

///|
extern "js" fn js_set_fullscreen(selector : String, enabled : Bool) -> Bool =
  #| (selector, enabled) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState(selector);
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   if (doc == null || typeof doc.querySelector !== "function") {
  #|     state.fullscreen = !!enabled;
  #|     return !!state.fullscreen;
  #|   }
  #|   const target = doc.querySelector(selector);
  #|   if (target == null) {
  #|     state.fullscreen = !!enabled;
  #|     return !!state.fullscreen;
  #|   }
  #|   if (enabled) {
  #|     if (doc.fullscreenElement === target) {
  #|       state.fullscreen = true;
  #|       return true;
  #|     }
  #|     if (typeof target.requestFullscreen === "function") {
  #|       Promise.resolve(target.requestFullscreen()).catch(() => {
  #|         const current = root.__kaguraWebRuntime;
  #|         if (current != null) current.fullscreen = doc.fullscreenElement === target;
  #|       });
  #|       state.fullscreen = true;
  #|       return true;
  #|     }
  #|     state.fullscreen = doc.fullscreenElement === target;
  #|     return !!state.fullscreen;
  #|   }
  #|   if (doc.fullscreenElement != null && typeof doc.exitFullscreen === "function") {
  #|     Promise.resolve(doc.exitFullscreen()).catch(() => {
  #|       const current = root.__kaguraWebRuntime;
  #|       if (current != null) current.fullscreen = doc.fullscreenElement === target;
  #|     });
  #|   }
  #|   state.fullscreen = false;
  #|   return false;
  #| }

///|
extern "js" fn js_is_fullscreen(selector : String, fallback : Bool) -> Bool =
  #| (selector, fallback) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState(selector);
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   if (doc == null || typeof doc.querySelector !== "function") {
  #|     if (state.fullscreen == null) state.fullscreen = !!fallback;
  #|     return !!state.fullscreen;
  #|   }
  #|   const target = doc.querySelector(selector);
  #|   if (target == null) {
  #|     if (state.fullscreen == null) state.fullscreen = !!fallback;
  #|     return !!state.fullscreen;
  #|   }
  #|   state.fullscreen = doc.fullscreenElement === target;
  #|   return !!state.fullscreen;
  #| }

///|
extern "js" fn js_set_cursor_mode(selector : String, mode : Int32) -> Int32 =
  #| (selector, mode) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState(selector);
  #|   }
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   let nextMode = Number(mode) | 0;
  #|   if (nextMode !== 1 && nextMode !== 2) nextMode = 0;
  #|   if (doc != null && typeof doc.querySelector === "function") {
  #|     const canvas = doc.querySelector(selector);
  #|     if (canvas != null) {
  #|       if (nextMode === 0) {
  #|         if (canvas.style != null) canvas.style.cursor = "";
  #|         if (doc.pointerLockElement === canvas && typeof doc.exitPointerLock === "function") {
  #|           doc.exitPointerLock();
  #|         }
  #|       } else if (nextMode === 1) {
  #|         if (canvas.style != null) canvas.style.cursor = "none";
  #|       } else {
  #|         if (canvas.style != null) canvas.style.cursor = "none";
  #|         if (doc.pointerLockElement !== canvas && typeof canvas.requestPointerLock === "function") {
  #|           try {
  #|             canvas.requestPointerLock();
  #|           } catch (_) {}
  #|         }
  #|       }
  #|     }
  #|   }
  #|   state.cursorMode = nextMode;
  #|   return nextMode;
  #| }

///|
extern "js" fn js_cursor_mode(selector : String, fallback : Int32) -> Int32 =
  #| (selector, fallback) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState(selector);
  #|   }
  #|   const state = root.__kaguraWebRuntime;
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   if (doc != null && typeof doc.querySelector === "function") {
  #|     const canvas = doc.querySelector(selector);
  #|     if (canvas != null && doc.pointerLockElement === canvas) {
  #|       state.cursorMode = 2;
  #|       return 2;
  #|     }
  #|     if (canvas != null && Number(state?.cursorMode ?? fallback) === 2) {
  #|       state.cursorMode = canvas.style != null && canvas.style.cursor === "none" ? 1 : 0;
  #|     }
  #|   }
  #|   if (state == null) return (Number(fallback) | 0);
  #|   const mode = Number(state.cursorMode ?? fallback) | 0;
  #|   if (mode !== 1 && mode !== 2) return 0;
  #|   return mode;
  #| }

///|
extern "js" fn js_set_device_scale_factor(scale : Double) -> Double =
  #| (scale) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState("#app");
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   const normalized = Number(scale) > 0 ? Number(scale) : 1;
  #|   state.deviceScaleOverride = normalized;
  #|   return normalized;
  #| }

///|
extern "js" fn js_device_scale_factor(fallback : Double) -> Double =
  #| (fallback) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const safeFallback = Number(fallback) > 0 ? Number(fallback) : 1;
  #|   if (state == null) return safeFallback;
  #|   const override = Number(state.deviceScaleOverride ?? 0);
  #|   if (override > 0) return override;
  #|   const dpr = Number(state.dpr ?? safeFallback);
  #|   return dpr > 0 ? dpr : safeFallback;
  #| }

///|
extern "js" fn js_set_vsync_enabled(enabled : Bool) -> Bool =
  #| (enabled) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState("#app");
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   state.vsyncEnabled = !!enabled;
  #|   return !!enabled;
  #| }

///|
extern "js" fn js_is_vsync_enabled(fallback : Bool) -> Bool =
  #| (fallback) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || state.vsyncEnabled == null) return !!fallback;
  #|   return !!state.vsyncEnabled;
  #| }

///|
extern "js" fn js_input_cursor_x() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.cursorX ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_cursor_y() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.cursorY ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_wheel_x() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.wheelX ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_wheel_y() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.wheelY ?? 0) || 0;
  #| }

///|
extern "js" fn js_clear_input_wheel() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   state.wheelX = 0;
  #|   state.wheelY = 0;
  #| }

///|
extern "js" fn js_input_pressed_key_count() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedKeys)) return 0;
  #|   return Math.max(0, Number(state.pressedKeys.length) | 0);
  #| }

///|
extern "js" fn js_input_pressed_key_at(index : Int32) -> Int32 =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedKeys)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.pressedKeys.length) return 0;
  #|   return Number(state.pressedKeys[i] ?? 0) | 0;
  #| }

///|
extern "js" fn js_input_pressed_mouse_button_count() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedMouseButtons)) return 0;
  #|   return Math.max(0, Number(state.pressedMouseButtons.length) | 0);
  #| }

///|
extern "js" fn js_input_pressed_mouse_button_at(index : Int32) -> Int32 =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedMouseButtons)) return -1;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.pressedMouseButtons.length) return -1;
  #|   return Number(state.pressedMouseButtons[i] ?? -1) | 0;
  #| }

///|
extern "js" fn js_input_touch_count() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   return Math.max(0, Number(state.touches.length) | 0);
  #| }

///|
extern "js" fn js_input_touch_id_at(index : Int32) -> Int32 =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.touches.length) return 0;
  #|   const touch = state.touches[i];
  #|   return Number(touch?.id ?? 0) | 0;
  #| }

///|
extern "js" fn js_input_touch_x_at(index : Int32) -> Double =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.touches.length) return 0;
  #|   const touch = state.touches[i];
  #|   return Number(touch?.x ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_touch_y_at(index : Int32) -> Double =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.touches.length) return 0;
  #|   const touch = state.touches[i];
  #|   return Number(touch?.y ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_gamepad_count() -> Int32 =
  #| () => {
  #|   const root=globalThis,state=root.__kaguraWebRuntime??(root.__kaguraWebRuntime={});
  #|   const test=Array.isArray(state.testGamepads)&&state.testGamepads.length>0;
  #|   let pads=[];
  #|   state.gamepadCaptureStatus='ready';
  #|   try {
  #|     const doc=root.document;
  #|     if(test) pads=state.testGamepads;
  #|     else if(typeof root.navigator?.getGamepads!=="function") state.gamepadCaptureStatus='unavailable';
  #|     else if(doc?.hidden) state.gamepadCaptureStatus='hidden';
  #|     else if(typeof doc?.hasFocus==='function'&&!doc.hasFocus()) state.gamepadCaptureStatus='unfocused';
  #|     else pads=root.navigator.getGamepads()??[];
  #|   } catch(error) { state.gamepadCaptureStatus=error?.name==='SecurityError'?'denied':'error'; }
  #|   // Preserve unmapped HID hat sentinels (>1); sticks are clamped after mapping.
  #|   const finite=v=>Number.isFinite(v)?v:0;
  #|   state.gamepadFrame=Array.from(pads??[]).flatMap((pad,index)=>{
  #|     if(!pad||pad.connected===false)return [];
  #|     const buttons=test?Array.from({length:Math.max(17,...(pad.pressedButtons??[]).map(i=>i+1))},(_,i)=>({pressed:pad.pressedButtons?.includes(i)??false,value:pad.pressedButtons?.includes(i)?1:0})):Array.from(pad.buttons??[],b=>({pressed:!!b?.pressed,value:Number.isFinite(b?.value)?Math.max(0,Math.min(1,b.value)):0}));
  #|     return [{index:test?Number(pad.id??index)|0:Number(pad.index??index)|0,id:String(pad.id??''),mapping:test?'standard':String(pad.mapping??''),connected:true,axes:Array.from(pad.axes??[],finite),buttons,pressedButtons:buttons.flatMap((b,i)=>b.pressed?[i]:[])}];
  #|   });
  #|   return state.gamepadFrame.length;
  #| }

///|
extern "js" fn js_input_gamepad_id_at(index : Int32) -> Int32 =
  #| index => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.index ?? -1

///|
extern "js" fn js_input_gamepad_pressed_button_count(
  gamepad_index : Int32,
) -> Int32 =
  #| index => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.pressedButtons.length ?? 0

///|
extern "js" fn js_input_gamepad_pressed_button_at(
  gamepad_index : Int32,
  button_index : Int32,
) -> Int32 =
  #| (index,button) => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.pressedButtons[button] ?? -1

///|
extern "js" fn js_input_gamepad_axis_count(gamepad_index : Int32) -> Int32 =
  #| index => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.axes.length ?? 0

///|
extern "js" fn js_input_gamepad_axis_at(
  gamepad_index : Int32,
  axis_index : Int32,
) -> Double =
  #| (index,axis) => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.axes[axis] ?? 0

///|
extern "js" fn test_gamepad_browser_setup() -> Unit =
  #| () => {
  #|   const nav=globalThis.navigator??(globalThis.navigator={});
  #|   globalThis.__padBrowserTest={descriptor:Object.getOwnPropertyDescriptor(nav,'getGamepads'),reads:0,deny:false,pad:{index:3,id:'test',mapping:'standard',connected:true,axes:[.5,-.5,9/7],buttons:[{pressed:true,value:1}]}};
  #|   Object.defineProperty(nav,'getGamepads',{configurable:true,value:()=>{const t=globalThis.__padBrowserTest;t.reads++;if(t.deny)throw new Error('denied');return [null,null,null,t.pad];}});
  #| }

///|
extern "js" fn test_gamepad_browser_reads() -> Int32 =
  #| () => globalThis.__padBrowserTest.reads

///|
extern "js" fn test_gamepad_capture_status() -> String =
  #| () => globalThis.__kaguraWebRuntime?.gamepadCaptureStatus ?? "uninitialized"

///|
extern "js" fn test_gamepad_browser_change(deny : Bool) -> Unit =
  #| deny => { const t=globalThis.__padBrowserTest;t.pad.axes[0]=.9;t.pad.buttons[0].pressed=false;t.deny=deny; }

///|
extern "js" fn test_gamepad_browser_restore() -> Unit =
  #| () => { const d=globalThis.__padBrowserTest.descriptor;if(d)Object.defineProperty(navigator,'getGamepads',d);else delete navigator.getGamepads;delete globalThis.__padBrowserTest; }

///|
test "gamepad capture polls once, freezes sparse device state and safely releases denied input" {
  test_reset_gamepad_state()
  test_gamepad_browser_setup()
  assert_eq(js_input_gamepad_count(), 1)
  assert_eq(test_gamepad_capture_status(), "ready")
  test_gamepad_browser_change(false)
  assert_eq(js_input_gamepad_id_at(0), 3)
  assert_eq(js_input_gamepad_axis_count(0), 3)
  assert_eq(js_input_gamepad_axis_at(0, 0), 0.5)
  // Unmapped HID hats encode neutral outside [-1, 1]. Preserve it until mapping.
  assert_true(js_input_gamepad_axis_at(0, 2) > 1.0)
  assert_eq(js_input_gamepad_pressed_button_count(0), 1)
  assert_eq(js_input_gamepad_pressed_button_at(0, 0), 0)
  assert_eq(test_gamepad_browser_reads(), 1)
  assert_eq(js_input_gamepad_count(), 1)
  assert_eq(js_input_gamepad_axis_at(0, 0), 0.9)
  test_gamepad_browser_change(true)
  assert_eq(js_input_gamepad_count(), 0)
  assert_eq(test_gamepad_capture_status(), "error")
  assert_eq(js_input_gamepad_axis_at(0, 0), 0.0)
  test_gamepad_browser_restore()
}

///|
extern "js" fn js_request_attention() -> Unit =
  #| () => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState("#app");
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   state.attentionRequests = (Number(state.attentionRequests ?? 0) | 0) + 1;
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   if (doc != null && typeof doc.hasFocus === "function" && !doc.hasFocus()) {
  #|     const title = typeof doc.title === "string" ? doc.title : "";
  #|     if (title.length > 0 && !title.startsWith("(*) ")) {
  #|       doc.title = "(*) " + title;
  #|     }
  #|   }
  #| }

///|
extern "js" fn js_try_initialize_webgpu(
  selector : String,
  fallback_width : Int32,
  fallback_height : Int32,
) -> Bool =
  #| (selector, fallbackWidth, fallbackHeight) => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {
  #|     nextSurfaceId: 100,
  #|     selector: "#app",
  #|     canvas: null,
  #|     surfaceId: 0,
  #|     width: fallbackWidth,
  #|     height: fallbackHeight,
  #|     dpr: 1,
  #|     webgpu: { context: null, device: null, format: "bgra8unorm", pending: null, _pipeline: null, _pipelineFormat: "", _configuredFormat: "", _uniformBGL: null, _texBGL: null, _defaultTexture: null, _defaultTexView: null, _defaultSampler: null, _drawResourceCache: null, _currentDraw: null, _pendingTexture: null, presentScheduled: false, clear: [0, 0, 0, 1], commands: [], textures: null, lastError: "" },
  #|   });
  #|   state.selector = selector;
  #|   const doc = typeof document === "undefined" ? null : document;
  #|   if (doc != null && typeof doc.querySelector === "function") {
  #|     const canvas = doc.querySelector(selector);
  #|     if (canvas == null || typeof canvas.getContext !== "function") return false;
  #|     const CanvasType = typeof HTMLCanvasElement === "undefined" ? null : HTMLCanvasElement;
  #|     if (CanvasType != null && !(canvas instanceof CanvasType)) return false;
  #|     const dpr = Math.min(Number(root.devicePixelRatio ?? 1) || 1, Number(state.maxDevicePixelRatio) || Infinity);
  #|     const rect = typeof canvas.getBoundingClientRect === "function"
  #|       ? canvas.getBoundingClientRect()
  #|       : { width: fallbackWidth, height: fallbackHeight };
  #|     const cssWidth = rect.width > 0 ? rect.width : fallbackWidth;
  #|     const cssHeight = rect.height > 0 ? rect.height : fallbackHeight;
  #|     const pixelWidth = Math.max(1, Math.round(cssWidth * dpr));
  #|     const pixelHeight = Math.max(1, Math.round(cssHeight * dpr));
  #|     if (canvas.width !== pixelWidth) canvas.width = pixelWidth;
  #|     if (canvas.height !== pixelHeight) canvas.height = pixelHeight;
  #|     if (canvas.__kaguraSurfaceId == null) {
  #|       canvas.__kaguraSurfaceId = state.nextSurfaceId++;
  #|     }
  #|     state.canvas = canvas;
  #|     state.surfaceId = Number(canvas.__kaguraSurfaceId) | 0;
  #|     state.width = pixelWidth;
  #|     state.height = pixelHeight;
  #|     state.dpr = dpr;
  #|   } else {
  #|     state.canvas = null;
  #|     state.surfaceId = 1;
  #|     state.width = fallbackWidth;
  #|     state.height = fallbackHeight;
  #|     state.dpr = 1;
  #|   }
  #|   if (state == null || state.canvas == null) {
  #|     return true;
  #|   }
  #|   const nav = typeof navigator === "undefined" ? null : navigator;
  #|   if (nav == null || nav.gpu == null) {
  #|     return false;
  #|   }
  #|   const context = state.canvas.getContext("webgpu");
  #|   if (context == null) {
  #|     return false;
  #|   }
  #|   state.webgpu.context = context;
  #|   if (state.webgpu.device != null) {
  #|     return true;
  #|   }
  #|   if (state.webgpu.pending == null) {
  #|     const gpu = state.webgpu;
  #|     const generation = gpu.startupGeneration = (gpu.startupGeneration ?? 0) + 1;
  #|     gpu.lastError = "";
  #|     state.webgpu.pending = nav.gpu.requestAdapter()
  #|       .then((adapter) => {
  #|         if (adapter == null) throw new Error("No compatible WebGPU adapter");
  #|         const supportsTimestampQuery = adapter.features != null &&
  #|           typeof adapter.features.has === "function" &&
  #|           adapter.features.has("timestamp-query");
  #|         const requestOptions = supportsTimestampQuery
  #|           ? { requiredFeatures: ["timestamp-query"] }
  #|           : undefined;
  #|         return adapter.requestDevice(requestOptions).then((device) => {
  #|           if (device != null) {
  #|             device.__kaguraTimestampQueryEnabled = supportsTimestampQuery;
  #|           }
  #|           return device;
  #|         });
  #|       })
  #|       .then((device) => {
  #|         if (device == null) throw new Error("WebGPU device request returned no device");
  #|         if (gpu.startupGeneration !== generation) { device.destroy?.(); return; }
  #|         const format = typeof nav.gpu.getPreferredCanvasFormat === "function"
  #|           ? nav.gpu.getPreferredCanvasFormat()
  #|           : "bgra8unorm";
  #|         state.webgpu.format = format;
  #|         state.webgpu.device = device;
  #|         device.lost?.then(info => {
  #|           if (gpu.startupGeneration === generation) { gpu.lastError = `WebGPU device lost: ${info.message}`; gpu.device = null; }
  #|         });
  #|         state.webgpu._pipeline = null;
  #|         state.webgpu._pipelineFormat = "";
  #|         state.webgpu._configuredFormat = "";
  #|         if (state.webgpu.context != null) {
  #|           state.webgpu.context.configure({
  #|             device,
  #|             format,
  #|             alphaMode: "opaque",
  #|           });
  #|           state.webgpu._configuredFormat = format;
  #|         }
  #|       })
  #|       .catch((error) => {
  #|         if (gpu.startupGeneration !== generation) return;
  #|         state.webgpu.lastError = String(error);
  #|         state.webgpu.device = null;
  #|         state.webgpu._pipeline = null;
  #|         state.webgpu._pipelineFormat = "";
  #|         state.webgpu._configuredFormat = "";
  #|       })
  #|       .finally(() => {
  #|         if (gpu.startupGeneration === generation) state.webgpu.pending = null;
  #|       });
  #|   }
  #|   return false;
  #| }

///|
extern "js" fn js_release_webgpu_resources() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const gpu = state == null ? null : state.webgpu;
  #|   if (gpu == null) return;
  #|   gpu.startupGeneration = (gpu.startupGeneration ?? 0) + 1;
  #|   if (gpu.presentFrameHandle != null && typeof globalThis.cancelAnimationFrame === "function") globalThis.cancelAnimationFrame(gpu.presentFrameHandle);
  #|   gpu.presentFrameHandle = null;
  #|   gpu.pending = null;
  #|   const gfx = globalThis.__kaguraGfx;
  #|   if (gfx != null) { gfx.release(gpu); gpu.presentScheduled = false; return; }
  #|   const releaseBufferEntries = (entries) => {
  #|     if (!Array.isArray(entries)) return;
  #|     for (let i = 0; i < entries.length; i += 1) {
  #|       const entry = entries[i];
  #|       const buffer = entry == null ? null : entry.buffer;
  #|       if (buffer != null && typeof buffer.destroy === "function") {
  #|         try { buffer.destroy(); } catch (_) {}
  #|       }
  #|     }
  #|   };
  #|   const cache = gpu._drawResourceCache;
  #|   if (cache != null) {
  #|     releaseBufferEntries(cache.vertexBuffers);
  #|     releaseBufferEntries(cache.indexBuffers);
  #|     releaseBufferEntries(cache.uniformBuffers);
  #|   }
  #|   const textures = gpu.textures;
  #|   if (textures != null && typeof textures.values === "function") {
  #|     for (const entry of textures.values()) {
  #|       const texture = entry == null ? null : entry.texture;
  #|       if (texture != null && typeof texture.destroy === "function") {
  #|         try { texture.destroy(); } catch (_) {}
  #|       }
  #|     }
  #|   }
  #|   if (textures != null && typeof textures.clear === "function") {
  #|     textures.clear();
  #|   }
  #|   if (gpu._defaultTexture != null && typeof gpu._defaultTexture.destroy === "function") {
  #|     try { gpu._defaultTexture.destroy(); } catch (_) {}
  #|   }
  #|   if (gpu.context != null && typeof gpu.context.unconfigure === "function") {
  #|     try { gpu.context.unconfigure(); } catch (_) {}
  #|   }
  #|   gpu._pipeline = null;
  #|   gpu._pipelineFormat = "";
  #|   gpu._configuredFormat = "";
  #|   gpu._uniformBGL = null;
  #|   gpu._texBGL = null;
  #|   gpu._defaultTexture = null;
  #|   gpu._defaultTexView = null;
  #|   gpu._defaultSampler = null;
  #|   gpu._drawResourceCache = null;
  #|   gpu._pendingTexture = null;
  #|   gpu._currentDraw = null;
  #|   gpu.commands = [];
  #|   gpu.textures = new Map();
  #|   gpu.presentScheduled = false;
  #| }

///|
extern "js" fn js_webgpu_begin(
  clear_r : Double,
  clear_g : Double,
  clear_b : Double,
  clear_a : Double,
) -> Unit =
  #| (r, g, b, a) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null) return;
  #|   gpu.clear = [r, g, b, a];
  #|   if (globalThis.__kaguraGfx?.beginDrawFrame) globalThis.__kaguraGfx.beginDrawFrame(gpu);
  #|   else gpu.commands = [];
  #|   gpu._currentDraw = null;
  #| }

///|
extern "js" fn js_gfx_draw_begin(
  vertex_count : Int32,
  index_count : Int32,
  src_image_id : Int32,
  uniform_r : Int32,
  uniform_g : Int32,
  uniform_b : Int32,
  uniform_a : Int32,
  dst_id : Int32,
  dst_width : Int32,
  dst_height : Int32,
) -> Unit =
  #| (vertexCount, indexCount, srcImageId, uniformR, uniformG, uniformB, uniformA, dstId, dstW, dstH) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null) return;
  #|   gpu._currentDraw = {
  #|     vertexData: new Float32Array((vertexCount | 0) * 4),
  #|     indices: new Uint32Array(indexCount | 0),
  #|     srcImageId: srcImageId | 0,
  #|     uniformR: (uniformR & 0xff) / 255.0,
  #|     uniformG: (uniformG & 0xff) / 255.0,
  #|     uniformB: (uniformB & 0xff) / 255.0,
  #|     uniformA: (uniformA & 0xff) / 255.0,
  #|     dstImageId: dstId | 0,
  #|     dstWidth: Math.max(1, dstW | 0),
  #|     dstHeight: Math.max(1, dstH | 0),
  #|   };
  #| }

///|
extern "js" fn js_gfx_draw_vertex(
  offset : Int32,
  x : Double,
  y : Double,
  u : Double,
  v : Double,
) -> Unit =
  #| (offset, x, y, u, v) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null || gpu._currentDraw == null) return;
  #|   const base = (offset | 0) * 4;
  #|   gpu._currentDraw.vertexData[base] = x;
  #|   gpu._currentDraw.vertexData[base + 1] = y;
  #|   gpu._currentDraw.vertexData[base + 2] = u;
  #|   gpu._currentDraw.vertexData[base + 3] = v;
  #| }

///|
extern "js" fn js_gfx_draw_index(offset : Int32, value : Int32) -> Unit =
  #| (offset, value) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null || gpu._currentDraw == null) return;
  #|   gpu._currentDraw.indices[offset | 0] = value | 0;
  #| }

///|
extern "js" fn js_gfx_draw_end() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null || gpu._currentDraw == null) return;
  #|   if (!Array.isArray(gpu.commands)) gpu.commands = [];
  #|   gpu.commands.push(gpu._currentDraw);
  #|   gpu._currentDraw = null;
  #| }

///|
extern "js" fn js_is_custom_shader(source : String) -> Bool =
  #| source => source.includes("@vertex")

///|
#external
priv type GeometryKey

///|
/// Only compare object identity in JS. Read all elements through MoonBit.
fn[T] geometry_key(values : Array[T]) -> GeometryKey = "%identity"

///|
extern "js" fn new_vertices(n : Int32) -> FixedArray[Float] =
  #| n => new Float32Array(n)

///|
extern "js" fn new_indices(n : Int32) -> FixedArray[UInt32] =
  #| n => new Uint32Array(n)

///|
fn copy_vertices(values : Array[Double]) -> FixedArray[Float] {
  let out = new_vertices(values.length())
  for i, value in values {
    out[i] = Float::from_double(value)
  }
  out
}

///|
fn copy_indices(values : Array[Int32]) -> FixedArray[UInt32] {
  let out = new_indices(values.length())
  for i, value in values {
    out[i] = value.reinterpret_as_uint()
  }
  out
}

///|
fn snapshot_indices(
  values : Array[Int32],
  previous : FixedArray[UInt32],
) -> FixedArray[UInt32] {
  if previous.length() == values.length() {
    for i, value in values {
      if previous[i] != value.reinterpret_as_uint() {
        return copy_indices(values)
      }
    }
    return previous
  }
  copy_indices(values)
}

///|
fn pack_ints(values : Array[Int32]) -> FixedArray[Int32] {
  FixedArray::from_array(values[:])
}

///|
extern "js" fn js_gfx_custom_draw_submit(
  shader_id : Int32,
  shader_source : String,
  vertex_key : GeometryKey,
  index_key : GeometryKey,
  vertices : () -> FixedArray[Float],
  indices : (FixedArray[UInt32]) -> FixedArray[UInt32],
  uniforms : FixedArray[Int32],
  sources : FixedArray[Int32],
  dst_id : Int32,
  dst_width : Int32,
  dst_height : Int32,
  blend_mode : Int32,
  instance_count : Int32,
  vertex_stride_hint : Int32,
  first_index : Int32,
  index_count : Int32,
) -> Unit =
  #| (shaderId, shaderSource, vertexKey, indexKey, vertices, indices, uniforms, sources, dstId, dstW, dstH, blendMode, instanceCount, vertexStrideHint, firstIndex, indexCount) => {
  #|   const gpu = globalThis.__kaguraWebRuntime?.webgpu;
  #|   if (!gpu) return;
  #|   const gfx = globalThis.__kaguraGfx;
  #|   let geometry = gpu._registeredGeometry?.get(vertexKey)?.get(indexKey)?.snapshot;
  #|   if (!geometry) {
  #|     const cache = gpu._moonIndexSnapshots ??= new WeakMap();
  #|     const previous = cache.get(indexKey) ?? (gpu._emptyIndexSnapshot ??= new Uint32Array(0));
  #|     const packed = indices(previous);
  #|     if (packed !== previous) cache.set(indexKey, packed);
  #|     geometry = {vertexData: vertices(), indices: packed, immutableGeometry: true};
  #|   }
  #|   const command = {
  #|     isCustom: true, shaderId, shaderSource, ...geometry,
  #|     uniformDwords: uniforms, srcImageIds: sources,
  #|     dstImageId: dstId, dstWidth: Math.max(1,dstW), dstHeight: Math.max(1,dstH),
  #|     blendMode, instanceCount, vertexStrideHint, firstIndex, indexCount,
  #|   };
  #|   if (gfx?.enqueueCustomDraw) gfx.enqueueCustomDraw(gpu, command);
  #|   else if (gfx?.submitCustomDraw) gfx.submitCustomDraw(gpu, shaderId, shaderSource, geometry.vertexData, geometry.indices,
  #|     uniforms, sources, dstId, dstW, dstH, blendMode, instanceCount, vertexStrideHint, firstIndex, indexCount);
  #|   else (gpu.commands ??= []).push({...command, uniformDwords:new Int32Array(uniforms), srcImageIds:new Int32Array(sources)});
  #| }

///|
extern "js" fn js_gfx_upload_texture_begin(
  image_id : Int32,
  width : Int32,
  height : Int32,
) -> Unit =
  #| (imageId, width, height) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null) return;
  #|   gpu._pendingTexture = {
  #|     imageId: imageId | 0,
  #|     width: Math.max(1, width | 0),
  #|     height: Math.max(1, height | 0),
  #|     pixels: new Uint8Array(Math.max(1, width | 0) * Math.max(1, height | 0) * 4),
  #|   };
  #| }

///|
extern "js" fn js_gfx_upload_texture_pixel(
  offset : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  a : Int32,
) -> Unit =
  #| (offset, r, g, b, a) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null || gpu._pendingTexture == null) return;
  #|   const base = (offset | 0) * 4;
  #|   gpu._pendingTexture.pixels[base] = r & 0xff;
  #|   gpu._pendingTexture.pixels[base + 1] = g & 0xff;
  #|   gpu._pendingTexture.pixels[base + 2] = b & 0xff;
  #|   gpu._pendingTexture.pixels[base + 3] = a & 0xff;
  #| }

///|
extern "js" fn js_gfx_upload_texture_end() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null || gpu._pendingTexture == null || gpu.device == null) return;
  #|   const gfx = globalThis.__kaguraGfx;
  #|   if (gfx != null) { gfx.finalizeTexture(gpu); return; }
  #|   const { imageId, width, height, pixels } = gpu._pendingTexture;
  #|   gpu._pendingTexture = null;
  #|   if (width <= 0 || height <= 0) return;
  #|   if (gpu.textures == null) gpu.textures = new Map();
  #|   const existing = gpu.textures.get(imageId);
  #|   if (existing != null && (existing.width !== width || existing.height !== height)) {
  #|     if (existing.texture != null && typeof existing.texture.destroy === "function") {
  #|       existing.texture.destroy();
  #|     }
  #|     gpu.textures.delete(imageId);
  #|   }
  #|   let entry = gpu.textures.get(imageId);
  #|   if (entry == null) {
  #|     const nextRevision = existing != null && Number.isFinite(existing.revision)
  #|       ? ((existing.revision | 0) + 1)
  #|       : 1;
  #|     const texture = gpu.device.createTexture({
  #|       size: { width, height },
  #|       format: "rgba8unorm",
  #|       usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
  #|     });
  #|     const view = texture.createView();
  #|     const sampler = gpu.device.createSampler({
  #|       magFilter: "nearest",
  #|       minFilter: "nearest",
  #|       addressModeU: "clamp-to-edge",
  #|       addressModeV: "clamp-to-edge",
  #|     });
  #|     entry = { texture, view, sampler, width, height, revision: nextRevision };
  #|     gpu.textures.set(imageId, entry);
  #|   } else if (!Number.isFinite(entry.revision)) {
  #|     entry.revision = 1;
  #|   }
  #|   gpu.device.queue.writeTexture(
  #|     { texture: entry.texture },
  #|     pixels,
  #|     { bytesPerRow: width * 4 },
  #|     { width, height },
  #|   );
  #| }

///|
extern "js" fn js_webgpu_present() -> Bool =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return false;
  #|   const gpu = state.webgpu;
  #|   const device = gpu == null ? null : gpu.device;
  #|   const context = gpu == null ? null : gpu.context;
  #|   if (gpu == null || device == null || context == null) return false;
  #|   const presentNow = (currentState) => {
  #|     const canvas = currentState.canvas;
  #|     if (canvas != null && typeof canvas.getBoundingClientRect === "function") {
  #|       const dpr = Math.min(Number(globalThis.devicePixelRatio ?? 1) || 1, Number(currentState.maxDevicePixelRatio) || Infinity);
  #|       const rect = canvas.getBoundingClientRect();
  #|       const cssWidth = rect.width > 0 ? rect.width : currentState.width;
  #|       const cssHeight = rect.height > 0 ? rect.height : currentState.height;
  #|       const pixelWidth = Math.max(1, Math.round(cssWidth * dpr));
  #|       const pixelHeight = Math.max(1, Math.round(cssHeight * dpr));
  #|       if (canvas.width !== pixelWidth) canvas.width = pixelWidth;
  #|       if (canvas.height !== pixelHeight) canvas.height = pixelHeight;
  #|       currentState.width = pixelWidth;
  #|       currentState.height = pixelHeight;
  #|       currentState.dpr = dpr;
  #|     }
  #|     const currentGpu = currentState.webgpu;
  #|     const currentDevice = currentGpu == null ? null : currentGpu.device;
  #|     const currentContext = currentGpu == null ? null : currentGpu.context;
  #|     if (currentGpu == null || currentDevice == null || currentContext == null) return false;
  #|     const format = typeof currentGpu.format === "string" ? currentGpu.format : "bgra8unorm";
  #|     const gfx = globalThis.__kaguraGfx;
  #|     if (gfx != null) {
  #|       return gfx.render(currentGpu, currentDevice, currentContext, currentGpu.clear, format);
  #|     }
  #|     if (currentGpu._configuredFormat !== format) {
  #|       currentContext.configure({ device: currentDevice, format, alphaMode: "opaque" });
  #|       currentGpu._configuredFormat = format;
  #|     }
  #|     if (currentGpu._pipeline == null || currentGpu._pipelineFormat !== format) {
  #|       const shaderCode = `
  #| struct Uniforms { color: vec4f }
  #| @group(0) @binding(0) var<uniform> uniforms: Uniforms;
  #| @group(1) @binding(0) var tex: texture_2d<f32>;
  #| @group(1) @binding(1) var tex_sampler: sampler;
  #| struct VertexOutput {
  #|   @builtin(position) position: vec4f,
  #|   @location(0) uv: vec2f,
  #| }
  #| @vertex fn vs_main(@location(0) pos: vec2f, @location(1) uv: vec2f) -> VertexOutput {
  #|   var out: VertexOutput;
  #|   out.position = vec4f(pos, 0.0, 1.0);
  #|   out.uv = uv;
  #|   return out;
  #| }
  #| @fragment fn fs_main(input: VertexOutput) -> @location(0) vec4f {
  #|   let tex_color = textureSample(tex, tex_sampler, input.uv);
  #|   return tex_color * uniforms.color;
  #| }`;
  #|       const shaderModule = currentDevice.createShaderModule({ code: shaderCode });
  #|       const texBGL = currentDevice.createBindGroupLayout({
  #|         entries: [
  #|           { binding: 0, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
  #|           { binding: 1, visibility: GPUShaderStage.FRAGMENT, sampler: {} },
  #|         ],
  #|       });
  #|       const uniformBGL = currentDevice.createBindGroupLayout({
  #|         entries: [
  #|           { binding: 0, visibility: GPUShaderStage.FRAGMENT | GPUShaderStage.VERTEX, buffer: { type: "uniform" } },
  #|         ],
  #|       });
  #|       const pipelineLayout = currentDevice.createPipelineLayout({ bindGroupLayouts: [uniformBGL, texBGL] });
  #|       currentGpu._pipeline = currentDevice.createRenderPipeline({
  #|         layout: pipelineLayout,
  #|         vertex: {
  #|           module: shaderModule,
  #|           entryPoint: "vs_main",
  #|           buffers: [{
  #|             arrayStride: 16,
  #|             attributes: [
  #|               { shaderLocation: 0, offset: 0, format: "float32x2" },
  #|               { shaderLocation: 1, offset: 8, format: "float32x2" },
  #|             ],
  #|           }],
  #|         },
  #|         fragment: {
  #|           module: shaderModule,
  #|           entryPoint: "fs_main",
  #|           targets: [{
  #|             format,
  #|             blend: {
  #|               color: { srcFactor: "src-alpha", dstFactor: "one-minus-src-alpha", operation: "add" },
  #|               alpha: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
  #|             },
  #|           }],
  #|         },
  #|         primitive: { topology: "triangle-list", cullMode: "none" },
  #|       });
  #|       currentGpu._pipelineFormat = format;
  #|       currentGpu._uniformBGL = uniformBGL;
  #|       currentGpu._texBGL = texBGL;
  #|       currentGpu._drawResourceCache = null;
  #|       const defaultTex = currentDevice.createTexture({
  #|         size: { width: 1, height: 1 },
  #|         format: "rgba8unorm",
  #|         usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
  #|       });
  #|       currentDevice.queue.writeTexture(
  #|         { texture: defaultTex },
  #|         new Uint8Array([255, 255, 255, 255]),
  #|         { bytesPerRow: 4 },
  #|         { width: 1, height: 1 },
  #|       );
  #|       currentGpu._defaultTexture = defaultTex;
  #|       currentGpu._defaultTexView = defaultTex.createView();
  #|       currentGpu._defaultSampler = currentDevice.createSampler({ magFilter: "nearest", minFilter: "nearest" });
  #|     }
  #|     const [r, g, b, a] = currentGpu.clear;
  #|     const texture = currentContext.getCurrentTexture();
  #|     const view = texture.createView();
  #|     const encoder = currentDevice.createCommandEncoder();
  #|     const pass = encoder.beginRenderPass({
  #|       colorAttachments: [{ view, clearValue: { r, g, b, a }, loadOp: "clear", storeOp: "store" }],
  #|     });
  #|     const drawCommands = Array.isArray(currentGpu.commands) ? currentGpu.commands : [];
  #|     if (currentGpu._drawResourceCache == null) {
  #|       currentGpu._drawResourceCache = {
  #|         vertexBuffers: [],
  #|         indexBuffers: [],
  #|         uniformBuffers: [],
  #|         uniformBindGroups: [],
  #|         uniformBindBuffers: [],
  #|         textureBindGroups: [],
  #|         textureBindImageIds: [],
  #|         textureBindRevisions: [],
  #|       };
  #|     }
  #|     const cache = currentGpu._drawResourceCache;
  #|     const ensureBufferEntry = (slots, slotIndex, minSize, usage) => {
  #|       const requiredSize = Math.max(16, Number(minSize) | 0);
  #|       let entry = slots[slotIndex];
  #|       const currentSize = entry == null ? 0 : (Number(entry.size ?? 0) | 0);
  #|       if (entry == null || currentSize < requiredSize) {
  #|         if (entry != null && entry.buffer != null && typeof entry.buffer.destroy === "function") {
  #|           try { entry.buffer.destroy(); } catch (_) {}
  #|         }
  #|         entry = {
  #|           size: requiredSize,
  #|           buffer: currentDevice.createBuffer({ size: requiredSize, usage }),
  #|         };
  #|         slots[slotIndex] = entry;
  #|       }
  #|       return entry;
  #|     };
  #|     for (let drawIndex = 0; drawIndex < drawCommands.length; drawIndex += 1) {
  #|       const cmd = drawCommands[drawIndex];
  #|       if (cmd.vertexData == null || cmd.vertexData.length === 0) continue;
  #|       if (cmd.indices == null || cmd.indices.length === 0) continue;
  #|       const vbEntry = ensureBufferEntry(
  #|         cache.vertexBuffers,
  #|         drawIndex,
  #|         cmd.vertexData.byteLength,
  #|         GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
  #|       );
  #|       currentDevice.queue.writeBuffer(vbEntry.buffer, 0, cmd.vertexData);
  #|       const ibEntry = ensureBufferEntry(
  #|         cache.indexBuffers,
  #|         drawIndex,
  #|         cmd.indices.byteLength,
  #|         GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST,
  #|       );
  #|       currentDevice.queue.writeBuffer(ibEntry.buffer, 0, cmd.indices);
  #|       const ubEntry = ensureBufferEntry(
  #|         cache.uniformBuffers,
  #|         drawIndex,
  #|         16,
  #|         GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  #|       );
  #|       currentDevice.queue.writeBuffer(
  #|         ubEntry.buffer,
  #|         0,
  #|         new Float32Array([cmd.uniformR, cmd.uniformG, cmd.uniformB, cmd.uniformA]),
  #|       );
  #|       let uniformBG = cache.uniformBindGroups[drawIndex];
  #|       if (uniformBG == null || cache.uniformBindBuffers[drawIndex] !== ubEntry.buffer) {
  #|         uniformBG = currentDevice.createBindGroup({
  #|           layout: currentGpu._uniformBGL,
  #|           entries: [{ binding: 0, resource: { buffer: ubEntry.buffer } }],
  #|         });
  #|         cache.uniformBindGroups[drawIndex] = uniformBG;
  #|         cache.uniformBindBuffers[drawIndex] = ubEntry.buffer;
  #|       }
  #|       let texView = currentGpu._defaultTexView;
  #|       let texSampler = currentGpu._defaultSampler;
  #|       let resolvedImageId = 0;
  #|       let resolvedRevision = -1;
  #|       if (currentGpu.textures != null && cmd.srcImageId > 0) {
  #|         const texEntry = currentGpu.textures.get(cmd.srcImageId);
  #|         if (texEntry != null) {
  #|           texView = texEntry.view;
  #|           texSampler = texEntry.sampler;
  #|           resolvedImageId = cmd.srcImageId | 0;
  #|           resolvedRevision = Number.isFinite(texEntry.revision)
  #|             ? (texEntry.revision | 0)
  #|             : 0;
  #|         }
  #|       }
  #|       let texBG = cache.textureBindGroups[drawIndex];
  #|       if (
  #|         texBG == null ||
  #|         cache.textureBindImageIds[drawIndex] !== resolvedImageId ||
  #|         cache.textureBindRevisions[drawIndex] !== resolvedRevision
  #|       ) {
  #|         texBG = currentDevice.createBindGroup({
  #|           layout: currentGpu._texBGL,
  #|           entries: [{ binding: 0, resource: texView }, { binding: 1, resource: texSampler }],
  #|         });
  #|         cache.textureBindGroups[drawIndex] = texBG;
  #|         cache.textureBindImageIds[drawIndex] = resolvedImageId;
  #|         cache.textureBindRevisions[drawIndex] = resolvedRevision;
  #|       }
  #|       pass.setPipeline(currentGpu._pipeline);
  #|       pass.setBindGroup(0, uniformBG);
  #|       pass.setBindGroup(1, texBG);
  #|       pass.setVertexBuffer(0, vbEntry.buffer);
  #|       pass.setIndexBuffer(ibEntry.buffer, "uint32");
  #|       const instanceCount = Number.isFinite(cmd.instanceCount ?? cmd.instance_count)
  #|         ? Math.max(1, (cmd.instanceCount ?? cmd.instance_count) | 0)
  #|         : 1;
  #|       pass.drawIndexed(cmd.indices.length, instanceCount);
  #|     }
  #|     pass.end();
  #|     currentDevice.queue.submit([encoder.finish()]);
  #|     currentGpu.commands = [];
  #|     return true;
  #|   };
  #|   const scheduleVsync = !!state.vsyncEnabled && typeof globalThis.requestAnimationFrame === "function";
  #|   if (scheduleVsync) {
  #|     if (gpu.presentScheduled) return true;
  #|     gpu.presentScheduled = true;
  #|     const generation = gpu.startupGeneration ?? 0;
  #|     gpu.presentFrameHandle = globalThis.requestAnimationFrame(() => {
  #|       const current = globalThis.__kaguraWebRuntime;
  #|       if (current?.webgpu !== gpu || (gpu.startupGeneration ?? 0) !== generation) return;
  #|       gpu.presentFrameHandle = null;
  #|       if (current.webgpu != null) current.webgpu.presentScheduled = false;
  #|       try { presentNow(current); } catch (error) {
  #|         if (current.webgpu != null) current.webgpu.lastError = String(error);
  #|       }
  #|     });
  #|     return true;
  #|   }
  #|   try { return presentNow(state); } catch (error) { gpu.lastError = String(error); return false; }
  #| }

///|
extern "js" fn test_setup_present_state(
  use_webgpu : Bool,
  use_raf : Bool,
  vsync_enabled : Bool,
) -> Unit =
  #| (useWebGpu, useRaf, vsyncEnabled) => {
  #|   const root = globalThis;
  #|   if (!("__kaguraPresentTestOriginalRAF" in root)) {
  #|     root.__kaguraPresentTestOriginalRAF = root.requestAnimationFrame;
  #|   }
  #|   root.__kaguraPresentTestQueue = [];
  #|   if (useRaf) {
  #|     root.requestAnimationFrame = (callback) => {
  #|       root.__kaguraPresentTestQueue.push(callback);
  #|       return root.__kaguraPresentTestQueue.length;
  #|     };
  #|   } else if (root.__kaguraPresentTestOriginalRAF == null) {
  #|     root.requestAnimationFrame = undefined;
  #|   } else {
  #|     root.requestAnimationFrame = root.__kaguraPresentTestOriginalRAF;
  #|   }
  #|   if (typeof globalThis.GPUShaderStage === "undefined") {
  #|     globalThis.GPUShaderStage = { VERTEX: 1, FRAGMENT: 2, COMPUTE: 4 };
  #|   }
  #|   if (typeof globalThis.GPUBufferUsage === "undefined") {
  #|     globalThis.GPUBufferUsage = { MAP_READ: 1, MAP_WRITE: 2, COPY_SRC: 4, COPY_DST: 8, INDEX: 16, VERTEX: 32, UNIFORM: 64, STORAGE: 128, INDIRECT: 256, QUERY_RESOLVE: 512 };
  #|   }
  #|   if (typeof globalThis.GPUTextureUsage === "undefined") {
  #|     globalThis.GPUTextureUsage = { COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8, RENDER_ATTACHMENT: 16 };
  #|   }
  #|   const stats = {
  #|     submits: 0,
  #|     configures: 0,
  #|     clears: 0,
  #|     draws: 0,
  #|     bufferCreates: 0,
  #|     bufferDestroys: 0,
  #|     bindGroupCreates: 0,
  #|     textureDestroys: 0,
  #|     lastWebGpuShaderCode: "",
  #|   };
  #|   const webgpuContext = {
  #|     configure: () => { stats.configures += 1; },
  #|     getCurrentTexture: () => ({ createView: () => ({}) }),
  #|   };
  #|   const createMockBuffer = () => ({
  #|     destroy: () => { stats.bufferDestroys += 1; },
  #|   });
  #|   const createMockTexture = () => ({
  #|     createView: () => ({}),
  #|     destroy: () => { stats.textureDestroys += 1; },
  #|   });
  #|   const mockSampler = {};
  #|   const webgpuDevice = {
  #|     createCommandEncoder: () => ({
  #|       beginRenderPass: () => ({
  #|         setPipeline: () => {},
  #|         setBindGroup: () => {},
  #|         setVertexBuffer: () => {},
  #|         setIndexBuffer: () => {},
  #|         draw: () => { stats.draws += 1; },
  #|         drawIndexed: (count) => { stats.draws += 1; },
  #|         end: () => {},
  #|       }),
  #|       finish: () => ({}),
  #|     }),
  #|     createShaderModule: (descriptor) => {
  #|       stats.lastWebGpuShaderCode = descriptor == null ? "" : String(descriptor.code ?? "");
  #|       return {};
  #|     },
  #|     createRenderPipeline: () => ({ getBindGroupLayout: (i) => ({}) }),
  #|     createPipelineLayout: () => ({}),
  #|     createBuffer: () => { stats.bufferCreates += 1; return createMockBuffer(); },
  #|     createTexture: () => createMockTexture(),
  #|     createSampler: () => mockSampler,
  #|     createBindGroup: () => { stats.bindGroupCreates += 1; return {}; },
  #|     createBindGroupLayout: () => ({}),
  #|     queue: {
  #|       submit: () => { stats.submits += 1; },
  #|       writeBuffer: () => {},
  #|       writeTexture: () => {},
  #|     },
  #|   };
  #|   root.__kaguraPresentTestStats = stats;
  #|   root.__kaguraWebRuntime = {
  #|     canvas: null,
  #|     width: 320,
  #|     height: 240,
  #|     dpr: 1,
  #|     vsyncEnabled: !!vsyncEnabled,
  #|     webgpu: {
  #|       context: useWebGpu ? webgpuContext : null,
  #|       device: useWebGpu ? webgpuDevice : null,
  #|       format: "bgra8unorm",
  #|       pending: null,
  #|       _pipeline: null,
  #|       _pipelineFormat: "",
  #|       _configuredFormat: "",
  #|       presentScheduled: false,
  #|       clear: [0, 0, 0, 1],
  #|       commands: [],
  #|       textures: null,
  #|       lastError: "",
  #|     },
  #|   };
  #| }

///|
extern "js" fn test_drain_present_raf() -> Int32 =
  #| () => {
  #|   const root = globalThis;
  #|   const queue = root.__kaguraPresentTestQueue;
  #|   if (!Array.isArray(queue)) return 0;
  #|   let drained = 0;
  #|   while (queue.length > 0) {
  #|     const callback = queue.shift();
  #|     if (typeof callback === "function") {
  #|       callback(0);
  #|       drained += 1;
  #|     }
  #|   }
  #|   return drained;
  #| }

///|
extern "js" fn test_present_raf_queue_length() -> Int32 =
  #| () => {
  #|   const queue = globalThis.__kaguraPresentTestQueue;
  #|   if (!Array.isArray(queue)) return 0;
  #|   return queue.length | 0;
  #| }

///|
extern "js" fn test_present_submit_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.submits ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_configure_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.configures ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_clear_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.clears ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_draw_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.draws ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_buffer_create_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.bufferCreates ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_buffer_destroy_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.bufferDestroys ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_bind_group_create_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.bindGroupCreates ?? 0) | 0;
  #| }

///|
extern "js" fn test_present_texture_destroy_count() -> Int32 =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return 0;
  #|   return Number(stats.textureDestroys ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_webgpu_shader_source() -> String =
  #| () => {
  #|   const stats = globalThis.__kaguraPresentTestStats;
  #|   if (stats == null) return "";
  #|   return String(stats.lastWebGpuShaderCode ?? "");
  #| }

///|
extern "js" fn test_last_pipeline_id(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastPipelineId ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_uniform_hash(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastUniformHash ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_blend_mode(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 1;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 1;
  #|   return Number(target.lastBlendMode ?? 1) | 0;
  #| }

///|
extern "js" fn test_last_dst_image_id(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastDstImageId ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_shader_id(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastShaderId ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_index_offset(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastIndexOffset ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_region_count(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastRegionCount ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_total_index_count(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastTotalIndexCount ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_vertex_float_count(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastVertexFloatCount ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_index_count(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastIndexCount ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_src_image_count(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastSrcImageCount ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_uniform_dword_count(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastUniformDwordCount ?? 0) | 0;
  #| }

///|
extern "js" fn test_last_payload_has_triangle(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return target.lastPayloadHasTriangle ? 1 : 0;
  #| }

///|
extern "js" fn test_last_payload_ax(use_webgpu : Bool) -> Double =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastPayloadAx ?? 0);
  #| }

///|
extern "js" fn test_last_payload_uniform_r(use_webgpu : Bool) -> Double =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 1;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 1;
  #|   return Number(target.lastPayloadUniformR ?? 1);
  #| }

///|
extern "js" fn test_last_payload_texture_seed(use_webgpu : Bool) -> Int32 =
  #| (useWebGpu) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   const target = useWebGpu ? state.webgpu : state.webgl2;
  #|   if (target == null) return 0;
  #|   return Number(target.lastPayloadTextureSeed ?? 0) | 0;
  #| }

///|
extern "js" fn test_set_input_state(
  cursor_x : Double,
  cursor_y : Double,
  wheel_x : Double,
  wheel_y : Double,
  key0 : Int32,
  key1 : Int32,
  key_count : Int32,
) -> Unit =
  #| (cursorX, cursorY, wheelX, wheelY, key0, key1, keyCount) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState("#app");
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   state.cursorX = Number(cursorX) || 0;
  #|   state.cursorY = Number(cursorY) || 0;
  #|   state.wheelX = Number(wheelX) || 0;
  #|   state.wheelY = Number(wheelY) || 0;
  #|   const count = Number(keyCount) | 0;
  #|   const keys = [];
  #|   if (count > 0) keys.push(Number(key0) | 0);
  #|   if (count > 1) keys.push(Number(key1) | 0);
  #|   state.pressedKeys = keys;
  #|   state.pressedMouseButtons = [];
  #|   state.touches = [];
  #|   state.testGamepads = [];
  #| }

///|
extern "js" fn test_set_extended_input_state(
  cursor_x : Double,
  cursor_y : Double,
  wheel_x : Double,
  wheel_y : Double,
  key0 : Int32,
  key1 : Int32,
  key_count : Int32,
  mouse_button0 : Int32,
  mouse_button_count : Int32,
  _touch_count : Int32,
  touch0_id : Int32,
  touch0_x : Double,
  touch0_y : Double,
  gamepad_count : Int32,
  gamepad0_id : Int32,
  gamepad0_axis_count : Int32,
  gamepad0_axis0 : Double,
  gamepad0_axis1 : Double,
  gamepad0_button_count : Int32,
  gamepad0_button0 : Int32,
  gamepad0_button1 : Int32,
) -> Unit =
  #| (
  #|   cursorX,
  #|   cursorY,
  #|   wheelX,
  #|   wheelY,
  #|   key0,
  #|   key1,
  #|   keyCount,
  #|   mouseButton0,
  #|   mouseButtonCount,
  #|   _touchCount,
  #|   touch0Id,
  #|   touch0X,
  #|   touch0Y,
  #|   gamepadCount,
  #|   gamepad0Id,
  #|   gamepad0AxisCount,
  #|   gamepad0Axis0,
  #|   gamepad0Axis1,
  #|   gamepad0ButtonCount,
  #|   gamepad0Button0,
  #|   gamepad0Button1
  #| ) => {
  #|   const root = globalThis;
  #|   if (typeof root.__kaguraEnsureWindowState === "function") {
  #|     root.__kaguraEnsureWindowState("#app");
  #|   }
  #|   const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|   state.cursorX = Number(cursorX) || 0;
  #|   state.cursorY = Number(cursorY) || 0;
  #|   state.wheelX = Number(wheelX) || 0;
  #|   state.wheelY = Number(wheelY) || 0;
  #|   const count = Number(keyCount) | 0;
  #|   const keys = [];
  #|   if (count > 0) keys.push(Number(key0) | 0);
  #|   if (count > 1) keys.push(Number(key1) | 0);
  #|   state.pressedKeys = keys;
  #|   const mouseCount = Number(mouseButtonCount) | 0;
  #|   const mouseButtons = [];
  #|   if (mouseCount > 0) mouseButtons.push(Number(mouseButton0) | 0);
  #|   state.pressedMouseButtons = mouseButtons;
  #|   state.touches = [{
  #|     id: Number(touch0Id) | 0,
  #|     x: Number(touch0X) || 0,
  #|     y: Number(touch0Y) || 0,
  #|   }];
  #|   const gpCount = Number(gamepadCount) | 0;
  #|   if (gpCount > 0) {
  #|     const axes = [];
  #|     const axisCount = Number(gamepad0AxisCount) | 0;
  #|     if (axisCount > 0) axes.push(Number(gamepad0Axis0) || 0);
  #|     if (axisCount > 1) axes.push(Number(gamepad0Axis1) || 0);
  #|     const pressedButtons = [];
  #|     const buttonCount = Number(gamepad0ButtonCount) | 0;
  #|     if (buttonCount > 0) pressedButtons.push(Number(gamepad0Button0) | 0);
  #|     if (buttonCount > 1) pressedButtons.push(Number(gamepad0Button1) | 0);
  #|     state.testGamepads = [{ id: Number(gamepad0Id) | 0, axes, pressedButtons }];
  #|   } else {
  #|     state.testGamepads = [];
  #|   }
  #| }

///|
extern "js" fn test_reset_gamepad_state() -> Unit =
  #| () => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   state.testGamepads = [];
  #| }

///|
extern "js" fn test_teardown_present_state() -> Unit =
  #| () => {
  #|   const root = globalThis;
  #|   if ("__kaguraPresentTestOriginalRAF" in root) {
  #|     const original = root.__kaguraPresentTestOriginalRAF;
  #|     if (original == null) {
  #|       root.requestAnimationFrame = undefined;
  #|     } else {
  #|       root.requestAnimationFrame = original;
  #|     }
  #|   }
  #|   delete root.__kaguraPresentTestQueue;
  #|   delete root.__kaguraPresentTestStats;
  #|   delete root.__kaguraWebRuntime;
  #| }

///|
fn new_test_payload_draw_command() -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    @gfx.new_image_handle(101, 64, 64),
    @gfx.new_shader_handle(201, "shader"),
    [@gfx.new_dst_region(0, 0, 32, 32, 3)],
    4,
    7,
    11,
    @gfx.BlendMode::from_int(2),
    [-0.8, 0.7, 0.0, 0.0, -0.2, -0.6, 1.0, 0.0, 0.9, -0.3, 1.0, 1.0],
    [0, 1, 2],
    [5],
    [51, 102, 229, 255],
  )
}

///|
test "js_webgpu_present schedules once when vsync is enabled" {
  test_setup_present_state(true, true, true)
  let first = js_webgpu_present()
  assert_true(first)
  assert_eq(test_present_raf_queue_length(), 1)
  assert_eq(test_present_submit_count(), 0)

  let second = js_webgpu_present()
  assert_true(second)
  assert_eq(test_present_raf_queue_length(), 1)
  assert_eq(test_present_submit_count(), 0)

  assert_eq(test_drain_present_raf(), 1)
  assert_eq(test_present_submit_count(), 1)
  test_teardown_present_state()
}

///|
test "js_webgpu_present is immediate when vsync is disabled" {
  test_setup_present_state(true, true, false)
  let presented = js_webgpu_present()
  assert_true(presented)
  assert_eq(test_present_raf_queue_length(), 0)
  assert_eq(test_present_submit_count(), 1)
  test_teardown_present_state()
}

///|
test "js_webgpu_present emits draw calls using new draw FFI" {
  test_setup_present_state(true, false, false)
  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.8, 0.7, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.2, -0.6, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.9, -0.3, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  let presented = js_webgpu_present()
  assert_true(presented)
  assert_eq(test_present_draw_count(), 1)
  assert_eq(test_present_submit_count(), 1)
  test_teardown_present_state()
}

///|
test "js_webgpu_present renders multiple queued draw commands" {
  test_setup_present_state(true, false, false)
  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.8, 0.7, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.2, -0.6, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.9, -0.3, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  js_gfx_draw_begin(3, 3, 0, 0, 255, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.6, 0.5, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.1, -0.7, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.7, -0.2, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  let presented = js_webgpu_present()
  assert_true(presented)
  assert_eq(test_present_draw_count(), 2)
  assert_eq(test_present_submit_count(), 1)
  test_teardown_present_state()
}

///|
test "js_webgpu_present does not reconfigure context every frame" {
  test_setup_present_state(true, false, false)

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)
  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.8, 0.7, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.2, -0.6, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.9, -0.3, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  assert_true(js_webgpu_present())
  let configure_count = test_present_configure_count()
  assert_eq(configure_count, 1)

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)
  js_gfx_draw_begin(3, 3, 0, 0, 255, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.6, 0.5, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.1, -0.7, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.7, -0.2, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  assert_true(js_webgpu_present())
  assert_eq(test_present_configure_count(), configure_count)

  test_teardown_present_state()
}

///|
test "js_webgpu_present reuses draw buffers and bind groups across frames" {
  test_setup_present_state(true, false, false)

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.8, 0.7, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.2, -0.6, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.9, -0.3, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  let first_presented = js_webgpu_present()
  assert_true(first_presented)
  let first_buffer_creates = test_present_buffer_create_count()
  let first_bind_group_creates = test_present_bind_group_create_count()
  assert_true(first_buffer_creates >= 3)
  assert_true(first_bind_group_creates >= 2)

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)

  js_gfx_draw_begin(3, 3, 0, 0, 255, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.6, 0.5, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.1, -0.7, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.7, -0.2, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  let second_presented = js_webgpu_present()
  assert_true(second_presented)
  assert_eq(test_present_buffer_create_count(), first_buffer_creates)
  assert_eq(test_present_bind_group_create_count(), first_bind_group_creates)

  test_teardown_present_state()
}

///|
test "uninstall releases cached webgpu buffers and textures" {
  test_setup_present_state(true, false, false)

  install("#app")

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0)
  js_gfx_draw_vertex(0, -0.8, 0.7, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.2, -0.6, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.9, -0.3, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  let presented = js_webgpu_present()
  assert_true(presented)

  assert_eq(test_present_buffer_destroy_count(), 0)
  assert_eq(test_present_texture_destroy_count(), 0)

  uninstall()

  assert_true(test_present_buffer_destroy_count() > 0)
  assert_true(test_present_texture_destroy_count() > 0)

  test_teardown_present_state()
}

///|
test "uninstall invalidates an already queued GPU submission" {
  test_setup_present_state(true, true, true)
  install("#app")
  js_webgpu_begin(0.0, 0.0, 0.0, 1.0)
  assert_true(js_webgpu_present())
  assert_eq(test_present_raf_queue_length(), 1)
  uninstall()
  let _ = test_drain_present_raf()
  assert_eq(test_present_submit_count(), 0)
  assert_eq(test_present_buffer_create_count(), 0)
  test_teardown_present_state()
}

///|
test "bridge_web_gfx_on_draw emits draw commands via new FFI" {
  test_setup_present_state(true, false, false)
  js_ensure_window_state("#app")
  install("#app")
  let surface = @gfx.create_webgpu_surface_token(1, 320, 240, 1.0)
  let driver : &@gfx.GraphicsDriver = @gfx.create_webgpu_graphics(
    surface,
    @gfx.default_graphics_backend_options(),
  )
  driver.initialize()
  let command = new_test_payload_draw_command()
  driver.draw_triangles(command)
  let presented = js_webgpu_present()
  assert_true(presented)
  assert_eq(test_present_submit_count(), 1)
  uninstall()
  test_teardown_present_state()
}

///|
test "bridge_web_capture_input reads js input state and consumes wheel" {
  js_ensure_window_state("#app")
  test_set_input_state(12.5, 34.25, -1.0, 2.5, 65, 68, 2)

  let input = bridge_web_capture_input(true, 1)
  assert_eq(input.cursor_x.to_int(), 12)
  assert_eq(input.cursor_y.to_int(), 34)
  assert_eq(input.wheel_x.to_int(), -1)
  assert_eq(input.wheel_y.to_int(), 2)
  assert_eq(input.pressed_keys.length(), 2)
  assert_eq(input.pressed_keys[0], 65)
  assert_eq(input.pressed_keys[1], 68)

  let input2 = bridge_web_capture_input(true, 2)
  assert_eq(input2.wheel_x.to_int(), 0)
  assert_eq(input2.wheel_y.to_int(), 0)
  assert_eq(input2.pressed_keys.length(), 2)
  assert_eq(input2.pressed_mouse_buttons.length(), 0)
  assert_eq(input2.touches.length(), 0)
  assert_eq(input2.gamepads.length(), 0)
}

///|
test "bridge_web_capture_input returns empty snapshot when inactive" {
  test_set_input_state(20.0, 30.0, 1.0, 1.0, 90, 0, 1)
  let input = bridge_web_capture_input(false, 1)
  assert_eq(input.cursor_x.to_int(), 0)
  assert_eq(input.cursor_y.to_int(), 0)
  assert_eq(input.wheel_x.to_int(), 0)
  assert_eq(input.wheel_y.to_int(), 0)
  assert_eq(input.pressed_keys.length(), 0)
  assert_eq(input.pressed_mouse_buttons.length(), 0)
  assert_eq(input.touches.length(), 0)
  assert_eq(input.gamepads.length(), 0)
}

///|
test "bridge_web_capture_input reads mouse touch and gamepad state" {
  js_ensure_window_state("#app")
  test_set_extended_input_state(
    1.0, 2.0, 0.0, 0.0, 70, 71, 2, 1, 1, 0, 42, 88.0, 99.0, 1, 7, 2, 0.25, -0.5,
    2, 0, 3,
  )

  let input = bridge_web_capture_input(true, 5)
  assert_eq(input.pressed_keys.length(), 2)
  assert_eq(input.pressed_mouse_buttons.length(), 1)
  assert_eq(input.pressed_mouse_buttons[0], 1)
  assert_eq(input.touches.length(), 1)
  assert_eq(input.touches[0].id, 42)
  assert_eq(input.touches[0].x.to_int(), 88)
  assert_eq(input.touches[0].y.to_int(), 99)
  assert_eq(input.gamepads.length(), 1)
  assert_eq(input.gamepads[0].id, 7)
  assert_eq(input.gamepads[0].axes.length(), 2)
  assert_eq(input.gamepads[0].axes[0].to_int(), 0)
  assert_eq(input.gamepads[0].axes[1].to_int(), 0)
  assert_eq(input.gamepads[0].pressed_buttons.length(), 2)
  assert_eq(input.gamepads[0].pressed_buttons[0], 0)
  assert_eq(input.gamepads[0].pressed_buttons[1], 3)

  test_reset_gamepad_state()
}

///|
fn sync_surface_info(fallback_width : Int32, fallback_height : Int32) -> Bool {
  js_prepare_surface(web_canvas_selector.val, fallback_width, fallback_height)
}

///|
extern "js" fn js_set_presentation_viewport(
  width : Int32,
  height : Int32,
) -> Unit =
  #| (width, height) => globalThis.__kaguraPresentation?.setGameViewport?.(width, height)

///|
fn bridge_web_try_initialize(
  canvas_selector : String,
  options : @platform.WindowOptions,
) -> Bool {
  if !web_hooks_installed.val || canvas_selector != web_canvas_selector.val {
    false
  } else {
    js_ensure_window_state(canvas_selector)
    js_set_presentation_viewport(options.width, options.height)
    sync_surface_info(options.width, options.height)
  }
}

///|
fn bridge_web_poll(active : Bool) -> Unit {
  if active && web_hooks_installed.val {
    js_ensure_window_state(web_canvas_selector.val)
  }
}

///|
fn bridge_web_should_close() -> Bool {
  js_should_close_state()
}

///|
fn bridge_web_outside_size(width : Int32, height : Int32) -> @core.OutsideSize {
  let _ = sync_surface_info(width, height)
  @core.new_outside_size(
    js_surface_width(width).to_double(),
    js_surface_height(height).to_double(),
  )
}

///|
fn bridge_web_current_surface(
  _canvas_selector : String,
  options : @platform.WindowOptions,
) -> @gfx.SurfaceToken {
  let _ = sync_surface_info(options.width, options.height)
  let width = js_surface_width(options.width)
  let height = js_surface_height(options.height)
  let dpr = js_surface_dpr()
  let id = js_surface_id()
  @gfx.create_webgpu_surface_token(id, width, height, dpr)
}

///|
fn bridge_web_gfx_try_initialize(
  kind : @gfx.GraphicsBackendKind,
  width : Int32,
  height : Int32,
) -> Bool {
  match kind {
    @gfx.GraphicsBackendKind::WebGpu => {
      let webgpu_ready = js_try_initialize_webgpu(
        web_canvas_selector.val,
        width,
        height,
      )
      webgpu_ready
    }
    _ => false
  }
}

///|
fn bridge_web_gfx_on_begin(
  active : Bool,
  _kind : @gfx.GraphicsBackendKind,
  pass : @gfx.RenderPassDesc,
) -> Unit {
  if active {
    js_webgpu_begin(
      pass.clear_color.r,
      pass.clear_color.g,
      pass.clear_color.b,
      pass.clear_color.a,
    )
    // Upload dirty textures to GPU
    let dirty = gpu_texture_dirty.val
    for image_id in dirty {
      match source_image_cache_entry_at(image_id) {
        Some(entry) => {
          let w = entry.width
          let h = entry.height
          let px = entry.pixels_rgba8
          let pixel_count = w * h
          if px.length() >= pixel_count * 4 {
            js_gfx_upload_texture_begin(image_id, w, h)
            for i = 0; i < pixel_count; i = i + 1 {
              let base = i * 4
              js_gfx_upload_texture_pixel(
                i,
                px[base],
                px[base + 1],
                px[base + 2],
                px[base + 3],
              )
            }
            js_gfx_upload_texture_end()
          }
        }
        None => ()
      }
    }
    gpu_texture_dirty.val = []
  }
}

///|
fn bridge_web_gfx_on_end(
  active : Bool,
  _kind : @gfx.GraphicsBackendKind,
  present : Bool,
) -> Unit {
  if active && present {
    let _ = js_webgpu_present()
  }
}

///|
fn bridge_web_gfx_on_draw(
  active : Bool,
  _kind : @gfx.GraphicsBackendKind,
  command : @gfx.DrawTrianglesCommand,
) -> Unit {
  if active {
    if js_is_custom_shader(command.shader.source) {
      js_gfx_custom_draw_submit(
        command.shader.id,
        command.shader.source,
        geometry_key(command.vertex_data),
        geometry_key(command.indices),
        () => copy_vertices(command.vertex_data),
        previous => snapshot_indices(command.indices, previous),
        pack_ints(command.uniform_dwords),
        pack_ints(command.src_image_ids),
        command.dst.id,
        command.dst.width,
        command.dst.height,
        @gfx.BlendMode::to_int(command.blend),
        command.instance_count,
        command.vertex_stride_hint,
        command.index_offset,
        command.estimated_total_index_count(),
      )
    } else {
      // Default 2D pipeline path (backward compatible)
      let src_id = if command.src_image_ids.length() > 0 {
        command.src_image_ids[0]
      } else {
        0
      }
      let ur = if command.uniform_dwords.length() > 0 {
        command.uniform_dwords[0]
      } else {
        255
      }
      let ug = if command.uniform_dwords.length() > 1 {
        command.uniform_dwords[1]
      } else {
        255
      }
      let ub = if command.uniform_dwords.length() > 2 {
        command.uniform_dwords[2]
      } else {
        255
      }
      let ua = if command.uniform_dwords.length() > 3 {
        command.uniform_dwords[3]
      } else {
        255
      }
      let vc = command.vertex_data.length() / 4
      let ic = command.indices.length()
      js_gfx_draw_begin(
        vc,
        ic,
        src_id,
        ur,
        ug,
        ub,
        ua,
        command.dst.id,
        command.dst.width,
        command.dst.height,
      )
      for i = 0; i < vc; i = i + 1 {
        let base = i * 4
        js_gfx_draw_vertex(
          i,
          command.vertex_data[base],
          command.vertex_data[base + 1],
          command.vertex_data[base + 2],
          command.vertex_data[base + 3],
        )
      }
      for i = 0; i < ic; i = i + 1 {
        js_gfx_draw_index(i, command.indices[i])
      }
      js_gfx_draw_end()
    }
  }
}

///|
fn bridge_web_gfx_on_resize(
  active : Bool,
  _kind : @gfx.GraphicsBackendKind,
  width : Int32,
  height : Int32,
) -> Unit {
  if active {
    let _ = js_prepare_surface(web_canvas_selector.val, width, height)
    let _ = js_try_initialize_webgpu(web_canvas_selector.val, width, height)
  }
}

///|
fn bridge_web_capture_input(
  active : Bool,
  _tick : Int32,
) -> @core.InputSnapshot {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    let pressed_keys : Array[Int32] = []
    let key_count = js_input_pressed_key_count()
    for i in 0..<key_count {
      pressed_keys.push(js_input_pressed_key_at(i))
    }
    let pressed_mouse_buttons : Array[Int32] = []
    let mouse_button_count = js_input_pressed_mouse_button_count()
    for i in 0..<mouse_button_count {
      let button = js_input_pressed_mouse_button_at(i)
      if button >= 0 {
        pressed_mouse_buttons.push(button)
      }
    }

    let touches : Array[@core.TouchPoint] = []
    let touch_count = js_input_touch_count()
    for i in 0..<touch_count {
      touches.push(
        @core.new_touch_point(
          js_input_touch_id_at(i),
          js_input_touch_x_at(i),
          js_input_touch_y_at(i),
        ),
      )
    }

    let gamepads : Array[@core.GamepadSnapshot] = []
    let gamepad_count = js_input_gamepad_count()
    for i in 0..<gamepad_count {
      let axes : Array[Double] = []
      let axis_count = js_input_gamepad_axis_count(i)
      for j in 0..<axis_count {
        axes.push(js_input_gamepad_axis_at(i, j))
      }

      let pressed_buttons : Array[Int32] = []
      let button_count = js_input_gamepad_pressed_button_count(i)
      for j in 0..<button_count {
        let button_id = js_input_gamepad_pressed_button_at(i, j)
        if button_id >= 0 {
          pressed_buttons.push(button_id)
        }
      }

      gamepads.push(
        @core.new_gamepad_snapshot(
          js_input_gamepad_id_at(i),
          axes,
          pressed_buttons,
        ),
      )
    }

    let snapshot = @core.new_input_snapshot_full(
      js_input_cursor_x(),
      js_input_cursor_y(),
      js_input_wheel_x(),
      js_input_wheel_y(),
      pressed_keys,
      pressed_mouse_buttons,
      touches,
      gamepads,
    )
    js_clear_input_wheel()
    snapshot
  } else {
    @core.empty_input_snapshot()
  }
}

///|
fn bridge_web_set_fullscreen(
  _canvas_selector : String,
  active : Bool,
  enabled : Bool,
) -> Bool {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_set_fullscreen(web_canvas_selector.val, enabled)
  } else {
    enabled
  }
}

///|
fn bridge_web_is_fullscreen(
  _canvas_selector : String,
  active : Bool,
  current : Bool,
) -> Bool {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_is_fullscreen(web_canvas_selector.val, current)
  } else {
    current
  }
}

///|
fn bridge_web_set_cursor_mode(
  _canvas_selector : String,
  active : Bool,
  mode : @platform.CursorMode,
) -> @platform.CursorMode {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    @platform.cursor_mode_from_int(
      js_set_cursor_mode(
        web_canvas_selector.val,
        @platform.cursor_mode_to_int(mode),
      ),
    )
  } else {
    mode
  }
}

///|
fn bridge_web_cursor_mode(
  _canvas_selector : String,
  active : Bool,
  current : @platform.CursorMode,
) -> @platform.CursorMode {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    @platform.cursor_mode_from_int(
      js_cursor_mode(
        web_canvas_selector.val,
        @platform.cursor_mode_to_int(current),
      ),
    )
  } else {
    current
  }
}

///|
fn bridge_web_set_device_scale_factor(
  _canvas_selector : String,
  active : Bool,
  scale : Double,
) -> Double {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_set_device_scale_factor(scale)
  } else if scale <= 0.0 {
    1.0
  } else {
    scale
  }
}

///|
fn bridge_web_device_scale_factor(
  _canvas_selector : String,
  active : Bool,
  current : Double,
) -> Double {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_device_scale_factor(current)
  } else if current <= 0.0 {
    1.0
  } else {
    current
  }
}

///|
fn bridge_web_set_vsync_enabled(
  _canvas_selector : String,
  active : Bool,
  enabled : Bool,
) -> Bool {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_set_vsync_enabled(enabled)
  } else {
    enabled
  }
}

///|
fn bridge_web_is_vsync_enabled(
  _canvas_selector : String,
  active : Bool,
  current : Bool,
) -> Bool {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_is_vsync_enabled(current)
  } else {
    current
  }
}

///|
fn bridge_web_close_window(_canvas_selector : String, active : Bool) -> Unit {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_set_should_close(true)
  }
}

///|
fn bridge_web_request_attention(
  _canvas_selector : String,
  active : Bool,
) -> Unit {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    js_request_attention()
  }
}

// ---------------------------------------------------------------------------
// Font load bridge (JS)
// ---------------------------------------------------------------------------

///|
extern "js" fn js_load_font_data(name : String) -> Int32 =
  #| (name) => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime;
  #|   if (!state || !state.fonts || !state.fonts[name]) return -1;
  #|   const data = state.fonts[name];
  #|   if (!(data instanceof Uint8Array)) return -1;
  #|   state._fontLoadBuffer = data;
  #|   return data.length;
  #| }

///|
extern "js" fn js_load_font_data_byte(offset : Int32) -> Int32 =
  #| (offset) => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime;
  #|   if (!state || !state._fontLoadBuffer) return 0;
  #|   if (offset < 0 || offset >= state._fontLoadBuffer.length) return 0;
  #|   return state._fontLoadBuffer[offset];
  #| }

///|
fn bridge_load_font_data(name : String) -> Array[Int32]? {
  let size = js_load_font_data(name)
  if size <= 0 {
    return None
  }
  let data : Array[Int32] = Array::make(size, 0)
  for i in 0..<size {
    data[i] = js_load_font_data_byte(i)
  }
  Some(data)
}

// ---------------------------------------------------------------------------
// Audio Web Backend (JS) — ScriptProcessorNode + ring buffer
// ---------------------------------------------------------------------------

///|
extern "js" fn js_audio_try_initialize(
  sample_rate : Int32,
  channels : Int32,
) -> Bool =
  #| (sampleRate, channels) => {
  #|   try {
  #|     const root = globalThis;
  #|     const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|     if (state.audio && state.audio.ctx) return true;
  #|     const helper = root.__kaguraAudio;
  #|     if (!helper) return false;
  #|     const audio = helper.create(sampleRate, channels);
  #|     if (!audio) return false;
  #|     state.audio = audio;
  #|     return true;
  #|   } catch(e) { return false; }
  #| }

///|
extern "js" fn js_audio_write_frames(frames : Int32) -> Int32 =
  #| (frames) => {
  #|   const root = globalThis;
  #|   const a = root.__kaguraWebRuntime?.audio;
  #|   if (!a) return 0;
  #|   return frames;
  #| }

///|
extern "js" fn js_audio_write_sample(
  pos : Int32,
  channel : Int32,
  value : Double,
) -> Unit =
  #| (pos, channel, value) => {
  #|   const root = globalThis;
  #|   const a = root.__kaguraWebRuntime?.audio;
  #|   if (!a) return;
  #|   const idx = (pos % a.ringSize) * a.channels + channel;
  #|   a.ring[idx] = value;
  #| }

///|
extern "js" fn js_audio_advance_write(frames : Int32) -> Unit =
  #| (frames) => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (!a) return;
  #|   const helper = globalThis.__kaguraAudio;
  #|   if (helper) { helper.advance(a, frames); return; }
  #|   a.writePos = (a.writePos + frames) % a.ringSize;
  #| }

///|
extern "js" fn js_audio_get_write_pos() -> Int32 =
  #| () => {
  #|   const root = globalThis;
  #|   const a = root.__kaguraWebRuntime?.audio;
  #|   return a ? a.writePos : 0;
  #| }

///|
extern "js" fn js_audio_suspend() -> Unit =
  #| () => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (a?.ctx) a.ctx.suspend();
  #| }

///|
extern "js" fn js_audio_resume() -> Unit =
  #| () => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (a?.ctx) a.ctx.resume();
  #| }

///|
extern "js" fn js_audio_close() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const a = state?.audio;
  #|   if (a) {
  #|     const helper = globalThis.__kaguraAudio;
  #|     if (helper) { helper.close(a); } else {
  #|       if (a.workletNode) { a.workletNode.disconnect(); }
  #|       if (a.node) { a.node.disconnect(); }
  #|       if (a.ctx) { a.ctx.close(); }
  #|     }
  #|     state.audio = null;
  #|   }
  #| }

///|
extern "js" fn js_audio_output_latency() -> Double =
  #| () => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (a?.ctx) return a.ctx.outputLatency || 0;
  #|   return 0;
  #| }

///|
fn bridge_audio_try_initialize(format : @audio.AudioFormat) -> Bool {
  js_audio_try_initialize(format.sample_rate, format.channels)
}

///|
fn bridge_audio_write_frames(
  output : FixedArray[Float],
  frames : Int32,
) -> Int32 {
  let channels = 2
  let write_pos = js_audio_get_write_pos()
  for i in 0..<frames {
    for ch in 0..<channels {
      let idx = i * channels + ch
      let value = if idx < output.length() {
        output[idx].to_double()
      } else {
        0.0
      }
      js_audio_write_sample(write_pos + i, ch, value)
    }
  }
  js_audio_advance_write(frames)
  let _ = js_audio_write_frames(frames)
  frames
}

///|
fn bridge_audio_suspend() -> Unit {
  js_audio_suspend()
}

///|
fn bridge_audio_resume() -> Unit {
  js_audio_resume()
}

///|
fn bridge_audio_close() -> Unit {
  js_audio_close()
}

///|
pub fn install(canvas_selector : String) -> Unit {
  let already_installed = web_hooks_installed.val
  web_canvas_selector.val = canvas_selector
  web_hooks_installed.val = true
  if !already_installed {
    clear_source_image_cache()
    clear_synced_source_generations()
    clear_gpu_texture_dirty()
    js_release_webgpu_resources()
  }
  js_ensure_window_state(canvas_selector)
  js_set_should_close(false)
  let _ = js_set_vsync_enabled(true)
  @platform_web.install(
    @platform.new_web_canvas_hooks(
      bridge_web_try_initialize,
      bridge_web_poll,
      bridge_web_should_close,
      bridge_web_outside_size,
      bridge_web_current_surface,
      bridge_web_capture_input,
      bridge_web_set_fullscreen,
      bridge_web_is_fullscreen,
      bridge_web_set_cursor_mode,
      bridge_web_cursor_mode,
      bridge_web_set_device_scale_factor,
      bridge_web_device_scale_factor,
      bridge_web_set_vsync_enabled,
      bridge_web_is_vsync_enabled,
      bridge_web_close_window,
      bridge_web_request_attention,
      fn(_s, _a, _e) { () },
      fn(_s, _a) { false },
      fn(_s, _a, c) { c },
      fn(_s, _a, c) { c },
    ),
  )
  @gfx.set_web_graphics_hooks(
    @gfx.new_web_graphics_hooks(
      bridge_web_gfx_try_initialize, bridge_web_gfx_on_begin, bridge_web_gfx_on_end,
      bridge_web_gfx_on_draw, bridge_web_gfx_on_resize,
    ),
  )
  @text.set_font_load_hooks(@text.new_font_load_hooks(bridge_load_font_data))
  @audio.set_audio_output_hooks(
    @audio.new_audio_output_hooks_full(
      bridge_audio_try_initialize, bridge_audio_write_frames, bridge_audio_suspend,
      bridge_audio_resume, bridge_audio_close, js_audio_output_latency,
    ),
  )
}

///|
pub fn uninstall() -> Unit {
  web_hooks_installed.val = false
  clear_pointer_inputs()
  clear_source_image_cache()
  clear_synced_source_generations()
  clear_gpu_texture_dirty()
  js_ensure_window_state(web_canvas_selector.val)
  js_release_webgpu_resources()
  js_clear_gpu_error()
  js_set_should_close(false)
  @gfx.reset_web_graphics_hooks()
  @platform_web.uninstall()
  @text.reset_font_load_hooks()
  @audio.reset_audio_output_hooks()
}

///|
pub fn is_ready() -> Bool {
  web_hooks_installed.val
}

///|
pub fn shutdown() -> Unit {
  uninstall()
}

///|
pub fn register_source_image_palette(
  source_image_id : Int32,
  _palette : @atlas.ImagePalette2x2,
) -> Unit {
  if source_image_id < 0 {
    return
  }
  let mut width = 1
  let mut height = 1
  let mut pixels_rgba8 : Array[Int32] = []
  match source_image_cache_entry_at(source_image_id) {
    Some(entry) => {
      width = entry.width
      height = entry.height
      pixels_rgba8 = entry.pixels_rgba8
    }
    None => ()
  }
  set_source_image_cache_entry({
    image_id: source_image_id,
    width,
    height,
    pixels_rgba8,
  })
  drop_synced_source_generation(source_image_id)
}

///|
pub fn register_source_image_solid_color(
  source_image_id : Int32,
  color : @atlas.Rgba,
) -> Unit {
  register_source_image_palette(
    source_image_id,
    @atlas.new_solid_palette(color),
  )
}

///|
pub fn register_source_image_rgba8(
  source_image_id : Int32,
  width : Int32,
  height : Int32,
  rgba8_channels : Array[Int32],
) -> Unit {
  if source_image_id < 0 {
    return
  }
  let safe_width = normalized_size(width)
  let safe_height = normalized_size(height)
  let pixels_rgba8 = normalized_rgba8_channels(
    rgba8_channels, safe_width, safe_height,
  )
  if pixels_rgba8.length() == 0 {
    return
  }
  set_source_image_cache_entry({
    image_id: source_image_id,
    width: safe_width,
    height: safe_height,
    pixels_rgba8,
  })
  drop_synced_source_generation(source_image_id)
  mark_gpu_texture_dirty(source_image_id)
}

///|
pub fn patch_source_image_rgba8(
  source_image_id : Int32,
  width : Int32,
  height : Int32,
  dirty_x : Int32,
  dirty_y : Int32,
  dirty_width : Int32,
  dirty_height : Int32,
  rgba8_channels : Array[Int32],
) -> Bool {
  if source_image_id < 0 {
    return false
  }
  let safe_width = normalized_size(width)
  let safe_height = normalized_size(height)
  if !has_valid_rgba8_payload(rgba8_channels, safe_width, safe_height) {
    return false
  }
  match source_image_cache_entry_at(source_image_id) {
    Some(entry) =>
      if entry.width != safe_width ||
        entry.height != safe_height ||
        !has_valid_rgba8_payload(entry.pixels_rgba8, safe_width, safe_height) {
        false
      } else {
        let x0 = if dirty_x < 0 {
          0
        } else if dirty_x > safe_width {
          safe_width
        } else {
          dirty_x
        }
        let y0 = if dirty_y < 0 {
          0
        } else if dirty_y > safe_height {
          safe_height
        } else {
          dirty_y
        }
        let x1_raw = dirty_x + dirty_width
        let y1_raw = dirty_y + dirty_height
        let x1 = if x1_raw < 0 {
          0
        } else if x1_raw > safe_width {
          safe_width
        } else {
          x1_raw
        }
        let y1 = if y1_raw < 0 {
          0
        } else if y1_raw > safe_height {
          safe_height
        } else {
          y1_raw
        }
        if x1 <= x0 || y1 <= y0 {
          false
        } else {
          let next_pixels = entry.pixels_rgba8
          for y in y0..<y1 {
            for x in x0..<x1 {
              let base = (y * safe_width + x) * 4
              next_pixels[base] = clamp_u8_channel(rgba8_channels[base])
              next_pixels[base + 1] = clamp_u8_channel(rgba8_channels[base + 1])
              next_pixels[base + 2] = clamp_u8_channel(rgba8_channels[base + 2])
              next_pixels[base + 3] = clamp_u8_channel(rgba8_channels[base + 3])
            }
          }
          set_source_image_cache_entry({
            image_id: source_image_id,
            width: safe_width,
            height: safe_height,
            pixels_rgba8: next_pixels,
          })
          drop_synced_source_generation(source_image_id)
          mark_gpu_texture_dirty(source_image_id)
          true
        }
      }
    None => false
  }
}

///|
pub fn clear_source_image_palettes() -> Unit {
  clear_source_image_cache()
  clear_synced_source_generations()
}

///|
pub fn sync_source_image_palettes(
  bindings : Array[@atlas.ImagePaletteBinding],
) -> Int32 {
  let mut count = 0
  for binding in bindings {
    if binding.image_id >= 0 {
      register_source_image_palette(binding.image_id, binding.palette)
      count = count + 1
    }
  }
  count
}

///|
pub fn sync_source_image_palettes_from_repository(
  repository : @atlas.SimpleImageRepository,
) -> Int32 {
  sync_source_image_palettes(@atlas.list_image_palette_bindings(repository))
}

///|
pub fn sync_source_images(bindings : Array[@atlas.SourceImageBinding]) -> Int32 {
  let mut count = 0
  for binding in bindings {
    if binding.image_id < 0 {
      continue
    }
    let generation = normalized_source_generation(binding.generation)
    if synced_source_generation_at(binding.image_id) == generation {
      continue
    }
    let required_channels = expected_rgba8_channel_count(
      binding.width,
      binding.height,
    )
    if required_channels > 0 &&
      binding.pixels_rgba8.length() >= required_channels {
      let mut patched = false
      match binding.dirty_rect {
        Some(rect) => {
          let full_rect = rect.x <= 0 &&
            rect.y <= 0 &&
            rect.width >= normalized_size(binding.width) &&
            rect.height >= normalized_size(binding.height)
          if !full_rect {
            patched = patch_source_image_rgba8(
              binding.image_id,
              binding.width,
              binding.height,
              rect.x,
              rect.y,
              rect.width,
              rect.height,
              binding.pixels_rgba8,
            )
          }
        }
        None => ()
      }
      if !patched {
        register_source_image_rgba8(
          binding.image_id,
          binding.width,
          binding.height,
          binding.pixels_rgba8,
        )
      }
    } else {
      register_source_image_palette(binding.image_id, binding.palette)
    }
    set_synced_source_generation(binding.image_id, generation)
    count = count + 1
  }
  count
}

///|
pub fn sync_source_images_from_repository(
  repository : @atlas.SimpleImageRepository,
) -> Int32 {
  sync_source_images(@atlas.list_source_image_bindings(repository))
}

///|
pub fn sync_dirty_source_images_from_repository(
  repository : @atlas.SimpleImageRepository,
) -> Int32 {
  let count = sync_source_images(
    @atlas.list_dirty_source_image_bindings(repository),
  )
  let _ = @atlas.clear_source_image_dirty_flags(repository)
  count
}

///|
pub fn sync_dirty_atlas_pages_from_repository(
  repository : @atlas.SimpleAtlasImageRepository,
) -> Int32 {
  let count = sync_source_images(
    @atlas.list_dirty_atlas_page_bindings(repository),
  )
  let _ = @atlas.clear_dirty_atlas_page_flags(repository)
  count
}

///|
pub fn source_image_cache_count() -> Int32 {
  source_image_cache.val.length()
}

///|
pub fn source_image_generation(image_id : Int32) -> Int32 {
  synced_source_generation_at(image_id)
}

///|
pub fn source_image_width(image_id : Int32) -> Int32 {
  match source_image_cache_entry_at(image_id) {
    Some(entry) => entry.width
    None => 0
  }
}

///|
pub fn source_image_height(image_id : Int32) -> Int32 {
  match source_image_cache_entry_at(image_id) {
    Some(entry) => entry.height
    None => 0
  }
}

///|
pub fn source_image_pixel_channel(
  image_id : Int32,
  x : Int32,
  y : Int32,
  channel_index : Int32,
) -> Int32 {
  if channel_index < 0 || channel_index > 3 {
    return -1
  }
  match source_image_cache_entry_at(image_id) {
    Some(entry) =>
      if x < 0 || y < 0 || x >= entry.width || y >= entry.height {
        -1
      } else {
        let base = (y * entry.width + x) * 4
        let offset = base + channel_index
        if offset < 0 || offset >= entry.pixels_rgba8.length() {
          -1
        } else {
          entry.pixels_rgba8[offset]
        }
      }
    None => -1
  }
}

///|
extern "js" fn js_request_animation_frame(f : () -> Unit) -> Unit =
  #| (f) => { requestAnimationFrame(f); }

///|
pub fn request_animation_frame(f : () -> Unit) -> Unit {
  js_request_animation_frame(f)
}

///|
fn init {
  @host_services.install()
  @engine.set_lifecycle_hooks(
    {
      on_start: fn(canvas, _title) { install(canvas) },
      on_stop: fn() { shutdown() },
    },
    readiness=web_startup_readiness,
  )
}

///|
extern "js" fn js_startup_status() -> String =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const gpu = state?.webgpu;
  #|   if (gpu?.lastError) return gpu.lastError;
  #|   if (gpu?.device) return "ready";
  #|   if (gpu?.pending) return "pending";
  #|   if (!state?.canvas) return "Canvas is unavailable";
  #|   return "WebGPU is unavailable";
  #| }

///|
fn web_startup_readiness() -> @engine.StartupReadiness {
  match js_startup_status() {
    "ready" => @engine.Ready
    "pending" => @engine.Pending
    message => @engine.Unavailable(message)
  }
}

///|
extern "js" fn js_clear_gpu_error() -> Unit =
  #| () => { const gpu = globalThis.__kaguraWebRuntime?.webgpu; if (gpu) gpu.lastError = ""; }
