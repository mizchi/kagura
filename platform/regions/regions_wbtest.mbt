///|
fn command(
  regions : Array[(Int32, Int32, Int32, Int32, Int32)],
  offset~ : Int32 = 0,
) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    { id: 1, width: 100, height: 50, },
    @gfx.new_shader_handle(1, ""),
    regions.map(r => @gfx.new_dst_region(r.0, r.1, r.2, r.3, r.4)),
    offset,
    0,
    0,
    @gfx.BlendMode::from_int(0),
    [],
    Array::make(12, 0),
    [],
    [],
  )
}

///|
fn regions_of(
  command : @gfx.DrawTrianglesCommand,
) -> Array[(Int32, Int32, Clip?)] {
  let out = []
  each_region(command, (first, count, clip) => out.push((first, count, clip)))
  out
}

///|
test "each region takes the next indices, also after one that is left out" {
  let regions = regions_of(
    command([
      (0, 0, 100, 50, 3),
      (-10, 40, 30, 30, 3),
      (100, 0, 10, 10, 3),
      (-5, -5, 200, 200, 9),
    ]),
  )
  assert_eq(regions.length(), 3)
  assert_true(regions[0] == (0, 3, None))
  assert_true(
    regions[1] == (3, 3, Some({ left: 0, top: 40, right: 20, bottom: 50, })),
  )
  assert_true(regions[2] == (9, 3, None))
}

///|
test "without regions the rest of the indices is drawn" {
  assert_true(regions_of(command([], offset=3)) == [(3, 9, None)])
}

///|
test "edges scale to the nearest pixel" {
  assert_eq(scale_edge(10, 100, 100), 10)
  assert_eq(scale_edge(10, 100, 215), 21)
  assert_eq(scale_edge(100, 100, 215), 215)
  assert_eq(scale_edge(50, 100, 25), 12)
}
