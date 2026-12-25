///|
extern "C" fn window_display() -> @wgpu_c.OpaquePtr = "kagura_window_display"

///|
#borrow(window)
extern "C" fn window_pointer(window : @glfw.GLFWwindow) -> @wgpu_c.OpaquePtr = "kagura_window_pointer"

///|
#borrow(window)
extern "C" fn window_id(window : @glfw.GLFWwindow) -> UInt64 = "kagura_window_id"

///|
#borrow(window)
extern "C" fn window_is_missing(window : @glfw.GLFWwindow) -> Bool = "kagura_window_is_missing"

///|
let shader : String =
  #|struct VsOut {
  #|  @builtin(position) position: vec4f,
  #|  @location(0) uv: vec2f,
  #|  @location(1) color: vec4f,
  #|};
  #|@group(0) @binding(0) var tex_sampler: sampler;
  #|@group(0) @binding(1) var tex: texture_2d<f32>;
  #|@vertex fn vs_main(
  #|  @location(0) position: vec2f,
  #|  @location(1) uv: vec2f,
  #|  @location(2) color: vec4f,
  #|) -> VsOut {
  #|  return VsOut(vec4f(position, 0.0, 1.0), uv, color);
  #|}
  #|@fragment fn fs_main(in: VsOut) -> @location(0) vec4f {
  #|  return textureSample(tex, tex_sampler, in.uv) * in.color;
  #|}
  #|// One triangle that covers the frame, without vertices.
  #|@vertex fn vs_copy(@builtin(vertex_index) index: u32) -> VsOut {
  #|  let uv = vec2f(f32((index << 1u) & 2u), f32(index & 2u));
  #|  let position = vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
  #|  return VsOut(position, uv, vec4f(1.0));
  #|}
  #|// An sRGB surface encodes what it is given; decoding first cancels that.
  #|@fragment fn fs_copy_to_srgb(in: VsOut) -> @location(0) vec4f {
  #|  let c = textureSample(tex, tex_sampler, in.uv);
  #|  let low = c.rgb / 12.92;
  #|  let high = pow((max(c.rgb, vec3f(0.0)) + 0.055) / 1.055, vec3f(2.4));
  #|  return vec4f(select(high, low, c.rgb <= vec3f(0.04045)), c.a);
  #|}

///|
/// The GPU copy of `image`.
priv struct Texture {
  image : Image
  texture : @wgpu.Texture
  view : @wgpu.TextureView
  bind_group : @wgpu.BindGroup
}

///|
fn Texture::release(self : Texture) -> Unit {
  self.bind_group.release()
  self.view.release()
  self.texture.release()
}

///|
priv struct GrowingBuffer {
  mut buffer : @wgpu.Buffer
  mut capacity : UInt64
  usage : UInt64
}

///|
/// The last frame, copied on the GPU: a shown frame cannot be read any more.
priv struct LastFrame {
  width : Int32
  height : Int32
  texture : @wgpu.Texture
  view : @wgpu.TextureView
  /// To start a frame with it.
  bind_group : @wgpu.BindGroup
  /// It holds a frame.
  mut drawn : Bool
  /// That frame can be read. False once the next one begins.
  mut readable : Bool
  /// Rows as the surface stores them, each padded to 256 bytes. `None` until
  /// they are read.
  mut pixels : Bytes?
}

///|
fn LastFrame::release(self : LastFrame) -> Unit {
  self.bind_group.release()
  self.view.release()
  self.texture.release()
}

///|
/// How long the parts of the last frame took, in milliseconds. A display that
/// limits the frame rate shows up in `acquire` and `present` only, so the other
/// parts can be compared where vsync cannot be turned off.
pub(all) struct FrameTiming {
  /// From the start of the frame until it is presented: what the game does
  /// between its draws, and packing them.
  record : Double
  /// Uploads, and creating what the passes need.
  prepare : Double
  /// Waiting for a surface texture.
  acquire : Double
  /// Encoding and submitting.
  encode : Double
  present : Double
  /// When the frame was submitted, by `@services.now_ms`.
  submitted_at : Double
}

