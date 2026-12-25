///|
test "a session updates and draws once per step, and rendering changes nothing" {
  let log : Array[String] = []
  let mut x = 0
  let session = HeadlessSession::new(
    update=input => {
      if input.pressed_keys.contains(39) {
        x += 1
      }
      log.push("update")
    },
    draw=ctx => {
      log.push("draw \{x}")
      [
        @renderer2d.new_ndc_rect_fill_command(
          ctx.dst,
          ctx.shader,
          x.to_double(),
          0.0,
          1.0,
          1.0,
          4.0,
          1.0,
          @gfx.new_color(1.0, 1.0, 1.0, 1.0),
          0,
        ),
      ]
    },
    on_frame=() => log.push("frame"),
    width=4,
    height=1,
  )
  assert_eq(session.ticks(), 1)
  assert_eq(log, ["update", "frame", "draw 0"])
  session.step(@core.new_input_snapshot(0.0, 0.0, 0.0, 0.0, [39]))
  session.step(@core.new_input_snapshot(0.0, 0.0, 0.0, 0.0, [39]))
  let frame = session.render()
  assert_eq(session.render().pixels, frame.pixels)
  assert_eq(log, [
    "update", "frame", "draw 0", "update", "frame", "draw 1", "update", "frame",
    "draw 2",
  ])
  assert_eq(frame.frames, 3)
  let reds = [ for column in 0..<4 => frame.pixels[column * 4] ]
  assert_eq(reds, [0, 0, 255, 0])
}
