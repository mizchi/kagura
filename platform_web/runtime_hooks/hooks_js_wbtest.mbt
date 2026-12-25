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
  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0, 0, 3, no_clips)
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
  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0, 0, 3, no_clips)
  js_gfx_draw_vertex(0, -0.8, 0.7, 0.0, 0.0)
  js_gfx_draw_vertex(1, -0.2, -0.6, 1.0, 0.0)
  js_gfx_draw_vertex(2, 0.9, -0.3, 1.0, 1.0)
  js_gfx_draw_index(0, 0)
  js_gfx_draw_index(1, 1)
  js_gfx_draw_index(2, 2)
  js_gfx_draw_end()
  js_gfx_draw_begin(3, 3, 0, 0, 255, 0, 255, 0, 0, 0, 0, 3, no_clips)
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

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)
  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0, 0, 3, no_clips)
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

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)
  js_gfx_draw_begin(3, 3, 0, 0, 255, 0, 255, 0, 0, 0, 0, 3, no_clips)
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

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0, 0, 3, no_clips)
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

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)

  js_gfx_draw_begin(3, 3, 0, 0, 255, 0, 255, 0, 0, 0, 0, 3, no_clips)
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

  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)

  js_gfx_draw_begin(3, 3, 0, 255, 0, 0, 255, 0, 0, 0, 0, 3, no_clips)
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
  js_webgpu_begin(0.0, 0.0, 0.0, 1.0, true)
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
/// These tests run in Node, as `kagura play` does.
test "without a browser, load_source_image decodes before it returns" {
  let image = @atlas.image_spec_with_rgba8(1, 2, [
    255, 0, 0, 255, 0, 0, 255, 255,
  ])
  let results : Array[Bool] = []
  load_source_image(9101, @atlas.encode_png_image_spec(image), "image/png", done => {
    results.push(done)
  })
  load_source_image(9102, b"not a picture", "image/webp", done => {
    results.push(done)
  })
  assert_eq(results, [true, false])
}