///|
priv struct Renderer {
  instance : @wgpu.Instance
  surface : @wgpu.Surface
  adapter : @wgpu.Adapter
  device : @wgpu.Device
  queue : @wgpu.Queue
  format : @wgpu.TextureFormat
  mut width : Int32
  mut height : Int32
  mut vsync : Bool
  shader : @wgpu.ShaderModule
  texture_layout : @wgpu.BindGroupLayout
  layout : @wgpu.PipelineLayout
  /// Keeps the pixels of images sharp.
  nearest : @wgpu.Sampler
  linear : @wgpu.Sampler
  images : Images
  plan : DrawPlan
  pipelines : Map[Int64, @wgpu.RenderPipeline]
  textures : Map[Int32, Texture]
  /// Drawn for commands without an image and for images nobody registered.
  white : Texture
  /// By image id. `SCREEN_ID` is the frame itself on an sRGB surface.
  targets : Map[Int32, Target]
  depths : Map[Int32, Depth]
  /// See `copy_to_surface`.
  mut copy_pipeline : @wgpu.RenderPipeline?
  vertices : GrowingBuffer
  mesh_vertices : GrowingBuffer
  uniforms : GrowingBuffer
  indices : GrowingBuffer
  mut frames : Int32
  mut began_at : Double
  mut timing : FrameTiming?
  /// What to release once the frame is submitted.
  replaced : Array[() -> Unit]
  mut last : LastFrame?
  /// How often a read had to wait for the GPU.
  mut readback_waits : Int32
}

///|
/// GLFW on Wayland has no X11 display, so that session is reported here
/// instead of failing later without a reason.
fn create_surface(
  instance : @wgpu.Instance,
  window : @glfw.GLFWwindow,
) -> @wgpu.Surface raise {
  if @wgpu.platform_is_macos() {
    return instance.create_surface_macos_ns_view(window_pointer(window))
  }
  let display = window_display()
  guard !@wgpu_c.opaque_ptr_is_null(display) else {
    fail("no native display: only X11, Windows and macOS are supported")
  }
  let surface = if @wgpu.platform_is_windows() {
    instance.create_surface_windows_hwnd(display, window_pointer(window))
  } else {
    instance.create_surface_xlib(display, window_id(window))
  }
  guard !@wgpu_c.surface_is_null(surface.raw_handle()) else {
    fail("wgpu could not create a surface for the window")
  }
  surface
}

///|
fn is_format(format : @wgpu.TextureFormat, values : Array[UInt32]) -> Bool {
  values.any(value => format == @wgpu.TextureFormat::from_u32(value))
}

///|
fn is_srgb(format : @wgpu.TextureFormat) -> Bool {
  is_format(format, [
    @wgpu.TEXTURE_FORMAT_BGRA8_UNORM_SRGB,
    @wgpu.TEXTURE_FORMAT_RGBA8_UNORM_SRGB,
  ])
}

///|
/// The first format that stores colors as they are, so blending matches the
/// CPU rasterizer and the browser. `srgb` asks for the fallback instead, to
/// test it where both exist.
fn choose_format(
  formats : Array[@wgpu.TextureFormat],
  srgb : Bool,
) -> @wgpu.TextureFormat raise {
  let stored_as_is = formats
    .iter()
    .find_first(format => {
      is_format(format, [
        @wgpu.TEXTURE_FORMAT_BGRA8_UNORM,
        @wgpu.TEXTURE_FORMAT_RGBA8_UNORM,
      ])
    })
  match (stored_as_is, formats.iter().find_first(is_srgb)) {
    (_, Some(format)) if srgb => format
    (Some(format), _) | (None, Some(format)) => format
    _ => fail("the surface has no 8-bit RGBA format")
  }
}

///|
fn GrowingBuffer::new(device : @wgpu.Device, usage : UInt64) -> GrowingBuffer {
  let usage = usage | @wgpu.BUFFER_USAGE_COPY_DST
  let capacity = 65536UL
  let buffer = device.create_buffer(
    size=capacity,
    usage=@wgpu.BufferUsage::from_u64(usage),
  )
  { buffer, capacity, usage, }
}

///|
/// The largest size a buffer can have.
fn check_buffer_size(
  device : @wgpu.Device,
  what : String,
  size : UInt64,
) -> UInt64 raise {
  let limit = device.limits_max_buffer_size_u64()
  guard size <= limit else {
    fail("\{what} needs a buffer of \{size} bytes, the limit is \{limit}")
  }
  limit
}

///|
fn GrowingBuffer::write(
  self : GrowingBuffer,
  device : @wgpu.Device,
  queue : @wgpu.Queue,
  data : Bytes,
  byte_length : Int32,
) -> Unit raise {
  let size = byte_length.to_uint64()
  if size > self.capacity {
    let limit = check_buffer_size(device, "the frame", size)
    self.buffer.release()
    self.capacity = @cmp.minimum(size * 2UL, limit)
    self.buffer = device.create_buffer(
      size=self.capacity,
      usage=@wgpu.BufferUsage::from_u64(self.usage),
    )
  }
  @wgpu_c.queue_write_buffer(
    queue.raw_handle(),
    self.buffer.raw_handle(),
    0UL,
    data,
    size,
  )
}

