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
  let spot : Spot = {
    id,
    x: x + self.dx,
    y: y + self.dy,
    w,
    h,
    enabled,
    hotkey,
    button: false,
  }
  self.spots.push(spot)
  self.notes.push({
    id,
    path: "canvas>area[\{self.areas}]",
    x: spot.x,
    y: spot.y,
    w,
    h,
    text: "",
    text_w: 0.0,
    text_h: 0.0,
    role: Area,
    focused: false,
    enabled,
    covered: false,
  })
  self.areas += 1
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
  let note : Note = {
    id,
    path: "canvas>button[\{self.notes.length() - self.areas}]",
    x: spot.x,
    y: spot.y,
    w,
    h,
    text: label,
    text_w: text_width(label, size~),
    text_h: label.split("\n").count().to_double() * 18.0 * size - 2.0 * size,
    role: Button,
    focused,
    enabled,
    covered: false,
  }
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
  self.notes.push(note)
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
  self.areas = 0
}
