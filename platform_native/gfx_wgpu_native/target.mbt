///|
/// A texture that commands draw into and later ones can sample.
priv struct Target {
  width : Int32
  height : Int32
  texture : @wgpu.Texture
  view : @wgpu.TextureView
  /// To draw it with the 2D shader.
  bind_group : @wgpu.BindGroup
}

///|
fn Target::release(self : Target) -> Unit {
  self.bind_group.release()
  self.view.release()
  self.texture.release()
}

///|
priv struct Depth {
  width : Int32
  height : Int32
  texture : @wgpu.Texture
  view : @wgpu.TextureView
}

///|
fn Depth::release(self : Depth) -> Unit {
  self.view.release()
  self.texture.release()
}

///|
/// Give back a target of this size for `id`. Its contents stay from frame to
/// frame. One that is replaced may still be in use by the frame being prepared,
/// so it is released after that.
fn Renderer::target(
  self : Renderer,
  id : Int32,
  width : Int32,
  height : Int32,
) -> Target raise {
  let width = @cmp.maximum(width, 1)
  let height = @cmp.maximum(height, 1)
  let previous = self.targets.get(id)
  if previous is Some(target) &&
    target.width == width &&
    target.height == height {
    return target
  }
  self.check_texture_size("render target \{id}", width, height)
  let texture = self.device.create_texture_rgba8_2d_with_usage(
    width.reinterpret_as_uint(),
    height.reinterpret_as_uint(),
    @wgpu.TextureUsage::from_u64(
      @wgpu.TEXTURE_USAGE_TEXTURE_BINDING |
      @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
    ),
  )
  let view = texture.create_view()
  let target = {
    width,
    height,
    texture,
    view,
    bind_group: self.device.create_bind_group_sampler_texture_2d(
      self.texture_layout,
      self.linear,
      view,
    ),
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
) -> Depth {
  let previous = self.depths.get(id)
  if previous is Some(depth) && depth.width == width && depth.height == height {
    return depth
  }
  let texture = self.device.create_texture_u32(
    width.reinterpret_as_uint(),
    height.reinterpret_as_uint(),
    1U,
    @wgpu.TextureUsage::from_u64(@wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT),
    @wgpu.TextureDimension::from_u32(@wgpu.TEXTURE_DIMENSION_2D),
    @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_DEPTH24_PLUS),
  )
  let depth = { width, height, texture, view: texture.create_view(), }
  if previous is Some(depth) {
    self.replaced.push(() => depth.release())
  }
  self.depths[id] = depth
  depth
}