///|
/// `images` may already hold images; the caller keeps it to register more.
fn Renderer::new(
  window : @glfw.GLFWwindow,
  width : Int32,
  height : Int32,
  images : Images,
  static_geometry : StaticGeometry,
  srgb~ : Bool = false,
  vsync~ : Bool = true,
) -> Renderer raise {
  // wgpu_mbt drops validation errors unless this is on.
  @wgpu.set_uncaptured_error_stderr_enabled(true)
  let instance = @wgpu.Instance::create()
  let surface = create_surface(instance, window)
  let adapter = instance.request_adapter_sync_options_surface_u32(surface)
  let device = adapter.request_device_sync(instance)
  let queue = device.queue()
  let texture_layout = device.create_bind_group_layout_sampler_texture_2d()
  let nearest = device.create_sampler_nearest_clamp()
  let texel : Image = {
    width: 1,
    height: 1,
    pixels: FixedArray::make(4, b'\xff'),
    generation: 1,
    dirty: Some({ x: 0, y: 0, width: 1, height: 1, }),
  }
  let white = create_texture(device, texture_layout, nearest, texel)
  white.upload(queue)
  let renderer = {
    instance,
    surface,
    adapter,
    device,
    queue,
    format: choose_format(surface.capabilities_formats(adapter), srgb),
    width,
    height,
    vsync,
    shader: device.create_shader_module_wgsl(shader),
    texture_layout,
    layout: device.create_pipeline_layout_1(texture_layout),
    nearest,
    linear: device.create_sampler_linear_clamp(),
    images,
    plan: DrawPlan::new(static_geometry~),
    pipelines: Map([]),
    textures: Map([]),
    white,
    targets: Map([]),
    depths: Map([]),
    copy_pipeline: None,
    vertices: GrowingBuffer::new(device, @wgpu.BUFFER_USAGE_VERTEX),
    mesh_vertices: GrowingBuffer::new(device, @wgpu.BUFFER_USAGE_VERTEX),
    uniforms: GrowingBuffer::new(device, @wgpu.BUFFER_USAGE_UNIFORM),
    indices: GrowingBuffer::new(device, @wgpu.BUFFER_USAGE_INDEX),
    frames: 0,
    began_at: 0.0,
    timing: None,
    replaced: [],
    last: None,
    readback_waits: 0,
  }
  renderer.resize(width, height)
  renderer
}

///|
/// Call it before the window is destroyed.
fn Renderer::release(self : Renderer) -> Unit {
  self.release_replaced()
  self.plan.static_geometry.release_buffers()
  for _, target in self.targets {
    target.release()
  }
  for _, depth in self.depths {
    depth.release()
  }
  for _, programs in self.plan.programs.by_id {
    for program in programs {
      program.release()
    }
  }
  if self.copy_pipeline is Some(pipeline) {
    pipeline.release()
  }
  for _, texture in self.textures {
    texture.release()
  }
  for _, pipeline in self.pipelines {
    pipeline.release()
  }
  if self.last is Some(last) {
    last.release()
  }
  self.white.release()
  self.vertices.buffer.release()
  self.mesh_vertices.buffer.release()
  self.uniforms.buffer.release()
  self.indices.buffer.release()
  self.nearest.release()
  self.linear.release()
  self.layout.release()
  self.texture_layout.release()
  self.shader.release()
  self.queue.release()
  self.surface.release()
  self.device.release()
  self.adapter.release()
  self.instance.release()
}

///|
/// Match the surface to the framebuffer. Call it when the window changes size.
fn Renderer::resize(
  self : Renderer,
  width : Int32,
  height : Int32,
) -> Unit raise {
  self.width = @cmp.maximum(width, 1)
  self.height = @cmp.maximum(height, 1)
  let modes = self.surface.capabilities_present_modes(self.adapter)
  // Every surface has FIFO, which waits for the display.
  let mode = if self.vsync {
    @wgpu.PRESENT_MODE_FIFO
  } else if modes.contains(@wgpu.PRESENT_MODE_IMMEDIATE) {
    @wgpu.PRESENT_MODE_IMMEDIATE
  } else if modes.contains(@wgpu.PRESENT_MODE_MAILBOX) {
    @wgpu.PRESENT_MODE_MAILBOX
  } else {
    @wgpu.PRESENT_MODE_FIFO
  }
  self.surface.configure_u32_or_raise(
    self.adapter,
    self.device,
    self.width.reinterpret_as_uint(),
    self.height.reinterpret_as_uint(),
    @wgpu.TextureUsage::from_u64(
      @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @wgpu.TEXTURE_USAGE_COPY_SRC,
    ),
    self.format,
    mode,
    // wgpu_mbt only accepts modes the surface lists, so `Auto` is rejected.
    self.surface.capabilities_alpha_modes(self.adapter)[0],
  )
}

///|
fn Renderer::set_vsync(self : Renderer, enabled : Bool) -> Unit raise {
  if self.vsync != enabled {
    self.vsync = enabled
    self.resize(self.width, self.height)
  }
}

