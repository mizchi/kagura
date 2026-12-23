///|
fn record_test_command() -> Unit {
  runtime_record_draw_command(1, 0, 0, 1, 0, 0, 0, 1, 3, 12, 3, 0, 4)
}

///|
test "draw plan keeps every triangle past the old limit of 4096" {
  planned_draw_plan.clear()
  for _ in 0..<5000 {
    record_test_command()
    let kept = runtime_record_draw_geometry(
      [0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0],
      [0, 1, 2],
      1.0,
      0.5,
      0.25,
      1.0,
      7,
      42,
    )
    assert_eq(kept, 1)
  }
  assert_eq(planned_draw_plan.batch_count, 5000)
  assert_eq(planned_draw_plan.vertex_count, 15000)
  assert_eq(planned_draw_plan.index_count, 15000)
  // Growing the storage keeps what was already recorded.
  assert_eq(planned_draw_plan.indices[2], 2)
  assert_eq(planned_draw_plan.indices[14999], 14999)
  assert_eq(planned_draw_plan.vertices[5], 0.5)
  planned_draw_plan.clear()
}

///|
test "draw plan skips triangles that reference a missing vertex" {
  planned_draw_plan.clear()
  record_test_command()
  let kept = runtime_record_draw_geometry(
    [0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0],
    [0, 1, 3, 0, 1, 2, -1, 1, 2],
    1.0,
    1.0,
    1.0,
    1.0,
    0,
    0,
  )
  assert_eq(kept, 1)
  assert_eq(planned_draw_plan.index_count, 3)
  planned_draw_plan.clear()
}

///|
test "a triangle payload keeps the repeat count of its command" {
  for repeat in [1, 2] {
    planned_draw_plan.clear()
    runtime_record_draw_command(repeat, 0, 0, 1, 0, 0, 0, 1, 3, 12, 3, 0, 4)
    runtime_record_draw_triangle_payload(
      0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0,
      0.5, 0,
    )
    assert_eq(planned_draw_plan.vertex_count, 3)
    assert_eq(planned_draw_plan.index_count, 3 * repeat)
    assert_eq(planned_draw_plan.batch_field(0, 2), Some(3 * repeat))
  }
  planned_draw_plan.clear()
}

///|
test "position-only geometry gets its default UVs by triangle corner" {
  let (vertices, indices) = expand_positions([0.0, 1.0, 2.0, 3.0, 4.0, 5.0], [
    2, 0, 1, 0, 1, 9,
  ])
  assert_eq(indices, [0, 1, 2])
  assert_eq(vertices, [
    4.0, 5.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 2.0, 3.0, 1.0, 1.0,
  ])
}
