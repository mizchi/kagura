///|
/// Where `x` sits in a run of text.
#derive(Eq, Debug)
pub(all) enum Align {
  Left
  Center
  Right
}

///|
/// Something the pointer can hit: a drawn button, or an invisible area.
#derive(Debug)
pub(all) struct Spot {
  id : String
  x : Double
  y : Double
  w : Double
  h : Double
  enabled : Bool
  hotkey : Key?
  button : Bool
}

///|
pub fn Spot::contains(self : Spot, x : Double, y : Double) -> Bool {
  x >= self.x && x < self.x + self.w && y >= self.y && y < self.y + self.h
}

///|
/// Geometry of one color. Fills and glyphs share the page, so color is the only
/// reason to start another.
priv struct Batch {
  color : Int32
  alpha : Double
  vertices : Array[Double]
  indices : Array[Int32]
}

///|
priv struct Note {
  id : String
  path : String
  x : Double
  y : Double
  w : Double
  h : Double
  text : String
  text_w : Double
  text_h : Double
  button : Bool
  focused : Bool
  enabled : Bool
}

///|
/// One frame's drawing, in paint order, in logical pixels.
///
/// Buttons are declared while drawing, so what the player sees and what the
/// pointer hits are the same rectangle.
pub struct Canvas {
  width : Double
  height : Double
  /// Ticks since the game started, for idle animation.
  tick : Int32
  priv pointer_x : Double
  priv pointer_y : Double
  priv pointer_down : Bool
  priv focus : String
  priv batches : Array[Batch]
  priv spots : Array[Spot]
  priv notes : Array[Note]
  priv mut dx : Double
  priv mut dy : Double
}

///|
/// A canvas with no pointer over it. The runner makes the real ones; tests use
/// this to draw a state and read its buttons back.
pub fn Canvas::new(
  width~ : Double = 960.0,
  height~ : Double = 540.0,
  tick~ : Int32 = 0,
  pointer~ : (Double, Double) = (-1.0, -1.0),
  down~ : Bool = false,
  focus~ : String = "",
) -> Canvas {
  {
    width,
    height,
    tick,
    pointer_x: pointer.0,
    pointer_y: pointer.1,
    pointer_down: down,
    focus,
    batches: [],
    spots: [],
    notes: [],
    dx: 0.0,
    dy: 0.0,
  }
}

///|
/// Buttons and areas declared so far, in paint order.
pub fn Canvas::spots(self : Canvas) -> Array[Spot] {
  self.spots
}

///|
/// Every string drawn so far, for tests.
pub fn Canvas::texts(self : Canvas) -> Array[String] {
  self.notes.map(note => note.text)
}

///|
/// Where the pointer is, in logical pixels. Negative before it first moves.
pub fn Canvas::pointer(self : Canvas) -> (Double, Double) {
  (self.pointer_x, self.pointer_y)
}

///|
/// Topmost spot under a point, enabled or not. "" when there is none.
pub fn Canvas::spot_at(self : Canvas, x : Double, y : Double) -> Spot? {
  for i = self.spots.length() - 1; i >= 0; i = i - 1 {
    if self.spots[i].contains(x, y) {
      return Some(self.spots[i])
    }
  }
  None
}

///|
/// Shift everything drawn inside `body`, spots included.
pub fn Canvas::shifted(
  self : Canvas,
  dx : Double,
  dy : Double,
  body : () -> Unit,
) -> Unit {
  let (old_x, old_y) = (self.dx, self.dy)
  self.dx += dx
  self.dy += dy
  body()
  self.dx = old_x
  self.dy = old_y
}

