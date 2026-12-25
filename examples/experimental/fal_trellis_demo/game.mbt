///|
let screen_w : Int32 = 720

///|
let screen_h : Int32 = 540

///|
struct ViewerState {
  graph : @scene3d.SceneGraph
  mut camera : @camera3d.OrbitCamera
  lighting : @light3d.LightingEnvironment
  shader3d : @gfx.ShaderHandle
  shader3d_textured : @gfx.ShaderHandle
  node_count : Int32
  mesh_node_count : Int32
  show_hud : Bool
  rig : RiggedModel?
  /// Seconds into the clip to stay at; negative plays it.
  held : Double
}

///|
fn ViewerState::new(
  graph : @scene3d.SceneGraph,
  show_hud~ : Bool = true,
  yaw~ : Double = 0.5,
  rig~ : RiggedModel? = None,
  held~ : Double = -1.0,
) -> ViewerState {
  fit_to_ground(graph)
  if held >= 0.0 && rig is Some(rig) {
    rig.seek(graph, held)
  }
  let node_count = graph.nodes.length()
  let mut mesh_count = 0
  graph.nodes.each(fn(_id, node) {
    if node.mesh is Some(_) {
      mesh_count = mesh_count + 1
    }
  })
  let ground = @scene3d.scene_node(
    mesh=Some(@mesh3d.Mesh3D::plane(8.0, 8.0, subdivisions=16)),
    position=@math3d.Vec3::new(0.0, -0.02, 0.0),
    color=@math3d.Vec4::new(0.36, 0.36, 0.4, 1.0),
  )
  let _ = graph.add_node(ground)
  {
    graph,
    camera: @camera3d.OrbitCamera::new(
      @math3d.Vec3::new(0.0, display_size * 0.38, 0.0),
      display_size * 1.9,
      yaw,
      0.4,
      @math.PI / 4.0,
      screen_w.to_double() / screen_h.to_double(),
      0.01,
      50.0,
    ),
    lighting: @light3d.LightingEnvironment::new(
      @light3d.DirectionalLight::new(
        @math3d.Vec3::new(-0.5, 1.0, 0.8),
        @math3d.Vec3::new(1.0, 1.0, 1.0),
        1.8,
      ),
      @light3d.AmbientLight::new(@math3d.Vec3::new(1.0, 1.0, 1.0), 0.9),
    ),
    shader3d: @gfx.new_shader_handle(
      100,
      @draw3d.shader3d_lit_untextured_wgsl(),
    ),
    shader3d_textured: @gfx.new_shader_handle(101, @draw3d.shader3d_lit_wgsl()),
    node_count,
    mesh_node_count: mesh_count,
    show_hud,
    rig,
    held,
  }
}

///|
fn ViewerState::update(
  self : ViewerState,
  input : @core.InputSnapshot,
  prev_x : Ref[Double],
  prev_y : Ref[Double],
) -> Unit {
  if self.held < 0.0 && self.rig is Some(rig) {
    rig.advance(self.graph, 1.0 / 60.0)
  }
  let cx = input.cursor_x
  let cy = input.cursor_y
  let dx = cx - prev_x.val
  let dy = cy - prev_y.val
  prev_x.val = cx
  prev_y.val = cy
  let mut lmb = false
  for b in input.pressed_mouse_buttons {
    if b == 0 {
      lmb = true
      break
    }
  }
  if lmb {
    self.camera = self.camera.orbit(dx * -0.005, dy * -0.005)
  }
  if input.wheel_y != 0.0 {
    self.camera = self.camera.zoom(input.wheel_y * 0.05)
  }
}

///|
fn ViewerState::draw(
  self : ViewerState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  let cmds = @renderer3d.render_scene3d_graph_to_dst(
    self.graph,
    self.camera.to_camera3d(),
    lighting=self.lighting,
    ctx.dst,
    self.shader3d,
    ctx.screen_w,
    ctx.screen_h,
    shader3d_textured=Some(self.shader3d_textured),
  )
  if !self.show_hud {
    return cmds
  }
  let frame2d = @renderer2d.RenderFrame2D::new(
    dst=ctx.dst,
    shader=ctx.shader,
    screen_w=ctx.screen_w,
    screen_h=ctx.screen_h,
  )
  append_hud_line(cmds, frame2d, 0, "TR", None)
  append_hud_line(cmds, frame2d, 1, "N", Some(self.node_count))
  append_hud_line(cmds, frame2d, 2, "M", Some(self.mesh_node_count))
  cmds
}

///|
/// One line of the readout in the top-left corner.
fn append_hud_line(
  cmds : Array[@gfx.DrawTrianglesCommand],
  frame : @renderer2d.RenderFrame2D,
  row : Int32,
  label : String,
  value : Int32?,
) -> Unit {
  let text = match value {
    Some(number) => "\{label} \{number}"
    None => label
  }
  let (width, height) = @renderer2d.dot_text_size(text.length())
  @renderer2d.append_dot_text(
    cmds,
    frame,
    @renderer2d.DotText2D::new(
      chars=text.to_array().map(char => char.to_int()),
      cx=6.0 + width / 2.0,
      cy=6.0 + height / 2.0 + row.to_double() * (height + 4.0),
      color=@renderer2d.color_white(),
    ),
  )
}
