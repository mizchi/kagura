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
  clear_enabled : Bool,
) -> Unit =
  #| (r, g, b, a, clearEnabled) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   const gpu = state.webgpu;
  #|   if (gpu == null) return;
  #|   gpu.clear = [r, g, b, a];
  #|   gpu.clearEnabled = clearEnabled;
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
  first_index : Int32,
  drawn_count : Int32,
  clips : FixedArray[Int32],
) -> Unit =
  #| (vertexCount, indexCount, srcImageId, uniformR, uniformG, uniformB, uniformA, dstId, dstW, dstH, firstIndex, drawnCount, clips) => {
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
  #|     firstIndex,
  #|     indexCount: drawnCount,
  #|     clips,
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
  clips : FixedArray[Int32],
) -> Unit =
  #| (shaderId, shaderSource, vertexKey, indexKey, vertices, indices, uniforms, sources, dstId, dstW, dstH, blendMode, instanceCount, vertexStrideHint, firstIndex, indexCount, clips) => {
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
  #|     blendMode, instanceCount, vertexStrideHint, firstIndex, indexCount, clips,
  #|   };
  #|   if (gfx?.enqueueCustomDraw) gfx.enqueueCustomDraw(gpu, command);
  #|   else if (gfx?.submitCustomDraw) gfx.submitCustomDraw(gpu, shaderId, shaderSource, geometry.vertexData, geometry.indices,
  #|     uniforms, sources, dstId, dstW, dstH, blendMode, instanceCount, vertexStrideHint, firstIndex, indexCount, clips);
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
      pass.clear_enabled,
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
    let ranges = draw_ranges(command)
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
        ranges.first,
        ranges.count,
        ranges.clips,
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
        ranges.first,
        ranges.count,
        ranges.clips,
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
