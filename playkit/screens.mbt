///|
/// Open an empty window: dim and disable what is behind it, and draw its box.
/// It is centered, unless `y` says how far down it goes. `dim` runs from 0, the
/// game as it was, to 1, black. Returns its top left corner.
pub fn open_box(
  canvas : Canvas,
  w : Double,
  h : Double,
  y? : Double,
  border~ : Int32 = panel_border,
  dim~ : Double = 0.72,
) -> (Double, Double) {
  canvas.modal(alpha=dim)
  let x = (canvas.width - w) / 2.0
  let y = y.unwrap_or(((canvas.height - h) / 2.0).round())
  canvas.panel(x, y, w, h, border~)
  (x, y)
}

///|
/// `open_box` with a title in the middle of its top.
pub fn window(
  canvas : Canvas,
  w : Double,
  h : Double,
  title : String,
  y? : Double,
  color~ : Int32 = gold,
  border~ : Int32 = color,
  head~ : Double = 22.0,
  dim~ : Double = 0.72,
) -> (Double, Double) {
  let (x, y) = open_box(canvas, w, h, y?, border~, dim~)
  canvas.text(
    canvas.width / 2.0,
    y + head,
    title,
    size=2.0,
    align=Center,
    color~,
  )
  (x, y)
}

///|
/// One illustrated line of a title card.
pub(all) struct Step {
  icon : (Int32, Int32)
  color : Int32
  text : String
}

///|
/// The first screen: what the goal is, and at most four things to know before
/// playing. Everything else belongs in `hint_bar`, when it first matters.
///
/// Dims whatever was drawn, so draw the board first. The button is `start`.
pub fn title_card(
  canvas : Canvas,
  title~ : String,
  goal~ : String,
  steps~ : Array[Step],
  controls~ : String,
  start~ : String = "はじめる",
) -> Unit {
  let w = 660.0
  let texts = steps.map(step => wrap(step.text, w - 130.0))
  let rows = texts.fold(init=0.0, (sum, lines) => {
    sum + (lines.length().to_double() * 18.0).max(32.0) + 12.0
  })
  let goal_lines = wrap(goal, w - 60.0).length().to_double()
  let h = 196.0 + goal_lines * 18.0 + rows
  let (x, y) = window(canvas, w, h, title, border=panel_border)
  canvas.paragraph(x + 30.0, y + 70.0, w - 60.0, goal) |> ignore
  let mut top = y + 86.0 + goal_lines * 18.0
  for i, step in steps {
    canvas.tile(step.icon, x + 34.0, top, step.color)
    let lines = texts[i]
    let tall = lines.length().to_double() * 18.0
    canvas.text(
      x + 84.0,
      top + ((32.0 - tall) / 2.0).max(0.0) + 1.0,
      lines.join("\n"),
    )
    top += tall.max(32.0) + 12.0
  }
  canvas.text(canvas.width / 2.0, top + 2.0, controls, align=Center, color=dim)
  canvas.button(
    "start",
    canvas.width / 2.0 - 110.0,
    top + 32.0,
    220.0,
    44.0,
    start + "  [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
}

///|
/// The last screen: what happened, and why, in the player's terms. Buttons are
/// `retry` and, when `next` is given, `next`.
pub fn result_card(
  canvas : Canvas,
  won~ : Bool,
  title~ : String,
  lines~ : Array[String],
  retry~ : String = "もう一度",
  next? : String,
) -> Unit {
  let w = 560.0
  let body = lines.map(line => wrap(line, w - 60.0)).flatten()
  let h = 168.0 + body.length().to_double() * 22.0
  let color = if won { gold } else { bad }
  let (x, y) = window(canvas, w, h, title, color~, head=24.0)
  for i, line in body {
    canvas.text(
      canvas.width / 2.0,
      y + 76.0 + i.to_double() * 22.0,
      line,
      align=Center,
    )
  }
  let top = y + h - 66.0
  match next {
    Some(next) => {
      canvas.button("retry", x + 60.0, top, 200.0, 42.0, retry)
      canvas.button(
        "next",
        x + w - 260.0,
        top,
        200.0,
        42.0,
        next + "  [Enter]",
        hotkey=Enter,
        color=0x3c7a4e,
      )
    }
    None =>
      canvas.button(
        "retry",
        canvas.width / 2.0 - 110.0,
        top,
        220.0,
        42.0,
        retry + "  [Enter]",
        hotkey=Enter,
        color=0x3c7a4e,
      )
  }
}

///|
/// The line that always answers "what do I do now?". One or two lines of text.
pub fn hint_bar(
  canvas : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  text : String,
  color~ : Int32 = sky,
) -> Unit {
  canvas.rect(x, y, w, h, panel_fill)
  canvas.rect(x, y, 5.0, h, color)
  let lines = wrap(text, w - 30.0)
  let tall = lines.length().to_double() * 18.0 - 2.0
  canvas.text(x + 18.0, y + ((h - tall) / 2.0).round(), lines.join("\n"))
}

///|
/// A box explaining whatever the pointer is over, kept inside the screen. Draw
/// it last.
pub fn tooltip(
  canvas : Canvas,
  x : Double,
  y : Double,
  title : String,
  body : String,
  color~ : Int32 = gold,
  width~ : Double = 260.0,
) -> Unit {
  let lines = wrap(body, width - 24.0)
  let h = 34.0 + lines.length().to_double() * 18.0
  let x = x.min(canvas.width - width - 6.0).max(6.0)
  let y = y.min(canvas.height - h - 6.0).max(6.0)
  canvas.panel(x, y, width, h, fill=0x0f1522, border=color)
  canvas.text(x + 12.0, y + 9.0, title, color~)
  canvas.text(x + 12.0, y + 29.0, lines.join("\n"))
}
