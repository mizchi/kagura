///|
/// Draw a box from `mizchi/kagura_ui/skin`: a panel with cut corners, stitches,
/// rivets and so on, in place of the plain rectangle of `Panel`.
pub fn HudContext::draw_box(
  self : HudContext,
  cmds : Array[@gfx.DrawTrianglesCommand],
  look : @skin.Box,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  fill~ : Int32,
  border~ : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  let frame = self.render_frame()
  for shape in look.shapes(x, y, w, h, fill~, border~, alpha~) {
    let vertices : Array[Double] = []
    for i in 0..<(shape.points.length() / 2) {
      vertices.push(shape.points[i * 2] / self.screen_w * 2.0 - 1.0)
      vertices.push(1.0 - shape.points[i * 2 + 1] / self.screen_h * 2.0)
      vertices.push(0.0)
      vertices.push(0.0)
    }
    @renderer2d.append_primitive_batch(
      cmds,
      frame,
      vertices,
      shape.triangles,
      hex_color(shape.color, alpha=shape.alpha),
    )
  }
}
