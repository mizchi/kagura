///|
test "a plain box covers the same pixels as a rectangle" {
  let ctx : HudContext = {
    dst: @gfx.new_image_handle(1, 320, 240),
    shader: @gfx.new_shader_handle(2, "ui"),
    screen_w: 320.0,
    screen_h: 240.0,
    text_renderer: None,
  }
  fn corners(
    cmd : @gfx.DrawTrianglesCommand,
  ) -> (Double, Double, Double, Double) {
    let mut left = 2.0
    let mut top = -2.0
    let mut right = -2.0
    let mut bottom = 2.0
    for i in 0..<(cmd.vertex_data.length() / 4) {
      let (x, y) = (cmd.vertex_data[i * 4], cmd.vertex_data[i * 4 + 1])
      left = left.min(x)
      right = right.max(x)
      top = top.max(y)
      bottom = bottom.min(y)
    }
    (left, top, right, bottom)
  }

  let boxed : Array[@gfx.DrawTrianglesCommand] = []
  let plain : Array[@gfx.DrawTrianglesCommand] = []
  let look = @skin.Box::plain()
  ctx.draw_box(
    boxed,
    look,
    40.0,
    30.0,
    80.0,
    60.0,
    fill=0x203040,
    border=0xffffff,
  )
  ctx.draw_rect(plain, 40.0, 30.0, 80.0, 60.0, hex_color(0x203040))
  // The fill, then its line.
  assert_eq(boxed.length(), 2)
  assert_eq(corners(boxed[0]), corners(plain[0]))
  assert_eq(corners(boxed[1]), corners(plain[0]))
}
