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
  let (width, height) = (ctx.screen_w.to_double(), ctx.screen_h.to_double())
  fill(commands, frame, 0.0, 0.0, width, height, 0x9FC3D9)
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
  self.draw_words(commands, frame, width, height)
  commands
}

///|
/// A scene has black bars, with what is said in the lower one.
fn Game::draw_words(
  self : Game,
  commands : Array[@gfx.DrawTrianglesCommand],
  frame : @renderer2d.RenderFrame2D,
  width : Double,
  height : Double,
) -> Unit {
  let director = self.director
  let bar = height * 0.12 * director.bars()
  if bar > 0.0 {
    fill(commands, frame, 0.0, 0.0, width, bar, 0x000000)
    fill(commands, frame, 0.0, height - bar, width, bar, 0x000000)
  }
  if director.line() is Some(line) {
    let hint = "SPACE: NEXT   HOLD ESC: SKIP"
    write(commands, frame, hint, width / 2.0, bar / 2.0, 0x8899A6, 1.0)
    let text = "\{line.by}: \{line.text}"
    let left = (width - text_width(text)) / 2.0
    let said = "\{line.by}: \{line.visible()}"
    let at = left + text_width(said) / 2.0
    write(commands, frame, said, at, height - bar / 2.0, 0xFFFFFF, 1.5)
  } else if !director.is_playing() && self.near_coach() {
    write(commands, frame, "F: TALK", width / 2.0, height - 36.0, 0x1B2A38, 1.5)
  }
  let skipping = director.skipping()
  if skipping > 0.0 {
    fill(commands, frame, 0.0, bar, width * skipping, 3.0, 0xFFFFFF)
  }
}

///|
fn fill(
  commands : Array[@gfx.DrawTrianglesCommand],
  frame : @renderer2d.RenderFrame2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  color : Int32,
) -> Unit {
  let color = @renderer2d.color_from_hex(color)
  @renderer2d.append_rect_fill(
    commands,
    frame,
    @renderer2d.RectFill2D::new(x~, y~, w~, h~, color~),
  )
}

///|
/// Dots for capital letters, digits and a few signs, around the point `cx, cy`.
fn write(
  commands : Array[@gfx.DrawTrianglesCommand],
  frame : @renderer2d.RenderFrame2D,
  text : String,
  cx : Double,
  cy : Double,
  color : Int32,
  scale : Double,
) -> Unit {
  let chars = text.to_array().map(letter => letter.to_int())
  let color = @renderer2d.color_from_hex(color)
  @renderer2d.append_dot_text(
    commands,
    frame,
    @renderer2d.DotText2D::new(chars~, cx~, cy~, color~, scale~),
  )
}

///|
fn text_width(text : String) -> Double {
  @renderer2d.dot_text_size(text.length(), scale=1.5).0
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
