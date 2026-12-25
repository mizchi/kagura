///|
/// Shift everything drawn inside `body`, spots included.
pub fn Canvas::shifted(
  self : Canvas,
  dx : Double,
  dy : Double,
  body : () -> Unit,
) -> Unit {
  self.placed(dx, dy, 1.0, body)
}

///|
/// Move what `body` draws, and make it larger around its own 0, 0.
fn Canvas::placed(
  self : Canvas,
  dx : Double,
  dy : Double,
  scale : Double,
  body : () -> Unit,
) -> Unit {
  let (old_x, old_y, old_scale) = (self.dx, self.dy, self.scale)
  self.dx += dx * old_scale
  self.dy += dy * old_scale
  self.scale *= scale
  body()
  self.dx = old_x
  self.dy = old_y
  self.scale = old_scale
}

///|
/// A rectangle on the screen.
priv struct Place {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
/// Where a part of the drawing is on the screen.
fn Canvas::on_screen(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Place {
  {
    x: x * self.scale + self.dx,
    y: y * self.scale + self.dy,
    w: w * self.scale,
    h: h * self.scale,
  }
}

///|
/// The part of it that a player can see, or None when that is nothing.
fn Canvas::in_picture(self : Canvas, at : Place) -> Place? {
  let (x, y) = (at.x.max(0.0), at.y.max(0.0))
  let w = (at.x + at.w).min(self.width) - x
  let h = (at.y + at.h).min(self.height) - y
  if w > 0.0 && h > 0.0 {
    Some({ x, y, w, h, })
  } else {
    None
  }
}

///|
fn Canvas::batch(
  self : Canvas,
  color : Int32,
  alpha : Double,
  page~ : Int32 = page_id,
) -> Batch {
  if self.batches.last() is Some(last) &&
    last.page == page &&
    last.color == color &&
    last.alpha == alpha {
    return last
  }
  let batch : Batch = {
    page,
    color,
    alpha,
    prepare: None,
    vertices: [],
    indices: [],
  }
  self.batches.push(batch)
  batch
}

///|
fn Canvas::vertex(
  self : Canvas,
  batch : Batch,
  x : Double,
  y : Double,
  u : Double,
  v : Double,
) -> Unit {
  let x = x * self.scale + self.dx
  let y = y * self.scale + self.dy
  batch.vertices.push(x / self.width * 2.0 - 1.0)
  batch.vertices.push(1.0 - y / self.height * 2.0)
  batch.vertices.push(u)
  batch.vertices.push(v)
}

///|
fn Canvas::quad(
  self : Canvas,
  batch : Batch,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  u0 : Double,
  v0 : Double,
  u1 : Double,
  v1 : Double,
) -> Unit {
  let base = batch.vertices.length() / 4
  self.vertex(batch, x, y, u0, v0)
  self.vertex(batch, x + w, y, u1, v0)
  self.vertex(batch, x + w, y + h, u1, v1)
  self.vertex(batch, x, y + h, u0, v1)
  for i in [0, 1, 2, 0, 2, 3] {
    batch.indices.push(base + i)
  }
}

///|
/// Show a picture of your own: pixels given to
/// `@hooks.register_source_image_rgba8(id, ..)`, or an image that the commands
/// from `prepare` render. This is where any engine package that returns draw
/// commands meets the canvas; `stage` draws 3D through it. Ids from 7000 to
/// 7199 belong to playkit.
pub fn Canvas::picture(
  self : Canvas,
  id : Int32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  tint~ : Int32 = 0xffffff,
  alpha~ : Double = 1.0,
  prepare? : (@engine.EngineContext) -> Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  let batch : Batch = {
    page: id,
    color: tint,
    alpha,
    prepare,
    vertices: [],
    indices: [],
  }
  self.batches.push(batch)
  self.quad(batch, x, y, w, h, 0.0, 0.0, 1.0, 1.0)
}

///|
/// Center of the page's white cell.
let white_uv : Double = 9.0 / 512.0

///|
pub fn Canvas::rect(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  color : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  if w <= 0.0 || h <= 0.0 || alpha <= 0.0 {
    return
  }
  if alpha >= 0.8 {
    self.cover(x, y, w, h)
  }
  self.quad(
    self.batch(color, alpha),
    x,
    y,
    w,
    h,
    white_uv,
    white_uv,
    white_uv,
    white_uv,
  )
}

///|
/// Outline drawn inside the rectangle.
pub fn Canvas::frame(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  color : Int32,
  line~ : Double = 2.0,
  alpha~ : Double = 1.0,
) -> Unit {
  self.rect(x, y, w, line, color, alpha~)
  self.rect(x, y + h - line, w, line, color, alpha~)
  self.rect(x, y + line, line, h - line * 2.0, color, alpha~)
  self.rect(x + w - line, y + line, line, h - line * 2.0, color, alpha~)
}

///|
/// Horizontal gauge. `ratio` is clamped to 0..1.
pub fn Canvas::bar(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  ratio : Double,
  color : Int32,
  back? : Int32,
) -> Unit {
  let ratio = ratio.max(0.0).min(1.0)
  self.rect(x, y, w, h, back.unwrap_or(self.theme.well))
  self.rect(x, y, w * ratio, h, color)
}

///|
pub fn Canvas::line(
  self : Canvas,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  color : Int32,
  width~ : Double = 2.0,
  alpha~ : Double = 1.0,
) -> Unit {
  let (dx, dy) = (x1 - x0, y1 - y0)
  let length = (dx * dx + dy * dy).sqrt()
  if length < 0.001 {
    return
  }
  let nx = 0.0 - dy / length * width / 2.0
  let ny = dx / length * width / 2.0
  self.polygon(
    [
      (x0 + nx, y0 + ny),
      (x1 + nx, y1 + ny),
      (x1 - nx, y1 - ny),
      (x0 - nx, y0 - ny),
    ],
    color,
    alpha~,
  )
}

///|
/// Fill a closed outline that does not cross itself. Dents are fine.
pub fn Canvas::polygon(
  self : Canvas,
  points : Array[(Double, Double)],
  color : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  if points.length() < 3 || alpha <= 0.0 {
    return
  }
  let batch = self.batch(color, alpha)
  let base = batch.vertices.length() / 4
  for point in points {
    self.vertex(batch, point.0, point.1, white_uv, white_uv)
  }
  let outline = points.map(point => @vector.Vec2::new(point.0, point.1))
  for index in @vector.triangulate(outline) {
    batch.indices.push(base + index)
  }
}

///|
/// An arrow ending with its tip at `x1`, `y1`.
pub fn Canvas::arrow(
  self : Canvas,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  color : Int32,
  width~ : Double = 4.0,
  alpha~ : Double = 1.0,
) -> Unit {
  let (dx, dy) = (x1 - x0, y1 - y0)
  let length = (dx * dx + dy * dy).sqrt()
  if length <= 0.0 {
    return
  }
  let (dx, dy) = (dx / length, dy / length)
  let head = (width * 3.0).min(length)
  let (x, y) = (x1 - dx * head, y1 - dy * head)
  self.line(x0, y0, x, y, color, width~, alpha~)
  let wide = head * 0.7
  self.polygon(
    [(x1, y1), (x - dy * wide, y + dx * wide), (x + dy * wide, y - dx * wide)],
    color,
    alpha~,
  )
}

///|
fn round_segments(radius : Double) -> Int32 {
  (radius / 2.0).to_int().max(12).min(48)
}

///|
pub fn Canvas::circle(
  self : Canvas,
  x : Double,
  y : Double,
  radius : Double,
  color : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  if alpha <= 0.0 {
    return
  }
  let batch = self.batch(color, alpha)
  let count = round_segments(radius * self.scale)
  let base = batch.vertices.length() / 4
  for i in 0..<count {
    let angle = i.to_double() / count.to_double() * @math.PI * 2.0
    let (cx, cy) = (@math.cos(angle), @math.sin(angle))
    self.vertex(batch, x + cx * radius, y + cy * radius, white_uv, white_uv)
  }
  for i in 1..<(count - 1) {
    batch.indices.push(base)
    batch.indices.push(base + i)
    batch.indices.push(base + i + 1)
  }
}

///|
pub fn Canvas::ring(
  self : Canvas,
  x : Double,
  y : Double,
  radius : Double,
  color : Int32,
  width~ : Double = 2.0,
  alpha~ : Double = 1.0,
) -> Unit {
  let batch = self.batch(color, alpha)
  let count = round_segments(radius * self.scale)
  let base = batch.vertices.length() / 4
  for i in 0..<count {
    let angle = i.to_double() / count.to_double() * @math.PI * 2.0
    let (cx, cy) = (@math.cos(angle), @math.sin(angle))
    self.vertex(batch, x + cx * radius, y + cy * radius, white_uv, white_uv)
    self.vertex(
      batch,
      x + cx * (radius - width),
      y + cy * (radius - width),
      white_uv,
      white_uv,
    )
  }
  for i in 0..<count {
    let a = base + i * 2
    let b = base + (i + 1) % count * 2
    for index in [a, a + 1, b, b, a + 1, b + 1] {
      batch.indices.push(index)
    }
  }
}

///|
/// Five-pointed star, one tip up. `inner` is how far out the corners between
/// the tips are, as a share of the radius.
pub fn Canvas::star(
  self : Canvas,
  x : Double,
  y : Double,
  radius : Double,
  color : Int32,
  inner~ : Double = 0.42,
  alpha~ : Double = 1.0,
) -> Unit {
  let corners = Array::makei(10, i => {
    let angle = (i.to_double() - 2.5) * @math.PI / 5.0
    let reach = if i % 2 == 0 { radius } else { radius * inner }
    (x + @math.cos(angle) * reach, y + @math.sin(angle) * reach)
  })
  // Triangles from the middle, since the outline is not convex.
  for i, corner in corners {
    self.polygon([(x, y), corner, corners[(i + 1) % 10]], color, alpha~)
  }
}

///|
fn Canvas::glyph(
  self : Canvas,
  key : Int32,
  x : Double,
  y : Double,
  size : Double,
  color : Int32,
  alpha : Double,
  flip~ : Bool = false,
) -> Unit {
  guard glyph_page.force().cell(key) is Some(cell) else { return }
  let left = (cell % cells_per_row * cell_size + 1).to_double()
  let top = (cell / cells_per_row * cell_size + 1).to_double()
  let page = page_size.to_double()
  let (u0, u1) = if flip {
    ((left + 16.0) / page, left / page)
  } else {
    (left / page, (left + 16.0) / page)
  }
  self.quad(
    self.batch(color, alpha),
    x,
    y,
    16.0 * size,
    16.0 * size,
    u0,
    top / page,
    u1,
    (top + 16.0) / page,
  )
}

///|
/// Draw one tile of the shared 1-bit sheet, tinted, from its top left corner. It
/// is 16 pixels wide times `size`. `tile` is `(column, row)`;
/// `scripts/tile-sheet.py` renders a labelled index of all 1078.
pub fn Canvas::tile(
  self : Canvas,
  tile : (Int32, Int32),
  x : Double,
  y : Double,
  color : Int32,
  size~ : Double = 2.0,
  alpha~ : Double = 1.0,
  flip~ : Bool = false,
) -> Unit {
  self.glyph(
    tile_base + tile.1 * tiles_per_row + tile.0,
    x,
    y,
    size,
    color,
    alpha,
    flip~,
  )
}

///|
fn Canvas::write(
  self : Canvas,
  x : Double,
  y : Double,
  text : String,
  color : Int32,
  size : Double,
  align : Align,
  alpha : Double,
) -> (Double, Double, Double, Double) {
  let mut row = 0
  let mut left = x
  let mut widest = 0.0
  for line in text.split("\n") {
    let line = line.to_owned()
    let width = text_width(line, size~)
    let mut at = match align {
      Left => x
      Center => x - width / 2.0
      Right => x - width
    }
    if width > widest {
      widest = width
      left = at
    }
    let top = y + row.to_double() * (18.0 * size)
    for ch in line {
      if ch != ' ' && ch != '\u{3000}' {
        self.glyph(ch.to_int(), at, top, size, color, alpha)
      }
      at += char_width(ch) * size
    }
    row += 1
  }
  (left, y, widest, row.to_double() * 18.0 * size - 2.0 * size)
}

///|
/// Text whose line box is 16 px times `size`; `y` is its top. Keep `size` an
/// integer so the pixels stay square.
pub fn Canvas::text(
  self : Canvas,
  x : Double,
  y : Double,
  text : String,
  color? : Int32,
  size~ : Double = 1.0,
  align~ : Align = Left,
  alpha~ : Double = 1.0,
) -> Unit {
  if text == "" {
    return
  }
  let color = color.unwrap_or(self.theme.ink)
  let (left, top, w, h) = self.write(x, y, text, color, size, align, alpha)
  self.label(text, left, top, w, h)
}

///|
/// Tell tests and tools what a text says and where it is.
fn Canvas::label(
  self : Canvas,
  text : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let at = self.on_screen(x, y, w, h)
  if self.filming && self.in_picture(at) is None {
    return
  }
  // Areas do not count, so a board coming up does not rename the labels.
  let index = self.notes.length() - self.areas
  self.notes.push({
    id: "text_\{index}",
    path: "canvas>text[\{index}]",
    x: at.x,
    y: at.y,
    w: at.w,
    h: at.h,
    text,
    text_w: at.w,
    text_h: at.h,
    role: Label,
    focused: false,
    enabled: true,
    filmed: self.filming,
    covered: false,
  })
}

///|
/// Text wrapped to `width`. Returns the height it used.
pub fn Canvas::paragraph(
  self : Canvas,
  x : Double,
  y : Double,
  width : Double,
  text : String,
  color? : Int32,
  size~ : Double = 1.0,
) -> Double {
  let lines = wrap(text, width, size~)
  self.text(x, y, lines.join("\n"), color?, size~)
  lines.length().to_double() * 18.0 * size
}
