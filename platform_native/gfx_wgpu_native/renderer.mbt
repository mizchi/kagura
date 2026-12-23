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
  #|// An sRGB surface encodes what it is given; decoding first cancels that.
  #|@fragment fn fs_main_srgb(in: VsOut) -> @location(0) vec4f {
  #|  let c = textureSample(tex, tex_sampler, in.uv) * in.color;
  #|  let low = c.rgb / 12.92;
  #|  let high = pow((max(c.rgb, vec3f(0.0)) + 0.055) / 1.055, vec3f(2.4));
  #|  return vec4f(select(high, low, c.rgb <= vec3f(0.04045)), c.a);
  #|}

///|
/// The GPU copy of `image`.
priv struct Texture {
  image : Image
  texture : @wgpu.Texture
  bind_group : @wgpu.BindGroup
}

///|
fn Texture::release(self : Texture) -> Unit {
  self.bind_group.release()
  self.texture.release()
}

///|
priv struct GrowingBuffer {
  mut buffer : @wgpu.Buffer
  mut capacity : UInt64
  usage : UInt64
}

///|
/// The last frame, copied on the GPU. Nothing waits for it until it is read.
priv struct Readback {
  buffer : @wgpu.Buffer
  width : Int32
  height : Int32
  /// The copy is newer than `pixels`.
  mut pending : Bool
  /// Rows as the surface stores them, each padded to 256 bytes.
  mut pixels : Bytes?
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
  sampler : @wgpu.Sampler
  images : Images
  plan : DrawPlan
  pipelines : Map[Int32, @wgpu.RenderPipeline]
  textures : Map[Int32, Texture]
  /// Drawn for commands without an image and for images nobody registered.
  white : Texture
  vertices : GrowingBuffer
  indices : GrowingBuffer
  mut readback : Readback?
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
fn GrowingBuffer::write(
  self : GrowingBuffer,
  device : @wgpu.Device,
  queue : @wgpu.Queue,
  data : Bytes,
) -> Unit raise {
  let size = data.length().to_uint64()
  if size > self.capacity {
    let limit = device.limits_max_buffer_size_u64()
    guard size <= limit else {
      fail("the frame needs a buffer of \{size} bytes, the limit is \{limit}")
    }
    self.buffer.release()
    self.capacity = @cmp.minimum(size * 2UL, limit)
    self.buffer = device.create_buffer(
      size=self.capacity,
      usage=@wgpu.BufferUsage::from_u64(self.usage),
    )
  }
  queue.write_buffer(self.buffer, 0UL, data)
}

///|
/// `images` may already hold images; the caller keeps it to register more.
fn Renderer::new(
  window : @glfw.GLFWwindow,
  width : Int32,
  height : Int32,
  images : Images,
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
  let sampler = device.create_sampler_nearest_clamp()
  let texel : Image = {
    width: 1,
    height: 1,
    pixels: FixedArray::make(4, b'\xff'),
    generation: 1,
    dirty: Some({ x: 0, y: 0, width: 1, height: 1, }),
  }
  let white = create_texture(device, texture_layout, sampler, texel)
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
    sampler,
    images,
    plan: DrawPlan::new(),
    pipelines: Map([]),
    textures: Map([]),
    white,
    vertices: GrowingBuffer::new(device, @wgpu.BUFFER_USAGE_VERTEX),
    indices: GrowingBuffer::new(device, @wgpu.BUFFER_USAGE_INDEX),
    readback: None,
    readback_waits: 0,
  }
  renderer.resize(width, height)
  renderer
}

///|
/// Call it before the window is destroyed.
fn Renderer::release(self : Renderer) -> Unit {
  for _, texture in self.textures {
    texture.release()
  }
  for _, pipeline in self.pipelines {
    pipeline.release()
  }
  if self.readback is Some(readback) {
    readback.buffer.release()
  }
  self.white.release()
  self.vertices.buffer.release()
  self.indices.buffer.release()
  self.sampler.release()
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
  view.release()
  { image, texture, bind_group, }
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
fn Renderer::bind_group(self : Renderer, id : Int32) -> @wgpu.BindGroup raise {
  guard self.images.find(id) is Some(image) else {
    return self.white.bind_group
  }
  let texture = match self.textures.get(id) {
    Some(texture) if physical_equal(texture.image, image) => texture
    previous => {
      let limit = self.device.limits_max_texture_dimension_2d_u32()
      guard @cmp.maximum(image.width, image.height).reinterpret_as_uint() <=
        limit else {
        fail(
          "image \{id} is \{image.width}x\{image.height}, the limit is \{limit}",
        )
      }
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
        self.sampler,
        image,
      )
      self.textures[id] = texture
      texture
    }
  }
  texture.upload(self.queue)
  texture.bind_group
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
fn Renderer::pipeline(
  self : Renderer,
  blend : @gfx.BlendEquation,
) -> @wgpu.RenderPipeline raise {
  let key = blend_key(blend)
  if self.pipelines.get(key) is Some(pipeline) {
    return pipeline
  }
  let builder = @wgpu.RenderPipelineDescBuilder::new(
    self.shader,
    layout=self.layout,
  )
  builder.set_entry_points(
    "vs_main",
    if is_srgb(self.format) {
      "fs_main_srgb"
    } else {
      "fs_main"
    },
  )
  builder.set_color_target_format(self.format)
  builder.set_vertex_buffer_layout(32UL, @wgpu.VERTEX_STEP_MODE_VERTEX)
  builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 0UL, 0U)
  builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 8UL, 1U)
  builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X4, 16UL, 2U)
  builder.set_blend_components(
    blend_factor(blend.src_factor_rgb),
    blend_factor(blend.dst_factor_rgb),
    blend_operation(blend.op_rgb),
    blend_factor(blend.src_factor_alpha),
    blend_factor(blend.dst_factor_alpha),
    blend_operation(blend.op_alpha),
  )
  let pipeline = builder.create_pipeline(self.device)
  builder.free()
  self.pipelines[key] = pipeline
  pipeline
}

