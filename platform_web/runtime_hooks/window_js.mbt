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
  #|         // What went down since input was last read, also when it is up again.
  #|         const notePress = (current, list, code) => {
  #|           if (!Array.isArray(current[list])) current[list] = [];
  #|           if (!current[list].includes(code)) current[list].push(code);
  #|         };
  #|         const addPressedKey = (current, key) => {
  #|           if (key <= 0) return;
  #|           if (!Array.isArray(current.pressedKeys)) current.pressedKeys = [];
  #|           for (let i = 0; i < current.pressedKeys.length; i++) {
  #|             if ((Number(current.pressedKeys[i]) | 0) === key) return;
  #|           }
  #|           current.pressedKeys.push(key);
  #|           notePress(current, "keyPresses", key);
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
  #|         const addPressedMouseButton = (current, button, afterTouch) => {
  #|           if (button < 0) return;
  #|           if (!Array.isArray(current.pressedMouseButtons)) current.pressedMouseButtons = [];
  #|           for (let i = 0; i < current.pressedMouseButtons.length; i++) {
  #|             if ((Number(current.pressedMouseButtons[i]) | 0) === button) return;
  #|           }
  #|           current.pressedMouseButtons.push(button);
  #|           // After a tap the browser sends a click of its own. The touch was read.
  #|           if (!afterTouch) notePress(current, "mousePresses", button);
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
  #|         const touchPoints = (current, list) => {
  #|           const next = [];
  #|           if (list == null || typeof list.length !== "number") return next;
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
  #|           return next;
  #|         };
  #|         const syncTouches = (current, event) => {
  #|           if (current == null) return;
  #|           current.touches = touchPoints(current, event?.touches);
  #|           current.touchedAt = event.timeStamp;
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
  #|           const afterTouch = event.timeStamp - (current.touchedAt ?? -Infinity) < 1000;
  #|           addPressedMouseButton(current, normalizeMouseButton(event), afterTouch);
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
  #|           current.touchStarts = [...(current.touchStarts ?? []), ...touchPoints(current, event.changedTouches)];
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
  #|           const cancelled = touchPoints(current, event.changedTouches).map((touch) => touch.id);
  #|           current.touchStarts = (current.touchStarts ?? []).filter((touch) => !cancelled.includes(touch.id));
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
  #|             current.keyPresses = [];
  #|             current.mousePresses = [];
  #|             current.touchStarts = [];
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