///|
/// The texture to draw into. A resize or a display change can invalidate the
/// surface between frames; configuring it again gives a usable one.
fn Renderer::acquire(self : Renderer) -> @wgpu.Texture raise {
  let current = self.surface.get_current_texture_or_raise() catch {
    _ => {
      self.resize(self.width, self.height)
      self.surface.get_current_texture_or_raise()
    }
  }
  let texture = current.take_texture_or_raise()
  current.release()
  texture
}

///|
fn create_texture(
  device : @wgpu.Device,
  layout : @wgpu.BindGroupLayout,
  sampler : @wgpu.Sampler,
  image : Image,
) -> Texture {
  let texture = device.create_texture_rgba8_2d_with_usage(
    image.width.reinterpret_as_uint(),
    image.height.reinterpret_as_uint(),
    @wgpu.TextureUsage::from_u64(
      @wgpu.TEXTURE_USAGE_TEXTURE_BINDING | @wgpu.TEXTURE_USAGE_COPY_DST,
    ),
  )
  let view = texture.create_view()
  let bind_group = device.create_bind_group_sampler_texture_2d(
    layout, sampler, view,
  )
  { image, texture, view, bind_group, }
}

///|
/// Send what changed in the image since the last upload.
fn Texture::upload(self : Texture, queue : @wgpu.Queue) -> Unit {
  guard self.image.dirty is Some(rect) else { return }
  self.image.dirty = None
  let row_bytes = rect.width * 4
  let data = Bytes::makei(row_bytes * rect.height, i => {
    let y = rect.y + i / row_bytes
    self.image.pixels[(y * self.image.width + rect.x) * 4 + i % row_bytes]
  })
  let width = rect.width.reinterpret_as_uint()
  let height = rect.height.reinterpret_as_uint()
  let destination = @wgpu_c.texel_copy_texture_info_new(
    self.texture.raw_handle(),
    0U,
    rect.x.reinterpret_as_uint(),
    rect.y.reinterpret_as_uint(),
    0U,
  )
  let layout = @wgpu_c.texel_copy_buffer_layout_new(
    0UL,
    row_bytes.reinterpret_as_uint(),
    height,
  )
  let extent = @wgpu_c.extent3d_new(width, height, 1U)
  queue.write_texture_ptr(destination, data, layout, extent)
  @wgpu_c.extent3d_free(extent)
  @wgpu_c.texel_copy_buffer_layout_free(layout)
  @wgpu_c.texel_copy_texture_info_free(destination)
}

///|
fn Renderer::check_texture_size(
  self : Renderer,
  what : String,
  width : Int32,
  height : Int32,
) -> Unit raise {
  let limit = self.device.limits_max_texture_dimension_2d_u32()
  guard @cmp.maximum(width, height).reinterpret_as_uint() <= limit else {
    fail("\{what} is \{width}x\{height}, the limit is \{limit}")
  }
}

///|
/// The up to date texture of a source image.
fn Renderer::texture(self : Renderer, id : Int32) -> Texture raise {
  guard self.images.find(id) is Some(image) else { return self.white }
  let texture = match self.textures.get(id) {
    Some(texture) if physical_equal(texture.image, image) => texture
    previous => {
      self.check_texture_size("image \{id}", image.width, image.height)
      if previous is Some(texture) {
        texture.release()
      }
      // The image may have been uploaded before to a texture that is gone.
      image.dirty = Some({
        x: 0,
        y: 0,
        width: image.width,
        height: image.height,
      })
      let texture = create_texture(
        self.device,
        self.texture_layout,
        if @services.is_image_smooth(id) {
          self.linear
        } else {
          self.nearest
        },
        image,
      )
      self.textures[id] = texture
      texture
    }
  }
  texture.upload(self.queue)
  texture
}

///|
/// What the 2D shader binds for an image. A render target wins over an image
/// with the same id.
fn Renderer::bind_group(self : Renderer, id : Int32) -> @wgpu.BindGroup raise {
  match self.targets.get(id) {
    Some(target) if id > 0 => target.bind_group
    _ => self.texture(id).bind_group
  }
}

///|
/// The same for other shaders, where id 0 also means no image.
fn Renderer::sampled(
  self : Renderer,
  id : Int32,
) -> (@wgpu.TextureView, @wgpu.Sampler) raise {
  if id <= 0 {
    return (self.white.view, self.linear)
  }
  match self.targets.get(id) {
    Some(target) => (target.view, self.linear)
    None => {
      let texture = self.texture(id)
      let sampler = if physical_equal(texture, self.white) ||
        @services.is_image_smooth(id) {
        self.linear
      } else {
        self.nearest
      }
      (texture.view, sampler)
    }
  }
}

///|
/// Free the textures of images that were cleared or replaced.
fn Renderer::release_unused_textures(self : Renderer) -> Unit {
  let unused = []
  for id, texture in self.textures {
    if !(self.images.find(id) is Some(image) &&
      physical_equal(image, texture.image)) {
      texture.release()
      unused.push(id)
    }
  }
  for id in unused {
    self.textures.remove(id)
  }
}

