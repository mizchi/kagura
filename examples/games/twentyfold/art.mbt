///|
/// The pictures, in the order `page_files` lists them, then the backdrops.
let pages : Array[@kit.Sheet] = page_files.map(file => {
  @kit.Sheet::new("assets/" + file.0, file.1, file.2)
})

///|
/// How many of the pages hold figures. Icons are counted from the next one.
let figure_pages : Int32 = page_files
  .filter(file => file.0.has_prefix("units"))
  .length()

///|
fn backdrop(name : String) -> @kit.Sheet {
  @kit.Sheet::new("assets/\{name}.jpg", 960, 540)
}

///|
let title_picture : @kit.Sheet = backdrop("bg_title")

///|
let map_picture : @kit.Sheet = backdrop("bg_map")

///|
/// The ground of each floor.
let grounds : Array[@kit.Sheet] = [
  backdrop("bg_mine"),
  backdrop("bg_crypt"),
  backdrop("bg_forge"),
]

///|
/// One picture for each story, four to a row.
let story_pictures : @kit.Sheet = @kit.Sheet::new(
  "assets/events.jpg", 1024, 572,
)

///|
let sheets : Array[@kit.Sheet] = [
  ..pages, title_picture, map_picture, ..grounds, story_pictures,
]

///|
let screen_w : Double = 1280.0

///|
let screen_h : Double = 720.0

///|
/// Text on paper.
let bark : Int32 = 0x3a2618

///|
/// Less important text on paper.
let twig : Int32 = 0x765a40

///|
let cream : Int32 = 0xfff3d6

///|
/// Less important text on wood.
let straw : Int32 = 0xd9bf94

///|
let paper : Int32 = 0xf4e6c4

///|
let paper_shade : Int32 = 0xe3cda0

///|
let paper_line : Int32 = 0xb58a52

///|
let wood : Int32 = 0x5b3b26

///|
let dark_wood : Int32 = 0x2e1c13

///|
let honey : Int32 = 0xffcf5a

///|
let leaf : Int32 = 0x4f8a3f

///|
let berry : Int32 = 0xb8402f

///|
let sea : Int32 = 0x2f7390

///|
/// Colors on dark ground, for numbers that rise from the board.
let mint : Int32 = 0xa4f08a

///|
let coral : Int32 = 0xff8d78

///|
fn tier_color(tier : Int32) -> Int32 {
  match tier {
    1 => 0x8f7b63
    2 => 0x5c9148
    3 => 0x3f7fb5
    4 => 0x9355b8
    _ => 0xd08a1e
  }
}

///|
fn school_color(school : @sim.School) -> Int32 {
  match school {
    Steel => 0xf2ead8
    Fire => 0xff9445
    Frost => 0x9be4ff
    Holy => 0xffe792
    Shadow => 0xb58ae6
    Arcane => 0xf09bff
    Nature => 0xa6e07a
  }
}

///|
/// Icons follow each other on their sheet: items, three signs, relics, emblems.
let gold_icon : Int32 = 27

///|
let fate_icon : Int32 = 28

///|
let xp_icon : Int32 = 29

///|
fn relic_icon(relic : Int32) -> Int32 {
  30 + relic
}

///|
fn trait_icon(kind : @sim.Trait) -> Int32 {
  54 + kind.index()
}

///|
fn place_icon(place : @sim.Place) -> Int32 {
  match place {
    Fight => 69
    Elite => 70
    Treasure => 71
    Camp => 72
    Event => 73
    Merchant => 74
    Boss => 75
  }
}

///|
let die_icon : Int32 = 76

///|
let stairs_icon : Int32 = 77

///|
let logo_icon : Int32 = 78

///|
/// An icon in a square, by its top left corner. Emblems are white, for `tint`.
fn icon(
  canvas : @kit.Canvas,
  index : Int32,
  x : Double,
  y : Double,
  size : Double,
  tint~ : Int32 = 0xffffff,
  alpha~ : Double = 1.0,
) -> Unit {
  let (page, left, top, w, h, _) = icon_places[index]
  canvas.image(
    pages[figure_pages + page],
    (left.to_double(), top.to_double(), w.to_double(), h.to_double()),
    x,
    y,
    size,
    size * h.to_double() / w.to_double(),
    tint~,
    alpha~,
  )
}

///|
/// Which picture of a figure to show.
priv enum Pose {
  Idle
  Strike
}

///|
/// How a figure is drawn, besides where.
priv struct Look {
  scale : Double
  /// Mirrored, to look to the left.
  left : Bool
  /// Taller than 1 is stretched, less is squashed.
  tall : Double
  turn : Double
  tint : Int32
  alpha : Double
}

///|
let plain : Look = {
  scale: 0.66,
  left: false,
  tall: 1.0,
  turn: 0.0,
  tint: 0xffffff,
  alpha: 1.0,
}

