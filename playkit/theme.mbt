///|
/// How a window sets off its title.
#derive(Eq, Debug)
pub(all) enum Head {
  Bare
  /// A band of this color behind it.
  Banner(Int32)
  /// A line of this color with a diamond under it.
  Rule(Int32)
}

///|
/// How the hint bar shows its color, which tells a warning from advice.
#derive(Eq, Debug)
pub(all) enum HintMark {
  /// A stripe down the left side.
  Stripe
  /// A pointer in front of the text.
  Arrow
  /// A round light in front of the text.
  Lamp
  /// No box: a line above the text and a pointer.
  Prompt
}

///|
/// The look of one game's interface: what its panels, windows and buttons are
/// made of. Pick one of `themes.mbt`, change what does not fit, and return it
/// from `Game::theme`.
///
/// The text colors are named after their hue. Each theme has its own shade of
/// it, dark on a light panel, that can be read on `page`, `panel`, `tip`, `well`
/// and `button`. Drawings on the board are not text on a panel: they keep the
/// constants of `colors.mbt`.
#derive(Debug)
pub(all) struct Theme {
  /// Behind everything.
  page : Int32
  /// What a window dims the screen with.
  veil : Int32
  panel : Int32
  edge : Int32
  /// Inside of a tooltip.
  tip : Int32
  /// Bottom of a gauge or an empty slot.
  well : Int32
  ink : Int32
  /// Explanations, a little quieter than what they explain.
  soft : Int32
  /// Labels and what cannot be used now.
  dim : Int32
  gold : Int32
  good : Int32
  bad : Int32
  sky : Int32
  violet : Int32
  orange : Int32
  /// Fill of a button that says nothing else.
  button : Int32
  /// The button that carries the game forward.
  go : Int32
  /// Buttons that attack or tear down.
  stop : Int32
  /// Buttons that spend something to improve.
  boost : Int32
  /// A button that cannot be pressed, and its border.
  off : Int32
  off_edge : Int32
  /// Border of a button that can.
  rim : @skin.Tone
  panel_box : @skin.Box
  window_box : @skin.Box
  button_box : @skin.Box
  /// How far a button stands out of the page. A flat one darkens when pressed.
  depth : Double
  head : Head
  hint : HintMark
}

///|
/// The color of text on a fill that the theme did not choose: its ink, or its
/// panel color where that reads better.
pub fn Theme::on(self : Theme, fill : Int32) -> Int32 {
  let text = if @skin.contrast(self.ink, fill) >=
    @skin.contrast(self.panel, fill) {
    self.ink
  } else {
    self.panel
  }
  @skin.legible(text, on=fill, ratio=4.0)
}

///|
/// A color the game chose for its board, as text or a picture on a panel of
/// this theme: darker on a light one, itself where it already reads well.
/// Pictures need a `ratio` of only 3.
pub fn Theme::legible(
  self : Theme,
  color : Int32,
  on? : Int32,
  ratio~ : Double = 4.5,
) -> Int32 {
  @skin.legible(color, on=on.unwrap_or(self.panel), ratio~)
}

///|
/// Fill of a small box inside a panel, for rows and cards.
pub fn Theme::inset(self : Theme) -> Int32 {
  @skin.mix(self.panel, self.well, 0.5)
}

///|
/// Draw a `@skin.Box`. `panel` and `button` do this with the theme's own.
pub fn Canvas::box(
  self : Canvas,
  look : @skin.Box,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  fill~ : Int32,
  border~ : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  if alpha >= 0.8 && w > 8.0 && h > 8.0 {
    self.cover(x + self.dx, y + self.dy, w, h)
  }
  for shape in cut(look, { w, h, fill, border, alpha, }) {
    let batch = self.batch(shape.color, shape.alpha)
    let base = batch.vertices.length() / 4
    if base == 0 {
      batch.vertices.reserve_capacity(shape.points.length() * 2)
      batch.indices.reserve_capacity(shape.triangles.length())
    }
    for i in 0..<(shape.points.length() / 2) {
      let (u, v) = (shape.points[i * 2], shape.points[i * 2 + 1])
      self.vertex(batch, x + u, y + v, white_uv, white_uv)
    }
    for index in shape.triangles {
      batch.indices.push(base + index)
    }
  }
}

///|
/// Everything but its look that a box's triangles depend on.
#derive(Eq, Hash)
priv struct Cut {
  w : Double
  h : Double
  fill : Int32
  border : Int32
  alpha : Double
}

///|
/// Boxes drawn before, with their corner at 0, 0. A game draws at least once a
/// step and nearly every box is the same as last time, while working out its
/// stitches takes longer than the rest of the drawing.
let cuts : Map[Cut, Array[(@skin.Box, Array[@skin.Shape])]] = Map([])

///|
/// Sizes to remember before starting over, so that a box that grows and shrinks
/// does not fill the memory.
let cuts_kept : Int32 = 1024

///|
fn cut(look : @skin.Box, size : Cut) -> Array[@skin.Shape] {
  let known = match cuts.get(size) {
    Some(known) => known
    None => {
      if cuts.length() >= cuts_kept {
        cuts.clear()
      }
      let known = []
      cuts[size] = known
      known
    }
  }
  for entry in known {
    // Most looks are constants of a theme, so the same object comes back.
    if physical_equal(entry.0, look) || entry.0 == look {
      return entry.1
    }
  }
  let { w, h, fill, border, alpha, } = size
  let shapes = look.shapes(0.0, 0.0, w, h, fill~, border~, alpha~)
  if known.length() >= 8 {
    known.clear()
  }
  known.push((look, shapes))
  shapes
}

///|
/// Filled box with a border: the base of every panel in these games.
pub fn Canvas::panel(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  fill? : Int32,
  border? : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  let theme = self.theme
  self.box(
    theme.panel_box,
    x,
    y,
    w,
    h,
    fill=fill.unwrap_or(theme.panel),
    border=border.unwrap_or(theme.edge),
    alpha~,
  )
}