///|
fn blend_factor(factor : @gfx.BlendFactor) -> UInt32 {
  match factor {
    Zero => @wgpu.BLEND_FACTOR_ZERO
    One => @wgpu.BLEND_FACTOR_ONE
    SrcAlpha => @wgpu.BLEND_FACTOR_SRC_ALPHA
    OneMinusSrcAlpha => @wgpu.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA
    DstAlpha => @wgpu.BLEND_FACTOR_DST_ALPHA
    OneMinusDstAlpha => @wgpu.BLEND_FACTOR_ONE_MINUS_DST_ALPHA
    SrcColor => @wgpu.BLEND_FACTOR_SRC
    OneMinusSrcColor => @wgpu.BLEND_FACTOR_ONE_MINUS_SRC
    DstColor => @wgpu.BLEND_FACTOR_DST
    OneMinusDstColor => @wgpu.BLEND_FACTOR_ONE_MINUS_DST
  }
}

///|
fn blend_operation(operation : @gfx.BlendOperation) -> UInt32 {
  match operation {
    Add => @wgpu.BLEND_OPERATION_ADD
    Subtract => @wgpu.BLEND_OPERATION_SUBTRACT
    ReverseSubtract => @wgpu.BLEND_OPERATION_REVERSE_SUBTRACT
    Min => @wgpu.BLEND_OPERATION_MIN
    Max => @wgpu.BLEND_OPERATION_MAX
  }
}

///|
fn set_blend(
  builder : @wgpu.RenderPipelineDescBuilder,
  blend : @gfx.BlendEquation,
) -> Unit raise {
  builder.set_blend_components(
    blend_factor(blend.src_factor_rgb),
    blend_factor(blend.dst_factor_rgb),
    blend_operation(blend.op_rgb),
    blend_factor(blend.src_factor_alpha),
    blend_factor(blend.dst_factor_alpha),
    blend_operation(blend.op_alpha),
  )
}

///|
/// Pipelines depend on the blend state and on what they draw into. Uses the
/// lowest 27 bits.
fn pipeline_key(blend : @gfx.BlendEquation, output : Output) -> Int64 {
  let format = match output.format {
    Frame => 0
    Rgba8 => 1
    Rgba16Float => 2
  }
  let samples = if output.msaa { 1 } else { 0 }
  (blend_key(blend) | (format << 24) | (samples << 26)).to_int64()
}

///|
fn Renderer::pipeline(
  self : Renderer,
  blend : @gfx.BlendEquation,
  output : Output,
) -> @wgpu.RenderPipeline raise {
  let key = pipeline_key(blend, output)
  if self.pipelines.get(key) is Some(pipeline) {
    return pipeline
  }
  let builder = @wgpu.RenderPipelineDescBuilder::new(
    self.shader,
    layout=self.layout,
  )
  builder.set_entry_points("vs_main", "fs_main")
  builder.set_color_target_format(self.output_format(output))
  if output.msaa {
    builder.set_multisample(MSAA_SAMPLES)
  }
  builder.set_vertex_buffer_layout(32UL, @wgpu.VERTEX_STEP_MODE_VERTEX)
  builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 0UL, 0U)
  builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 8UL, 1U)
  builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X4, 16UL, 2U)
  set_blend(builder, blend)
  let pipeline = builder.create_pipeline(self.device)
  builder.free()
  self.pipelines[key] = pipeline
  pipeline
}

///|
/// Cover the surface with a texture of the same size: a finished frame on an
/// sRGB surface, or else the last frame to draw over.
fn Renderer::copy_to_surface(
  self : Renderer,
  encoder : @wgpu.CommandEncoder,
  source : @wgpu.BindGroup,
  surface : @wgpu.TextureView,
) -> Unit raise {
  let pipeline = match self.copy_pipeline {
    Some(pipeline) => pipeline
    None => {
      let builder = @wgpu.RenderPipelineDescBuilder::new(
        self.shader,
        layout=self.layout,
      )
      let fragment = if is_srgb(self.format) {
        "fs_copy_to_srgb"
      } else {
        "fs_main"
      }
      builder.set_entry_points("vs_copy", fragment)
      builder.set_color_target_format(self.format)
      let pipeline = builder.create_pipeline(self.device)
      builder.free()
      self.copy_pipeline = Some(pipeline)
      pipeline
    }
  }
  let pass = encoder.begin_render_pass_color(surface)
  pass.set_pipeline(pipeline)
  pass.set_bind_group0(source)
  pass.draw(3U, 1U, 0U, 0U)
  pass.end()
  pass.release()
}

///|
/// How often to look for meshes that games no longer use.
const SWEEP_FRAMES = 120