///|
/// A figure standing at a point.
fn stand(
  canvas : @kit.Canvas,
  place : (Int32, Int32, Int32, Int32, Int32, Int32),
  x : Double,
  y : Double,
  look~ : Look = plain,
) -> Unit {
  let (page, left, top, w, h, foot) = place
  let wide = w.to_double() * look.scale * (2.0 - look.tall)
  let high = h.to_double() * look.scale * look.tall
  let share = foot.to_double() / w.to_double()
  let share = if look.left { 1.0 - share } else { share }
  canvas.image(
    pages[page],
    (left.to_double(), top.to_double(), w.to_double(), h.to_double()),
    x - wide * share,
    y - high,
    wide,
    high,
    flip=look.left,
    turn=look.turn,
    pivot=(share, 1.0),
    tint=look.tint,
    alpha=look.alpha,
  )
}

///|
fn figure(
  kind : Int32,
  pose : Pose,
) -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  match pose {
    Idle => idle_places[kind]
    Strike => strike_places[kind]
  }
}

///|
/// Height of a figure at a scale, for what floats above it.
fn figure_height(kind : Int32, scale : Double) -> Double {
  idle_places[kind].4.to_double() * scale
}

///|
/// The upper part of a figure in a frame, cut at its lower edge.
fn bust(
  canvas : @kit.Canvas,
  kind : Int32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  tint~ : Int32 = 0xffffff,
) -> Unit {
  let (page, left, top, pw, ph, _) = idle_places[kind]
  let (pw, ph) = (pw.to_double(), ph.to_double())
  // A little of the figure is lost below, never at the sides.
  let scale = (w / pw).min(h / ph * 1.45)
  let shown = (h / scale).min(ph)
  canvas.image(
    pages[page],
    (left.to_double(), top.to_double(), pw, shown),
    x + (w - pw * scale) / 2.0,
    y + h - shown * scale,
    pw * scale,
    shown * scale,
    tint~,
  )
}

///|
/// A backdrop over the whole screen, moved up by `up` pixels.
fn ground(
  canvas : @kit.Canvas,
  picture : @kit.Sheet,
  up~ : Double = 0.0,
) -> Unit {
  canvas.rect(0.0, 0.0, screen_w, screen_h, 0x20140e)
  canvas.image(
    picture,
    (0.0, 0.0, 960.0, 540.0),
    0.0,
    0.0 - up,
    screen_w,
    screen_h,
  )
}

///|
/// A soft shadow on the ground.
fn shadow(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  alpha~ : Double = 0.28,
) -> Unit {
  canvas.polygon(
    Array::makei(14, i => {
      let angle = i.to_double() / 14.0 * @math.PI * 2.0
      (x + @math.cos(angle) * w / 2.0, y + @math.sin(angle) * w * 0.17)
    }),
    0x1a0f08,
    alpha~,
  )
}

///|
/// A sheet of paper with a drawn edge: most windows of this game.
fn page(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  fill~ : Int32 = paper,
  edge~ : Int32 = paper_line,
) -> Unit {
  canvas.rect(x + 3.0, y + 5.0, w, h, 0x140b06, alpha=0.4)
  canvas.rect(x + 2.0, y, w - 4.0, h, dark_wood)
  canvas.rect(x, y + 2.0, w, h - 4.0, dark_wood)
  canvas.rect(x + 2.0, y + 2.0, w - 4.0, h - 4.0, edge)
  canvas.rect(x + 4.0, y + 4.0, w - 8.0, h - 8.0, fill)
  canvas.rect(x + 4.0, y + h - 8.0, w - 8.0, 4.0, @kit.darken(fill, 0.08))
}

///|
/// A board of dark wood, for bars and shelves.
fn plank(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  alpha~ : Double = 1.0,
) -> Unit {
  canvas.rect(x, y, w, h, dark_wood, alpha~)
  canvas.rect(x + 2.0, y + 2.0, w - 4.0, h - 4.0, wood, alpha~)
  canvas.rect(x + 2.0, y + 2.0, w - 4.0, 2.0, 0x83593a, alpha~)
  let mut line = y + 18.0
  while line < y + h - 8.0 {
    canvas.rect(x + 2.0, line, w - 4.0, 1.0, 0x4c301e, alpha~)
    line += 17.0
  }
}

