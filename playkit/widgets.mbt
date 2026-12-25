///|
/// An invisible target such as a board cell or a card you draw yourself. `hover`,
/// `click` and `drop` report its id, and `hotkey` presses it. The return value says
/// whether the pointer is over it.
pub fn Canvas::area(
  self : Canvas,
  id : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  enabled~ : Bool = true,
  hotkey? : Key,
) -> Bool {
  let at = self.on_screen(x, y, w, h)
  guard self.spot(id, at, enabled, hotkey, false) is Some(spot) else {
    return false
  }
  self.notes.push({
    id,
    path: "canvas>area[\{self.areas}]",
    x: at.x,
    y: at.y,
    w: at.w,
    h: at.h,
    text: "",
    text_w: 0.0,
    text_h: 0.0,
    role: Area,
    focused: false,
    enabled,
    filmed: self.filming,
    covered: false,
  })
  self.areas += 1
  spot.contains(self.pointer_x, self.pointer_y)
}

///|
/// Declare what a press on this part of the screen means. Outside of the
/// picture of a camera there is nothing to press.
fn Canvas::spot(
  self : Canvas,
  id : String,
  at : Place,
  enabled : Bool,
  hotkey : Key?,
  button : Bool,
) -> Spot? {
  let at = if self.filming {
    guard self.in_picture(at) is Some(seen) else { return None }
    seen
  } else {
    at
  }
  let spot : Spot = {
    id,
    x: at.x,
    y: at.y,
    w: at.w,
    h: at.h,
    enabled,
    hotkey,
    button,
  }
  self.spots.push(spot)
  Some(spot)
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
  color? : Int32,
  size~ : Double = 1.0,
) -> Unit {
  let at = self.on_screen(x, y, w, h)
  guard self.spot(id, at, enabled, hotkey, true) is Some(spot) else { return }
  let focused = self.focus == id
  let note : Note = {
    id,
    path: "canvas>button[\{self.notes.length() - self.areas}]",
    x: at.x,
    y: at.y,
    w: at.w,
    h: at.h,
    text: label,
    text_w: text_width(label, size~) * self.scale,
    text_h: (label.split("\n").count().to_double() * 18.0 * size - 2.0 * size) *
    self.scale,
    role: Button,
    focused,
    enabled,
    filmed: self.filming,
    covered: false,
  }
  let hovered = spot.contains(self.pointer_x, self.pointer_y)
  let color = color.unwrap_or(self.theme.button)
  self.draw_button(x, y, w, h, label, color, size, {
    enabled,
    lit: hovered || focused,
    held: hovered && self.pointer_down,
    marked: selected || focused,
  })
  self.notes.push(note)
}

///|
priv struct ButtonState {
  enabled : Bool
  /// Under the pointer or focused.
  lit : Bool
  held : Bool
  /// Selected or focused.
  marked : Bool
}

///|
fn Canvas::draw_button(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  label : String,
  color : Int32,
  size : Double,
  state : ButtonState,
) -> Unit {
  let theme = self.theme
  let look = theme.button_box
  let held = state.held && state.enabled
  let y = if state.enabled && theme.depth > 0.0 {
    let side = @skin.darken(color, 0.5)
    let body = { ..look, strokes: [], marks: [], shadow: None, }
    self.box(body, x, y + theme.depth, w, h, fill=side, border=side)
    y + (if held { 2.0 } else { 0.0 })
  } else {
    y
  }
  let fill = if !state.enabled {
    theme.off
  } else if held && theme.depth <= 0.0 {
    @skin.darken(color, 0.2)
  } else if state.lit {
    // Enough to notice, not enough to drown what the game wrote on it.
    if @skin.contrast(color, 0) > 8.0 {
      @skin.darken(color, 0.08)
    } else {
      @skin.lighten(color, 0.14)
    }
  } else {
    color
  }
  let border = if state.marked {
    theme.gold
  } else if state.enabled {
    theme.rim.resolve(color, color)
  } else {
    theme.off_edge
  }
  self.box(look, x, y, w, h, fill~, border~)
  if state.marked {
    let ring = { ..look, strokes: [@skin.Stroke::new(3.0, Border)], }
    self.box({ ..ring, marks: [], }, x, y, w, h, fill~, border~)
  }
  if label != "" {
    let rows = label.split("\n").count().to_double()
    let top = y + (h - rows * 18.0 * size + 2.0 * size) / 2.0
    let color = if state.enabled { theme.on(fill) } else { theme.dim }
    self.write(x + w / 2.0, top, label, color, size, Center, 1.0) |> ignore
  }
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
    (0.0 - self.dx) / self.scale,
    (0.0 - self.dy) / self.scale,
    self.width / self.scale,
    self.height / self.scale,
    self.theme.veil,
    alpha~,
  )
  self.spots.clear()
  self.notes.clear()
  self.areas = 0
}

///|
/// Stop the buttons drawn so far from answering. Unlike after `modal`, what is
/// written on the screen can still be read.
fn Canvas::silence(self : Canvas) -> Unit {
  self.spots.clear()
  let labels = self.notes
    .filter(note => !(note.role is Area))
    .map(note => {
      ..note,
      x: note.left_edge(),
      y: note.top_edge(),
      w: note.text_w,
      h: note.text_h,
      role: Label,
      focused: false,
    })
  self.notes.clear()
  self.notes.append(labels)
  self.areas = 0
}