///|
/// Start a frame. Drop what was recorded and the pixels of the last frame.
fn Renderer::begin(self : Renderer) -> Unit {
  self.began_at = @services.now_ms()
  self.plan.clear()
  self.release_replaced()
  self.frames += 1
  if self.frames % SWEEP_FRAMES == 0 {
    self.plan.static_geometry.sweep()
  }
  if self.last is Some(last) {
    last.readable = false
    last.pixels = None
  }
}

///|
fn Renderer::release_replaced(self : Renderer) -> Unit {
  for release in self.replaced {
    release()
  }
  self.replaced.clear()
}

///|
/// A batch with everything it needs on the GPU.
priv struct Draw {
  batch : Batch
  pipeline : @wgpu.RenderPipeline
  bind_group : @wgpu.BindGroup
  vertices : BufferPart
  indices : BufferPart
}

///|
priv struct BufferPart {
  buffer : @wgpu.Buffer
  offset : UInt64
  size : UInt64
}

///|
/// Consecutive draws into the same target.
priv struct Pass {
  target : Int32
  width : Int32
  height : Int32
  /// `None` draws into the surface.
  into : Target?
  depth : @wgpu.TextureView?
  draws : Array[Draw]
}

///|
/// The key of the frame in `targets` and `depths`. Images have no such id.
const SCREEN_ID = -1

///|
/// Split the frame into passes and create what they need. The last command
/// draws into the frame, and so does every other one with the same target or
/// target 0. The rest draws into textures.
fn Renderer::prepare(self : Renderer) -> Array[Pass] raise {
  let plan = self.plan
  let passes : Array[Pass] = []
  if plan.batches.is_empty() {
    return passes
  }
  if plan.vertex_count > 0 {
    self.vertices.write(
      self.device,
      self.queue,
      float_bytes(plan.vertices.data),
      plan.vertices.byte_length(),
    )
  }
  if plan.mesh_vertices.length > 0 {
    self.mesh_vertices.write(
      self.device,
      self.queue,
      float_bytes(plan.mesh_vertices.data),
      plan.mesh_vertices.byte_length(),
    )
  }
  if plan.uniforms.length > 0 {
    self.uniforms.write(
      self.device,
      self.queue,
      int_bytes(plan.uniforms.data),
      plan.uniforms.byte_length(),
    )
  }
  if plan.index_count > 0 {
    self.indices.write(
      self.device,
      self.queue,
      int_bytes(plan.indices.data),
      plan.indices.byte_length(),
    )
  }
  // Only now, as writing can replace the buffers.
  let flat_vertices = {
    buffer: self.vertices.buffer,
    offset: 0UL,
    size: plan.vertices.byte_length().to_uint64(),
  }
  let recorded_indices = {
    buffer: self.indices.buffer,
    offset: 0UL,
    size: plan.indices.byte_length().to_uint64(),
  }
  for batch in plan.batches {
    let id = batch.target.id
    let offscreen = id != 0 && id != plan.screen
    let output = if offscreen { image_output(id) } else { screen_output }
    let target = if offscreen { id } else { SCREEN_ID }
    let with_depth = batch.source is Shaded(draw) && uses_depth(draw.stride)
    let pass = match passes.last() {
      Some(pass) if pass.target == target &&
        (pass.depth is Some(_)) == with_depth => pass
      _ => {
        let into = if offscreen {
          let { width, height, .. } = batch.target
          Some(self.target(id, width, height, output))
        } else {
          self.frame_target()
        }
        let (width, height) = match into {
          Some({ width, height, .. }) => (width, height)
          None => (self.width, self.height)
        }
        let depth = if with_depth {
          Some(self.depth(target, width, height, output).view)
        } else {
          None
        }
        let pass = { target, width, height, into, depth, draws: [], }
        passes.push(pass)
        pass
      }
    }
    match batch.source {
      Flat(image) =>
        pass.draws.push({
          batch,
          pipeline: self.pipeline(batch.blend, output),
          bind_group: self.bind_group(image),
          vertices: flat_vertices,
          indices: recorded_indices,
        })
      Shaded(draw) =>
        if self.program_pipeline(draw, batch.blend, output)
          is Some({ pipeline, layout, }) {
          let bind_group = self.program_bind_group(draw, layout)
          self.replaced.push(() => bind_group.release())
          let (vertices, indices) = match draw.geometry {
            Recorded(offset, size) =>
              (
                {
                  buffer: self.mesh_vertices.buffer,
                  offset: offset.to_uint64(),
                  size: size.to_uint64(),
                },
                recorded_indices,
              )
            Static(vertices, indices) => self.static_buffers(vertices, indices)
          }
          pass.draws.push({ batch, pipeline, bind_group, vertices, indices, })
        } else {
          plan.skipped += 1
        }
    }
  }
  passes
}