///|
/// A carved button. Its art lies over the one of the kit, which keeps the
/// focus, the keys and the pressed look.
fn knob(
  canvas : @kit.Canvas,
  id : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  label : String,
  enabled~ : Bool = true,
  selected~ : Bool = false,
  hotkey? : @kit.Key,
  color~ : Int32 = 0x8a5a30,
  size~ : Double = 1.0,
) -> Unit {
  canvas.button(id, x, y, w, h, "", enabled~, selected~, hotkey?, color~)
  let lit = canvas.points_at(id) && enabled
  let fill = if !enabled {
    0x9b8a72
  } else if lit {
    @kit.lighten(color, 0.16)
  } else {
    color
  }
  canvas.rect(x, y, w, h, dark_wood)
  canvas.rect(x + 2.0, y + 2.0, w - 4.0, h - 4.0, @kit.lighten(fill, 0.28))
  canvas.rect(x + 3.0, y + 4.0, w - 6.0, h - 7.0, fill)
  if selected || lit {
    canvas.frame(x, y, w, h, honey, line=if selected { 3.0 } else { 2.0 })
  }
  if label != "" {
    let rows = label.split("\n").count().to_double()
    canvas.text(
      x + w / 2.0,
      y + (h - rows * 18.0 * size + 2.0 * size) / 2.0,
      label,
      size~,
      align=Center,
      color=if enabled { cream } else { 0x5e4f3d },
    )
  }
}

///|
/// A slip of paper explaining what the pointer is over, kept on the screen.
fn slip(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  title : String,
  body : String,
  color~ : Int32 = berry,
  width~ : Double = 280.0,
) -> Unit {
  let lines = @kit.wrap(body, width - 28.0)
  let h = 44.0 + lines.length().to_double() * 18.0
  let x = x.min(screen_w - width - 8.0).max(8.0)
  let y = y.min(screen_h - h - 8.0).max(8.0)
  page(canvas, x, y, width, h)
  canvas.text(x + 14.0, y + 11.0, title, color~)
  canvas.text(x + 14.0, y + 32.0, lines.join("\n"), color=bark)
}

///|
/// A row of small stars, centered.
fn stars(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  count : Int32,
  radius~ : Double = 6.0,
) -> Unit {
  let step = radius * 1.9
  let first = x - step * (count - 1).to_double() / 2.0
  for i in 0..<count {
    let at = first + step * i.to_double()
    canvas.star(at, y, radius + 2.0, dark_wood, inner=0.55)
    canvas.star(at, y, radius, honey, inner=0.5)
  }
}

///|
/// A twenty-sided die, seen on its corner. `turn` is in radians.
fn die(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  radius : Double,
  face : String,
  turn~ : Double = 0.0,
  color~ : Int32 = 0xe9b949,
) -> Unit {
  if radius < 26.0 {
    // Too small for facets: the number has to be read.
    small_die(canvas, x, y, radius, face, color)
    return
  }
  let at = (angle : Double, reach : Double) => {
    let angle = angle * @math.PI / 3.0 - @math.PI / 2.0 + turn
    (
      x + @math.cos(angle) * radius * reach,
      y + @math.sin(angle) * radius * reach,
    )
  }
  let outer = Array::makei(6, i => at(i.to_double(), 1.0))
  // The face toward us is a triangle with its tips between two corners.
  let inner = Array::makei(3, i => at(i.to_double() * 2.0, 0.62))
  canvas.polygon(
    Array::makei(6, i => at(i.to_double(), 1.0 + 4.0 / radius)),
    dark_wood,
  )
  for i in 0..<6 {
    let next = (i + 1) % 6
    let near = inner[(i + 1) / 2 % 3]
    canvas.polygon(
      [outer[i], outer[next], near],
      @kit.darken(color, [0.02, 0.16, 0.34, 0.42, 0.24, 0.08][i]),
    )
  }
  for i in 0..<3 {
    canvas.polygon(
      [inner[i], outer[i * 2 + 1], inner[(i + 1) % 3]],
      @kit.darken(color, [0.1, 0.3, 0.14][i]),
    )
  }
  canvas.polygon(inner, @kit.lighten(color, 0.3))
  for i in 0..<3 {
    let (a, b) = (inner[i], inner[(i + 1) % 3])
    canvas.line(a.0, a.1, b.0, b.1, 0x8a5a1c, width=(radius / 24.0).max(1.0))
  }
  if face != "" {
    let size = (radius / 22.0).floor().max(1.0)
    canvas.text(
      x,
      y - 8.0 * size + radius * 0.02,
      face,
      size~,
      align=Center,
      color=bark,
    )
  }
}

///|
fn small_die(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  radius : Double,
  face : String,
  color : Int32,
) -> Unit {
  let ring = (reach : Double) => {
    Array::makei(6, i => {
      let angle = i.to_double() * @math.PI / 3.0 - @math.PI / 2.0
      (x + @math.cos(angle) * reach, y + @math.sin(angle) * reach)
    })
  }
  canvas.polygon(ring(radius + 2.0), dark_wood)
  canvas.polygon(ring(radius), @kit.darken(color, 0.22))
  canvas.polygon(ring(radius - 3.0), @kit.lighten(color, 0.3))
  canvas.text(x, y - 8.0, face, align=Center, color=bark)
}

///|
/// A gauge with a drawn edge.
fn gauge(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  ratio : Double,
  color : Int32,
) -> Unit {
  canvas.rect(x - 1.0, y - 1.0, w + 2.0, h + 2.0, dark_wood)
  canvas.bar(x, y, w, h, ratio, color, back=0x4d3a2c)
}
