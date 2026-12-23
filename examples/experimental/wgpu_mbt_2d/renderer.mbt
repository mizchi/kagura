///|
extern "C" fn window_display() -> @wgpu_c.OpaquePtr = "kagura_window_display"

///|
#borrow(window)
extern "C" fn window_pointer(window : @glfw.GLFWwindow) -> @wgpu_c.OpaquePtr = "kagura_window_pointer"

///|
#borrow(window)
extern "C" fn window_id(window : @glfw.GLFWwindow) -> UInt64 = "kagura_window_id"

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

///|
struct Renderer {
  instance : @wgpu.Instance
  surface : @wgpu.Surface
  adapter : @wgpu.Adapter
  device : @wgpu.Device
  queue : @wgpu.Queue
  format : @wgpu.TextureFormat
  mut width : Int32
  mut height : Int32
  shader : @wgpu.ShaderModule
  texture_layout : @wgpu.BindGroupLayout
  layout : @wgpu.PipelineLayout
  sampler : @wgpu.Sampler
  pipelines : Map[Int32, @wgpu.RenderPipeline]
  textures : Map[Int32, @wgpu.BindGroup]
  mut vertices : @wgpu.Buffer
  mut vertex_capacity : Int32
  mut indices : @wgpu.Buffer
  mut index_capacity : Int32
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
/// The first format that stores colors as they are, so blending matches the
/// CPU rasterizer and the browser.
fn choose_format(formats : Array[@wgpu.TextureFormat]) -> @wgpu.TextureFormat {
  let bgra = @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_BGRA8_UNORM)
  let rgba = @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_RGBA8_UNORM)
  for format in formats {
    if format == bgra || format == rgba {
      return format
    }
  }
  formats[0]
}

///|
fn create_buffer(
  device : @wgpu.Device,
  size : Int32,
  usage : UInt64,
) -> @wgpu.Buffer {
  device.create_buffer(
    size=size.to_uint64(),
    usage=@wgpu.BufferUsage::from_u64(usage | @wgpu.BUFFER_USAGE_COPY_DST),
  )
}

///|
fn Renderer::new(
  window : @glfw.GLFWwindow,
  width : Int32,
  height : Int32,
) -> Renderer raise {
  let instance = @wgpu.Instance::create()
  let surface = create_surface(instance, window)
  let adapter = instance.request_adapter_sync_options_surface_u32(surface)
  let device = adapter.request_device_sync(instance)
  let format = choose_format(surface.capabilities_formats(adapter))
  let texture_layout = device.create_bind_group_layout_sampler_texture_2d()
  let renderer = {
    instance,
    surface,
    adapter,
    device,
    queue: device.queue(),
    format,
    width,
    height,
    shader: device.create_shader_module_wgsl(shader),
    texture_layout,
    layout: device.create_pipeline_layout_1(texture_layout),
    sampler: device.create_sampler_nearest_clamp(),
    pipelines: Map([]),
    textures: Map([]),
    vertices: create_buffer(device, 4096, @wgpu.BUFFER_USAGE_VERTEX),
    vertex_capacity: 4096,
    indices: create_buffer(device, 4096, @wgpu.BUFFER_USAGE_INDEX),
    index_capacity: 4096,
  }
  renderer.resize(width, height)
  // Id 0 is the white texel that untextured commands sample.
  renderer.register_texture(0, 1, 1, [255, 255, 255, 255])
  renderer
}