///|
/// The pixels of a pass whose centers are inside of a clip, as x, y, width and
/// height. `None` when there are none.
fn Pass::scissor(
  self : Pass,
  target : @gfx.ImageHandle,
  clip : @regions.Clip,
) -> (UInt32, UInt32, UInt32, UInt32)? {
  let left = @regions.scale_edge(clip.left, target.width, self.width)
  let top = @regions.scale_edge(clip.top, target.height, self.height)
  let right = @regions.scale_edge(clip.right, target.width, self.width)
  let bottom = @regions.scale_edge(clip.bottom, target.height, self.height)
  guard left < right && top < bottom else { return None }
  Some(
    (
      left.reinterpret_as_uint(),
      top.reinterpret_as_uint(),
      (right - left).reinterpret_as_uint(),
      (bottom - top).reinterpret_as_uint(),
    ),
  )
}

///|
/// `clear_color` and `clear_depth` clear the target before drawing.
fn encode(
  encoder : @wgpu.CommandEncoder,
  pass : Pass,
  surface : @wgpu.TextureView,
  clear : @gfx.Color,
  clear_color~ : Bool,
  clear_depth~ : Bool,
) -> Unit raise {
  let load_op = clear => {
    if clear {
      @wgpu.LOAD_OP_CLEAR
    } else {
      @wgpu.LOAD_OP_LOAD
    }
  }
  let (view, resolved) = match pass.into {
    None => (surface, None)
    Some({ samples: Some((_, samples)), view, .. }) => (samples, Some(view))
    Some({ view, .. }) => (view, None)
  }
  let builder = @wgpu.RenderPassDescBuilder::new(1U)
  builder.set_color_attachment(
    0U,
    view,
    load_op_u32=load_op(clear_color),
    clear_r_f32=Float::from_double(clear.r),
    clear_g_f32=Float::from_double(clear.g),
    clear_b_f32=Float::from_double(clear.b),
    clear_a_f32=Float::from_double(clear.a),
  )
  if resolved is Some(view) {
    builder.set_color_attachment_resolve_target(0U, view)
  }
  if pass.depth is Some(depth) {
    builder.set_depth_stencil_attachment(
      depth,
      depth_load_op_u32=load_op(clear_depth),
    )
  }
  let encoded = builder.begin(encoder)
  let mut clipped = false
  for draw in pass.draws {
    let { batch, pipeline, bind_group, vertices, indices, } = draw
    if batch.clip is Some(clip) {
      guard pass.scissor(batch.target, clip) is Some((x, y, width, height)) else {
        continue
      }
      encoded.set_scissor_rect(x, y, width, height)
      clipped = true
    } else if clipped {
      encoded.set_scissor_rect(
        0U,
        0U,
        pass.width.reinterpret_as_uint(),
        pass.height.reinterpret_as_uint(),
      )
      clipped = false
    }
    encoded.set_pipeline(pipeline)
    encoded.set_bind_group0(bind_group)
    encoded.set_vertex_buffer(
      0U,
      vertices.buffer,
      vertices.offset,
      vertices.size,
    )
    encoded.set_index_buffer_u32(indices.buffer, indices.offset, indices.size)
    let instances = match batch.source {
      Flat(_) => 1
      Shaded(draw) => draw.instances
    }
    encoded.draw_indexed(
      batch.count.reinterpret_as_uint(),
      instances.reinterpret_as_uint(),
      batch.first_index.reinterpret_as_uint(),
      0,
      0U,
    )
  }
  encoded.end()
  encoded.release()
}

///|
/// Draw what was recorded since `begin` and show it. Without `clear_enabled`,
/// targets keep the colors of the last frame, unless there are none of that
/// size; depth always starts anew. When it raises, nothing is shown and there
/// are no pixels to read.
fn Renderer::present(
  self : Renderer,
  clear : @gfx.Color,
  clear_enabled~ : Bool = true,
) -> Unit raise {
  let recorded = @services.now_ms()
  // Everything that can fail comes before the frame is acquired.
  self.release_unused_textures()
  let passes = self.prepare()
  if !passes.any(pass => pass.target == SCREEN_ID) {
    passes.push({
      target: SCREEN_ID,
      width: self.width,
      height: self.height,
      into: self.frame_target(),
      depth: None,
      draws: [],
    })
  }
  let last = self.last_frame()
  let prepared = @services.now_ms()
  let texture = self.acquire()
  let acquired = @services.now_ms()
  let view = texture.create_view()
  let encoder = self.device.create_command_encoder()
  let started = Set([])
  let started_depth = Set([])
  let frame = self.frame_target()
  if !clear_enabled && frame is None && last.drawn {
    self.copy_to_surface(encoder, last.bind_group, view)
    started.insert(SCREEN_ID)
  }
  for pass in passes {
    let keeps = !clear_enabled && pass.into is Some({ drawn: true, .. })
    encode(
      encoder,
      pass,
      view,
      clear,
      clear_color=!keeps && !started.contains(pass.target),
      clear_depth=!started_depth.contains(pass.target),
    )
    started.insert(pass.target)
    if pass.into is Some(target) {
      target.drawn = true
    }
    if pass.depth is Some(_) {
      started_depth.insert(pass.target)
    }
  }
  if frame is Some(frame) {
    self.copy_to_surface(encoder, frame.bind_group, view)
  }
  encoder.copy_texture_to_texture_rgba8(
    texture,
    last.texture,
    self.width.reinterpret_as_uint(),
    self.height.reinterpret_as_uint(),
  )
  let commands = encoder.finish()
  self.queue.submit_one(commands)
  commands.release()
  encoder.release()
  view.release()
  last.drawn = true
  let submitted = @services.now_ms()
  self.surface.present_or_raise()
  self.timing = Some({
    record: recorded - self.began_at,
    prepare: prepared - recorded,
    acquire: acquired - prepared,
    encode: submitted - acquired,
    present: @services.now_ms() - submitted,
    submitted_at: submitted,
  })
  last.readable = true
  texture.release()
  self.release_replaced()
}

