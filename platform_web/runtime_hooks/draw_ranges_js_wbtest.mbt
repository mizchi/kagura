///|
fn ranged_command(regions : Array[@gfx.DstRegion]) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    { id: 1, width: 100, height: 50, },
    @gfx.new_shader_handle(1, ""),
    regions,
    0,
    0,
    0,
    @gfx.BlendMode::from_int(0),
    [],
    Array::make(9, 0),
    [],
    [],
  )
}

///|
test "regions that cover the target draw as one range" {
  let whole = draw_ranges(
    ranged_command([
      @gfx.new_dst_region(0, 0, 100, 50, 3),
      @gfx.new_dst_region(0, 0, 100, 50, 3),
    ]),
  )
  assert_eq(whole.first, 0)
  assert_eq(whole.count, 6)
  assert_eq(whole.clips.length(), 0)
}

///|
test "a command outside of the target draws nothing" {
  let hidden = draw_ranges(
    ranged_command([@gfx.new_dst_region(200, 0, 10, 10, 9)]),
  )
  assert_eq(hidden.count, 0)
  assert_eq(hidden.clips.length(), 0)
}

///|
test "clips list their indices and edges" {
  let clipped = draw_ranges(
    ranged_command([
      @gfx.new_dst_region(10, 10, 20, 20, 3),
      @gfx.new_dst_region(0, 0, 100, 50, 6),
    ]),
  )
  assert_true(clipped.clips == [0, 3, 10, 10, 30, 30, 3, 6, 0, 0, 100, 50])
}
