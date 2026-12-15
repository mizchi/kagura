///|
/// Kind 1: terrain; 2: camera obstruction; 3: sparse ground cover.
/// Tags survive material batching, so visibility never rebuilds a mesh.
fn tag_scenery_geometry(
  g : @procedural3d.RigidGeometry,
  start : Int32,
  kind : Double,
) -> Unit {
  for i in (start / 8)..<(g.vertices.length() / 8) {
    g.vertices[i * 8 + 7] = kind
  }
}

///|
fn GameState::scenery_draw(
  self : GameState,
  dst : @gfx.ImageHandle,
  region : @gfx.DstRegion,
  mesh : @mesh3d.Mesh3D,
  model : @math3d.Mat4,
  vp : @math3d.Mat4,
  offset~ : Int32 = 0,
) -> @gfx.DrawTrianglesCommand {
  let cmd = @draw3d.new_lit_colored_mesh_draw_command(
    dst,
    self.scenery_shader,
    region,
    offset,
    0,
    0,
    @gfx.BlendMode::from_int(0),
    mesh,
    model,
    vp,
    self.lighting,
    self.scenery_focus(),
    [],
  )
  let p = self.world.player
  let mask : @draw3d.CameraOcclusion = {
    eye: self.camera.position(),
    target: @math3d.Vec3::new(
      p.x / tile_size,
      @game.get_tile_height(self.world.dungeon, p.x, p.y) + 0.75,
      p.y / tile_size,
    ),
    enabled: self.camera_settings.mode == 1,
    eye_radius: 1.25,
    target_radius: 0.85,
    softness: 0.55,
    end_fraction: 0.97,
  }
  mask.append_uniform_dwords(cmd.uniform_dwords)
  cmd.uniform_dwords.append(self.ground_uniforms)
  cmd
}