///|
/// Match the surface to the framebuffer. Call it when the window changes size.
fn Renderer::resize(
  self : Renderer,
  width : Int32,
  height : Int32,
) -> Unit raise {
  self.width = width
  self.height = height
  self.surface.configure_u32_or_raise(
    self.adapter,
    self.device,
    width.reinterpret_as_uint(),
    height.reinterpret_as_uint(),
    @wgpu.TextureUsage::from_u64(
      @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @wgpu.TEXTURE_USAGE_COPY_SRC,
    ),
    self.format,
    @wgpu.PRESENT_MODE_FIFO,
    // wgpu_mbt only accepts modes the surface lists, so `Auto` is rejected.
    self.surface.capabilities_alpha_modes(self.adapter)[0],
  )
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
fn Renderer::register_texture(
  self : Renderer,
  id : Int32,
  width : Int32,
  height : Int32,
  pixels : Array[Int32],
) -> Unit {
  let w = width.reinterpret_as_uint()
  let h = height.reinterpret_as_uint()
  let texture = self.device.create_texture_rgba8_2d_with_usage(
    w,
    h,
    @wgpu.TextureUsage::from_u64(
      @wgpu.TEXTURE_USAGE_TEXTURE_BINDING | @wgpu.TEXTURE_USAGE_COPY_DST,
    ),
  )
  self.queue.write_texture_rgba8_2d(
    texture,
    w,
    h,
    Bytes::makei(pixels.length(), i => pixels[i].to_byte()),
  )
  let view = texture.create_view()
  if self.textures.get(id) is Some(previous) {
    previous.release()
  }
  self.textures[id] = self.device.create_bind_group_sampler_texture_2d(
    self.texture_layout,
    self.sampler,
    view,
  )
  view.release()
  texture.release()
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
/// `BlendEquation` is not hashable, so pipelines are cached by this number.
fn blend_key(blend : @gfx.BlendEquation) -> Int32 {
  blend.src_factor_rgb.to_int() |
  (blend.dst_factor_rgb.to_int() << 4) |
  (blend.op_rgb.to_int() << 8) |
  (blend.src_factor_alpha.to_int() << 12) |
  (blend.dst_factor_alpha.to_int() << 16) |
  (blend.op_alpha.to_int() << 20)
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
  builder.set_entry_points("vs_main", "fs_main")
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
priv struct Batch {
  blend : @gfx.BlendEquation
  texture : Int32
  first_index : Int32
  mut count : Int32
}

///|
/// Draw one frame and show it. With `read`, also return its RGBA bytes; the
/// width must then be a multiple of 64, as copies need 256-byte rows.
fn Renderer::render(
  self : Renderer,
  commands : Array[@gfx.DrawTrianglesCommand],
  clear : Array[Float],
  read~ : Bool = false,
) -> Array[Int32] raise {
  let vertices = Buffer(capacity=self.vertex_capacity)
  let indices = Buffer(capacity=self.index_capacity)
  let batches : Array[Batch] = []
  let mut vertex_count = 0
  let mut index_count = 0
  for command in commands {
    let color = command.uniform_dwords.map(channel => {
      Float::from_double(channel.to_double() / 255.0)
    })
    let data = command.vertex_data
    let count = data.length() / 4
    for i in 0..<count {
      for j in 0..<4 {
        vertices.write_float_le(Float::from_double(data[i * 4 + j]))
      }
      for channel in color {
        vertices.write_float_le(channel)
      }
    }
    for index in command.indices {
      indices.write_int_le(vertex_count + index)
    }
    let blend = command.blend.to_equation()
    let texture = match command.src_image_ids {
      [id, ..] if self.textures.contains(id) => id
      _ => 0
    }
    match batches.last() {
      Some(last) if blend_key(last.blend) == blend_key(blend) &&
        last.texture == texture => last.count += command.indices.length()
      _ =>
        batches.push({
          blend,
          texture,
          first_index: index_count,
          count: command.indices.length(),
        })
    }
    vertex_count += count
    index_count += command.indices.length()
  }
  if vertices.length() > self.vertex_capacity {
    self.vertices.release()
    self.vertex_capacity = vertices.length() * 2
    self.vertices = create_buffer(
      self.device,
      self.vertex_capacity,
      @wgpu.BUFFER_USAGE_VERTEX,
    )
  }
  if indices.length() > self.index_capacity {
    self.indices.release()
    self.index_capacity = indices.length() * 2
    self.indices = create_buffer(
      self.device,
      self.index_capacity,
      @wgpu.BUFFER_USAGE_INDEX,
    )
  }
  self.queue.write_buffer(self.vertices, 0UL, vertices.to_bytes())
  self.queue.write_buffer(self.indices, 0UL, indices.to_bytes())
  let texture = self.acquire()
  let view = texture.create_view()
  let encoder = self.device.create_command_encoder()
  let pass = encoder.begin_render_pass_color_clear(
    view,
    clear[0],
    clear[1],
    clear[2],
    clear[3],
  )
  if index_count > 0 {
    pass.set_vertex_buffer(
      0U,
      self.vertices,
      0UL,
      vertices.length().to_uint64(),
    )
    pass.set_index_buffer_u32(self.indices, 0UL, indices.length().to_uint64())
    for batch in batches {
      pass.set_pipeline(self.pipeline(batch.blend))
      pass.set_bind_group0(self.textures[batch.texture])
      pass.draw_indexed(
        batch.count.reinterpret_as_uint(),
        1U,
        batch.first_index.reinterpret_as_uint(),
        0,
        0U,
      )
    }
  }
  pass.end()
  pass.release()
  let size = (self.width * self.height * 4).to_uint64()
  let readback = if read {
    let buffer = self.device.create_buffer(
      size~,
      usage=@wgpu.BufferUsage::from_u64(
        @wgpu.BUFFER_USAGE_MAP_READ | @wgpu.BUFFER_USAGE_COPY_DST,
      ),
    )
    encoder.copy_texture_to_buffer_rgba8(
      texture,
      buffer,
      self.width.reinterpret_as_uint(),
      self.height.reinterpret_as_uint(),
    )
    Some(buffer)
  } else {
    None
  }
  let commands = encoder.finish()
  self.queue.submit_one(commands)
  commands.release()
  encoder.release()
  let pixels = match readback {
    None => []
    Some(buffer) => {
      let bytes = buffer.readback_or_raise(self.instance, 0UL, size)
      buffer.release()
      let swap = self.format ==
        @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_BGRA8_UNORM)
      Array::makei(bytes.length(), i => {
        let source = if swap && i % 4 == 0 {
          i + 2
        } else if swap && i % 4 == 2 {
          i - 2
        } else {
          i
        }
        bytes[source].to_int()
      })
    }
  }
  self.surface.present_or_raise()
  view.release()
  texture.release()
  pixels
}