///|
/// Where the frame is drawn when the surface cannot store it as it is.
fn Renderer::frame_target(self : Renderer) -> Target? raise {
  if is_srgb(self.format) {
    Some(self.target(SCREEN_ID, self.width, self.height, screen_output))
  } else {
    None
  }
}

///|
fn row_bytes(width : Int32) -> Int32 {
  (width * 4 + 255) / 256 * 256
}

///|
/// The copy of the last frame, or an empty one after a resize.
fn Renderer::last_frame(self : Renderer) -> LastFrame {
  if self.last is Some(last) &&
    last.width == self.width &&
    last.height == self.height {
    return last
  }
  if self.last is Some(last) {
    last.release()
  }
  let texture = self.create_target_texture(
    self.width,
    self.height,
    self.format,
    @wgpu.TEXTURE_USAGE_TEXTURE_BINDING |
    @wgpu.TEXTURE_USAGE_COPY_SRC |
    @wgpu.TEXTURE_USAGE_COPY_DST,
  )
  let view = texture.create_view()
  let last = {
    width: self.width,
    height: self.height,
    texture,
    view,
    bind_group: self.device.create_bind_group_sampler_texture_2d(
      self.texture_layout,
      self.nearest,
      view,
    ),
    drawn: false,
    readable: false,
    pixels: None,
  }
  self.last = Some(last)
  last
}

///|
/// Wait for the GPU to hand over the last frame.
fn Renderer::download(self : Renderer, last : LastFrame) -> Bytes raise {
  let buffer = self.device.create_buffer(
    size=(row_bytes(last.width) * last.height).to_uint64(),
    usage=@wgpu.BufferUsage::from_u64(
      @wgpu.BUFFER_USAGE_MAP_READ | @wgpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  defer buffer.release()
  let encoder = self.device.create_command_encoder()
  encoder.copy_texture_to_buffer_rgba8(
    last.texture,
    buffer,
    last.width.reinterpret_as_uint(),
    last.height.reinterpret_as_uint(),
  )
  let commands = encoder.finish()
  self.queue.submit_one(commands)
  commands.release()
  encoder.release()
  buffer.readback_or_raise(self.instance, 0UL, buffer.size())
}

///|
/// RGBA channels of a part of the last frame, clipped to it. `None` when no
/// frame was drawn or the part lies outside. The first read of a frame waits
/// for the GPU.
fn Renderer::read_pixels(
  self : Renderer,
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> Array[Int32]? {
  guard self.last is Some(last) else { return None }
  if last.readable {
    last.readable = false
    self.readback_waits += 1
    last.pixels = Some(self.download(last)) catch { _ => None }
  }
  guard last.pixels is Some(pixels) else { return None }
  let left = @cmp.maximum(x, 0)
  let top = @cmp.maximum(y, 0)
  let right = @cmp.minimum(left + width, last.width)
  let bottom = @cmp.minimum(top + height, last.height)
  guard left < right && top < bottom else { return None }
  let (red, blue) = if is_format(self.format, [
      @wgpu.TEXTURE_FORMAT_BGRA8_UNORM,
      @wgpu.TEXTURE_FORMAT_BGRA8_UNORM_SRGB,
    ]) {
    (2, 0)
  } else {
    (0, 2)
  }
  let result = Array(capacity=(right - left) * (bottom - top) * 4)
  for row in top..<bottom {
    for column in left..<right {
      let base = row * row_bytes(last.width) + column * 4
      result.push(pixels[base + red].to_int())
      result.push(pixels[base + 1].to_int())
      result.push(pixels[base + blue].to_int())
      result.push(pixels[base + 3].to_int())
    }
  }
  Some(result)
}
