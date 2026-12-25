///|
/// What the game draws with.
struct View {
  root : @scene3d.SceneRoot
  floor : @mesh3d.Mesh3D
  box : @mesh3d.Mesh3D
  shader : @gfx.ShaderHandle
  shader_textured : @gfx.ShaderHandle
}

///|
fn View::new() -> View {
  {
    root: @scene3d.SceneRoot::new(),
    floor: @mesh3d.Mesh3D::plane(1.0, 1.0),
    box: @mesh3d.Mesh3D::cube(1.0),
    shader: @gfx.new_shader_handle(100, @draw3d.shader3d_lit_untextured_wgsl()),
    shader_textured: @gfx.new_shader_handle(101, @draw3d.shader3d_lit_wgsl()),
  }
}

///|
fn rgb(r : Double, g : Double, b : Double) -> @math3d.Vec4 {
  @math3d.Vec4::new(r, g, b, 1.0)
}

///|
fn Game::draw(
  self : Game,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  let aspect = ctx.screen_w.to_double() / ctx.screen_h.to_double()
  // Studio can look from elsewhere while the game is stopped.
  let camera = @devtools3d.view_camera(self.director.view(self.camera(aspect)))
  let root = self.view.root
  root.render(self.scene()) catch {
    error => abort(error.to_string())
  }
  @scene3d.publish_scene3d_snapshot_lazy(fn() { root.snapshot(camera~) })
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  let frame = @renderer2d.RenderFrame2D::new(
    dst=ctx.dst,
    shader=ctx.shader,
    screen_w=ctx.screen_w,
    screen_h=ctx.screen_h,
  )
  let sky = @renderer2d.RectFill2D::new(
    x=0.0,
    y=0.0,
    w=ctx.screen_w.to_double(),
    h=ctx.screen_h.to_double(),
    color=@renderer2d.color_from_hex(0x9FC3D9),
  )
  @renderer2d.append_rect_fill(commands, frame, sky)
  commands.append(
    @renderer3d.render_scene3d_graph_to_dst(
      root.graph(),
      camera,
      lighting=@light3d.LightingEnvironment::new(
        @light3d.DirectionalLight::new(
          @math3d.Vec3::new(-0.5, -1.0, -0.6),
          @math3d.Vec3::new(1.0, 0.97, 0.9),
          0.9,
        ),
        @light3d.AmbientLight::new(@math3d.Vec3::new(0.75, 0.85, 1.0), 0.45),
      ),
      ctx.dst,
      self.view.shader,
      ctx.screen_w,
      ctx.screen_h,
      shader3d_textured=Some(self.view.shader_textured),
    ),
  )
  commands.append(self.words().present(ctx, title="play"))
  commands
}

///|
/// Bars and speech while a scene plays, else what the player can do here.
fn Game::words(self : Game) -> @kit.Canvas {
  let canvas = @kit.Canvas::new(width=960.0, height=600.0)
  if !self.director.is_playing() && self.near_coach() {
    canvas.text(
      480.0,
      548.0,
      "F: 話す",
      color=0x1B2A38,
      size=2.0,
      align=Center,
    )
  }
  canvas.cutscene(
    self.director,
    skip="次へ [Space]  長押しで飛ばす",
  )
  canvas
}

///|
/// Behind and above the player.
fn Game::camera(self : Game, aspect : Double) -> @camera3d.Camera3D {
  let target = self.player.position.add(@math3d.Vec3::new(0.0, 1.1, 0.0))
  let eye = target.add(
    @math3d.Vec3::new(
      @math.sin(self.camera_yaw) * 4.2,
      1.3,
      @math.cos(self.camera_yaw) * 4.2,
    ),
  )
  @camera3d.Camera3D::new_perspective(
    eye,
    target,
    @math3d.Vec3::unit_y(),
    0.9,
    aspect,
    0.1,
    80.0,
  )
}

///|
fn Game::scene(self : Game) -> @scene3d.View {
  let parts : Array[@scene3d.View] = [
    @scene3d.mesh(
      key="floor",
      mesh=self.view.floor,
      scale=@math3d.Vec3::new(arena * 2.0 + 1.0, 1.0, arena * 2.0 + 1.0),
      color=rgb(0.3, 0.38, 0.42),
    ),
  ]
  // Lines every two metres make the speed visible.
  for i in -5..<6 {
    let at = i.to_double() * 2.0
    let line = rgb(0.38, 0.47, 0.52)
    parts.push(self.slab("line-x\{i}", at, 0.0, 0.04, arena * 2.0, 0.01, line))
    parts.push(self.slab("line-z\{i}", 0.0, at, arena * 2.0, 0.04, 0.01, line))
  }
  for i, block in blocks {
    parts.push(
      self.slab(
        "block\{i}",
        block.x,
        block.z,
        block.width,
        block.depth,
        block.top,
        rgb(0.78, 0.6, 0.36),
      ),
    )
  }
  for
    pair in [
      ("player", self.player),
      ("rival", self.rival),
      ("coach", self.coach),
    ] {
    let (key, actor) = pair
    if actor.avatar is Some(avatar) {
      parts.push(avatar.view(key~, position=actor.position))
    }
  }
  @scene3d.fragment(parts)
}

///|
/// A box that stands on the ground.
fn Game::slab(
  self : Game,
  key : String,
  x : Double,
  z : Double,
  width : Double,
  depth : Double,
  height : Double,
  color : @math3d.Vec4,
) -> @scene3d.View {
  @scene3d.mesh(
    key~,
    mesh=self.view.box,
    position=@math3d.Vec3::new(x, height / 2.0, z),
    scale=@math3d.Vec3::new(width, height, depth),
    color~,
  )
}
