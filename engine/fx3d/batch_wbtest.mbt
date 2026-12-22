///|
fn draw(batch : Batch) -> Array[@gfx.DrawTrianglesCommand] {
  let cmds = []
  batch.append_draw_command(
    cmds,
    @gfx.new_image_handle(1, 640, 360),
    @gfx.new_shader_handle(2, shader_wgsl),
    640,
    360,
    @math3d.Mat4::identity(),
  )
  cmds
}

///|
test "a sprite and two separate strips produce one additive command" {
  let b = Batch::new(@math3d.Mat4::identity())
  let tint = @math3d.Vec3::unit_x()
  b.glow(@math3d.Vec3::zero(), 1, tint)
  for _ in 0..<2 {
    b.ribbon(2, tint, fn(u) {
      {
        a: @math3d.Vec3::new(u, 0, 0),
        b: @math3d.Vec3::new(u, 1, 0),
        intensity: 1 - u,
      }
    })
  }
  let commands = draw(b)
  assert_eq(commands.length(), 1)
  let c = commands[0]
  assert_eq(c.blend.to_int(), 2)
  assert_eq(c.vertex_data.length(), 16 * 8)
  assert_eq(c.indices.length(), 6 + 2 * 2 * 12)
  assert_eq(c.vertex_data[6 * 8], 0.5)
  assert_eq(c.vertex_data[6 * 8 + 7], 2.5)
  for i in 30..<54 {
    assert_true(c.indices[i] >= 10 && c.indices[i] < 16)
  }
}

///|
test "skip empty effects, view-aligned streaks and whole strips over budget" {
  let b = Batch::new(@math3d.Mat4::identity(), max_vertices=4)
  let origin = @math3d.Vec3::zero()
  let z = @math3d.Vec3::unit_z()
  b.streak(origin, z, 1, z)
  b.burst(origin, z, 1, 1, 10)
  b.ribbon(2, z, fn(_) { { a: origin, b: z, intensity: 1, } })
  assert_true(draw(b).is_empty())
  b.streak(origin, b.up, 0.2, z)
  b.glow(origin, 1, z)
  assert_eq(draw(b)[0].indices.length(), 6)
}

///|
test "a burst is deterministic for a given progress" {
  fn sample() -> Array[Double] {
    let b = Batch::new(@math3d.Mat4::identity())
    b.burst(@math3d.Vec3::zero(), b.up, 1, 0.45, 12)
    draw(b)[0].vertex_data
  }
  let v = sample()
  assert_true(v.length() > 3 * 4 * 8)
  assert_eq(v, sample())
}