///|
fn srgb_to_linear(value : Double) -> Double {
  if value <= 0.04045 {
    value / 12.92
  } else {
    @math.pow((value + 0.055) / 1.055, 2.4)
  }
}

///|
/// Start a frame. Drop what was recorded and the pixels of the last frame.
fn Renderer::begin(self : Renderer) -> Unit {
  self.plan.clear()
  if self.readback is Some(readback) {
    readback.pending = false
    readback.pixels = None
  }
}

///|
/// Draw what was recorded since `begin` and show it. When it raises, nothing
/// is shown and there are no pixels to read.
fn Renderer::present(self : Renderer, clear : @gfx.Color) -> Unit raise {
  let plan = self.plan
  // Everything that can fail comes before the frame is acquired.
  self.release_unused_textures()
  if plan.index_count > 0 {
    self.vertices.write(self.device, self.queue, plan.vertices.to_bytes())
    self.indices.write(self.device, self.queue, plan.indices.to_bytes())
  }
  let draws = []
  for batch in plan.batches {
    draws.push(
      (batch, self.pipeline(batch.blend), self.bind_group(batch.image)),
    )
  }
  let texture = self.acquire()
  let view = texture.create_view()
  let encoder = self.device.create_command_encoder()
  let encode = if is_srgb(self.format) { srgb_to_linear } else { x => x }
  let pass = encoder.begin_render_pass_color_clear(
    view,
    Float::from_double(encode(clear.r)),
    Float::from_double(encode(clear.g)),
    Float::from_double(encode(clear.b)),
    Float::from_double(clear.a),
  )
  if draws.length() > 0 {
    pass.set_vertex_buffer(
      0U,
      self.vertices.buffer,
      0UL,
      plan.vertices.length().to_uint64(),
    )
    pass.set_index_buffer_u32(
      self.indices.buffer,
      0UL,
      plan.indices.length().to_uint64(),
    )
  }
  for draw in draws {
    let (batch, pipeline, bind_group) = draw
    pass.set_pipeline(pipeline)
    pass.set_bind_group0(bind_group)
    pass.draw_indexed(
      batch.count.reinterpret_as_uint(),
      1U,
      batch.first_index.reinterpret_as_uint(),
      0,
      0U,
    )
  }
  pass.end()
  pass.release()
  // A shown frame cannot be read any more, so copy it now.
  let readback = self.readback_target()
  encoder.copy_texture_to_buffer_rgba8(
    texture,
    readback.buffer,
    self.width.reinterpret_as_uint(),
    self.height.reinterpret_as_uint(),
  )
  let commands = encoder.finish()
  self.queue.submit_one(commands)
  commands.release()
  encoder.release()
  view.release()
  self.surface.present_or_raise()
  readback.pending = true
  texture.release()
}

///|
fn row_bytes(width : Int32) -> Int32 {
  (width * 4 + 255) / 256 * 256
}

///|
fn Renderer::readback_target(self : Renderer) -> Readback {
  match self.readback {
    Some(readback) if readback.width == self.width &&
      readback.height == self.height => readback
    previous => {
      if previous is Some(readback) {
        readback.buffer.release()
      }
      let readback : Readback = {
        buffer: self.device.create_buffer(
          size=(row_bytes(self.width) * self.height).to_uint64(),
          usage=@wgpu.BufferUsage::from_u64(
            @wgpu.BUFFER_USAGE_MAP_READ | @wgpu.BUFFER_USAGE_COPY_DST,
          ),
        ),
        width: self.width,
        height: self.height,
        pending: false,
        pixels: None,
      }
      self.readback = Some(readback)
      readback
    }
  }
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
  guard self.readback is Some(readback) else { return None }
  if readback.pending {
    readback.pending = false
    self.readback_waits += 1
    readback.pixels = Some(
      readback.buffer.readback_or_raise(
        self.instance,
        0UL,
        readback.buffer.size(),
      ),
    ) catch {
      _ => None
    }
  }
  guard readback.pixels is Some(pixels) else { return None }
  let left = @cmp.maximum(x, 0)
  let top = @cmp.maximum(y, 0)
  let right = @cmp.minimum(left + width, readback.width)
  let bottom = @cmp.minimum(top + height, readback.height)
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
      let base = row * row_bytes(readback.width) + column * 4
      result.push(pixels[base + red].to_int())
      result.push(pixels[base + 1].to_int())
      result.push(pixels[base + blue].to_int())
      result.push(pixels[base + 3].to_int())
    }
  }
  Some(result)
}
