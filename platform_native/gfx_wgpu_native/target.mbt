///|
/// What a pipeline draws into.
#derive(Eq)
priv struct Output {
  format : OutputFormat
  /// Four samples per pixel instead of one.
  msaa : Bool
}

///|
#derive(Eq)
priv enum OutputFormat {
  /// The frame: like the surface, or `Rgba8` when that is sRGB.
  Frame
  Rgba8
  Rgba16Float
}

///|
/// Every GPU supports this many.
const MSAA_SAMPLES : UInt32 = 4

///|
let screen_output : Output = { format: Frame, msaa: false, }

///|
/// As set for the image through `@services`.
fn image_output(id : Int32) -> Output {
  {
    format: match @services.render_target_format(id) {
      Rgba8Unorm => Rgba8
      Rgba16Float => Rgba16Float
    },
    msaa: @services.is_render_target_msaa(id),
  }
}

///|
fn Output::samples(self : Output) -> UInt32 {
  if self.msaa {
    MSAA_SAMPLES
  } else {
    1
  }
}

///|
/// Everything is drawn into formats that store colors as they are, so an sRGB
/// surface gets a finished frame.
fn Renderer::output_format(
  self : Renderer,
  output : Output,
) -> @wgpu.TextureFormat {
  let format = match output.format {
    Frame if !is_srgb(self.format) => return self.format
    Frame | Rgba8 => @wgpu.TEXTURE_FORMAT_RGBA8_UNORM
    Rgba16Float => @wgpu.TEXTURE_FORMAT_RGBA16_FLOAT
  }
  @wgpu.TextureFormat::from_u32(format)
}

///|
/// A texture that commands draw into and later ones can sample.
priv struct Target {
  width : Int32
  height : Int32
  output : Output
  texture : @wgpu.Texture
  view : @wgpu.TextureView
  /// With MSAA, commands draw into this one and each pass averages it into
  /// `texture`.
  samples : (@wgpu.Texture, @wgpu.TextureView)?
  /// To draw it with the 2D shader.
  bind_group : @wgpu.BindGroup
  /// It holds what an earlier frame drew.
  mut drawn : Bool
}

///|
fn Target::release(self : Target) -> Unit {
  self.bind_group.release()
  if self.samples is Some((texture, view)) {
    view.release()
    texture.release()
  }
  self.view.release()
  self.texture.release()
}

///|
priv struct Depth {
  width : Int32
  height : Int32
  msaa : Bool
  texture : @wgpu.Texture
  view : @wgpu.TextureView
}

///|
fn Depth::release(self : Depth) -> Unit {
  self.view.release()
  self.texture.release()
}

///|
fn Renderer::create_target_texture(
  self : Renderer,
  width : Int32,
  height : Int32,
  format : @wgpu.TextureFormat,
  usage : UInt64,
  samples~ : UInt32 = 1,
) -> @wgpu.Texture {
  self.device.create_texture_u32(
    width.reinterpret_as_uint(),
    height.reinterpret_as_uint(),
    1U,
    @wgpu.TextureUsage::from_u64(usage),
    @wgpu.TextureDimension::from_u32(@wgpu.TEXTURE_DIMENSION_2D),
    format,
    sample_count=samples,
  )
}

///|
/// Give back a target like this for `id`. Its contents stay from frame to
/// frame. One that is replaced may still be in use by the frame being prepared,
/// so it is released after that.
fn Renderer::target(
  self : Renderer,
  id : Int32,
  width : Int32,
  height : Int32,
  output : Output,
) -> Target raise {
  let width = @cmp.maximum(width, 1)
  let height = @cmp.maximum(height, 1)
  let previous = self.targets.get(id)
  if previous is Some(target) &&
    target.width == width &&
    target.height == height &&
    target.output == output {
    return target
  }
  self.check_texture_size("render target \{id}", width, height)
  let format = self.output_format(output)
  let texture = self.create_target_texture(
    width,
    height,
    format,
    @wgpu.TEXTURE_USAGE_TEXTURE_BINDING | @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
  )
  let view = texture.create_view()
  let samples = if output.msaa {
    let texture = self.create_target_texture(
      width,
      height,
      format,
      @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
      samples=MSAA_SAMPLES,
    )
    Some((texture, texture.create_view()))
  } else {
    None
  }
  let target = {
    width,
    height,
    output,
    texture,
    view,
    samples,
    bind_group: self.device.create_bind_group_sampler_texture_2d(
      self.texture_layout,
      self.linear,
      view,
    ),
    drawn: false,
  }
  if previous is Some(target) {
    self.replaced.push(() => target.release())
  }
  self.targets[id] = target
  target
}

///|
/// The depth buffer that goes with target `id`.
fn Renderer::depth(
  self : Renderer,
  id : Int32,
  width : Int32,
  height : Int32,
  output : Output,
) -> Depth {
  let previous = self.depths.get(id)
  if previous is Some(depth) &&
    depth.width == width &&
    depth.height == height &&
    depth.msaa == output.msaa {
    return depth
  }
  let texture = self.create_target_texture(
    width,
    height,
    @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_DEPTH24_PLUS),
    @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
    samples=output.samples(),
  )
  let depth = {
    width,
    height,
    msaa: output.msaa,
    texture,
    view: texture.create_view(),
  }
  if previous is Some(depth) {
    self.replaced.push(() => depth.release())
  }
  self.depths[id] = depth
  depth
}