///|
fn Canvas::batch(self : Canvas, color : Int32, alpha : Double) -> Batch {
  if self.batches.last() is Some(last) &&
    last.color == color &&
    last.alpha == alpha {
    return last
  }
  let batch = { color, alpha, vertices: [], indices: [], }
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
  batch.vertices.push((x + self.dx) / self.width * 2.0 - 1.0)
  batch.vertices.push(1.0 - (y + self.dy) / self.height * 2.0)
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
/// Filled box with a border: the base of every window in these games.
pub fn Canvas::panel(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  fill~ : Int32 = panel_fill,
  border~ : Int32 = panel_border,
  alpha~ : Double = 1.0,
) -> Unit {
  self.rect(x, y, w, h, fill, alpha~)
  self.frame(x, y, w, h, border, alpha~)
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
  back~ : Int32 = 0x10141f,
) -> Unit {
  let ratio = ratio.max(0.0).min(1.0)
  self.rect(x, y, w, h, back)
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
/// Convex polygon, any winding.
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
  for i in 1..<(points.length() - 1) {
    batch.indices.push(base)
    batch.indices.push(base + i)
    batch.indices.push(base + i + 1)
  }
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
  let count = round_segments(radius)
  self.polygon(
    Array::makei(count, i => {
      let angle = i.to_double() / count.to_double() * @math.PI * 2.0
      (x + @math.cos(angle) * radius, y + @math.sin(angle) * radius)
    }),
    color,
    alpha~,
  )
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
  let count = round_segments(radius)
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
/// Five-pointed star, one tip up.
pub fn Canvas::star(
  self : Canvas,
  x : Double,
  y : Double,
  radius : Double,
  color : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  let corners = Array::makei(10, i => {
    let angle = (i.to_double() - 2.5) * @math.PI / 5.0
    let reach = if i % 2 == 0 { radius } else { radius * 0.42 }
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
/// Draw one tile of the shared 1-bit sheet, tinted. `tile` is `(column, row)`;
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
  color~ : Int32 = ink,
  size~ : Double = 1.0,
  align~ : Align = Left,
  alpha~ : Double = 1.0,
) -> Unit {
  if text == "" {
    return
  }
  let (left, top, w, h) = self.write(x, y, text, color, size, align, alpha)
  let index = self.notes.length()
  self.notes.push({
    id: "text_\{index}",
    path: "canvas>text[\{index}]",
    x: left + self.dx,
    y: top + self.dy,
    w,
    h,
    text,
    text_w: w,
    text_h: h,
    button: false,
    focused: false,
    enabled: true,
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
  color~ : Int32 = ink,
  size~ : Double = 1.0,
) -> Double {
  let lines = wrap(text, width, size~)
  self.text(x, y, lines.join("\n"), color~, size~)
  lines.length().to_double() * 18.0 * size
}

///|
/// An invisible target such as a board cell. `hover`, `click` and `drop` report
/// its id. The return value says whether the pointer is over it.
pub fn Canvas::area(
  self : Canvas,
  id : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  enabled~ : Bool = true,
) -> Bool {
  let spot : Spot = {
    id,
    x: x + self.dx,
    y: y + self.dy,
    w,
    h,
    enabled,
    hotkey: None,
    button: false,
  }
  self.spots.push(spot)
  spot.contains(self.pointer_x, self.pointer_y)
}

///|
/// A labelled button. Tab and Enter reach it as well as the pointer, and
/// `hotkey` presses it directly.
pub fn Canvas::button(
  self : Canvas,
  id : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  label : String,
  enabled~ : Bool = true,
  selected~ : Bool = false,
  hotkey? : Key,
  color~ : Int32 = button_fill,
  size~ : Double = 1.0,
) -> Unit {
  let spot : Spot = {
    id,
    x: x + self.dx,
    y: y + self.dy,
    w,
    h,
    enabled,
    hotkey,
    button: true,
  }
  self.spots.push(spot)
  let focused = self.focus == id
  self.notes.push({
    id,
    path: "canvas>button[\{self.notes.length()}]",
    x: spot.x,
    y: spot.y,
    w,
    h,
    text: label,
    text_w: text_width(label, size~),
    text_h: 16.0 * size,
    button: true,
    focused,
    enabled,
  })
  let hovered = spot.contains(self.pointer_x, self.pointer_y)
  let sunk = if hovered && enabled && self.pointer_down { 2.0 } else { 0.0 }
  if enabled {
    self.rect(x, y + 3.0, w, h, darken(color, 0.5))
  }
  let (fill, border) = button_colors(
    color,
    enabled~,
    lit=hovered || focused,
    marked=selected || focused,
  )
  self.rect(x, y + sunk, w, h, fill)
  let line = if selected || focused { 3.0 } else { 1.0 }
  self.frame(x, y + sunk, w, h, border, line~)
  if label != "" {
    let rows = label.split("\n").count().to_double()
    let top = y + sunk + (h - rows * 18.0 * size + 2.0 * size) / 2.0
    let color = if enabled { ink } else { dim }
    self.write(x + w / 2.0, top, label, color, size, Center, 1.0) |> ignore
  }
}

///|
/// Fill and border of a button in its present state.
fn button_colors(
  color : Int32,
  enabled~ : Bool,
  lit~ : Bool,
  marked~ : Bool,
) -> (Int32, Int32) {
  let fill = if !enabled {
    disabled_fill
  } else if lit {
    lighten(color, 0.22)
  } else {
    color
  }
  let border = if marked {
    gold
  } else if enabled {
    lighten(color, 0.4)
  } else {
    0x3a4156
  }
  (fill, border)
}

///|
/// Whether a spot drawn just now is under the pointer or has the focus, so a
/// game can explain what it does.
pub fn Canvas::points_at(self : Canvas, id : String) -> Bool {
  self.focus == id ||
  self.spots
  .iter()
  .any(spot => spot.id == id && spot.contains(self.pointer_x, self.pointer_y))
}

///|
/// Dim everything drawn so far and stop its buttons from answering. Draw the
/// dialog after this.
pub fn Canvas::modal(self : Canvas, alpha~ : Double = 0.72) -> Unit {
  self.rect(
    0.0 - self.dx,
    0.0 - self.dy,
    self.width,
    self.height,
    night,
    alpha~,
  )
  self.spots.clear()
  self.notes.clear()
}

///|
/// Turn the frame into engine draw commands.
fn Canvas::commands(
  self : Canvas,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  glyph_page.force().sync()
  let blend = @gfx.BlendMode::from_int(1)
  self.batches.map(batch => {
    @gfx.new_draw_triangles_command(
      ctx.dst,
      ctx.shader,
      [
        @gfx.new_dst_region(
          0,
          0,
          ctx.screen_w,
          ctx.screen_h,
          batch.indices.length(),
        ),
      ],
      0,
      1,
      0,
      blend,
      batch.vertices,
      batch.indices,
      [page_id],
      @renderer2d.color_to_uniform_dwords(
        @renderer2d.color_from_hex_alpha(batch.color, batch.alpha),
      ),
    )
  })
}

///|
/// What `just ui-check` reads: text extents, button rectangles and focus.
fn Canvas::ui_snapshot(self : Canvas, state : String) -> @ui.UISnapshot {
  let focus_order : Array[String] = []
  let nodes = self.notes.mapi((index, note) => {
    if note.button && note.enabled {
      focus_order.push(note.id)
    }
    let hit : @ui.UISnapshotRect = {
      left: note.x,
      top: note.y,
      width: note.w,
      height: note.h,
    }
    let measured : @ui.UITextMetrics = {
      width: note.text_w,
      height: note.text_h,
    }
    {
      ..@ui.default_ui_snapshot_node(),
      path: note.path,
      id: note.id,
      role: if note.button {
        "button"
      } else {
        "label"
      },
      left: note.x,
      top: note.y,
      width: note.w,
      height: note.h,
      z: index,
      text: if note.text == "" {
        None
      } else {
        Some(note.text)
      },
      text_measured: if note.text == "" {
        None
      } else {
        Some(measured)
      },
      focusable: note.button && note.enabled,
      focus_index: if note.button && note.enabled {
        focus_order.length() - 1
      } else {
        -1
      },
      focused: note.focused,
      hit: if note.button {
        Some(hit)
      } else {
        None
      },
    }
  })
  {
    ..@ui.default_ui_snapshot(
      screen_width=self.width,
      screen_height=self.height,
    ),
    frame: self.tick,
    state,
    nodes,
    focus_order,
  }
}
