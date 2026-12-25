///|
/// Open an empty window: dim and disable what is behind it, and draw its box.
/// It is centered, unless `y` says how far down it goes. `dim` runs from 0, the
/// game as it was, to 1, black. Returns its top left corner.
pub fn open_box(
  canvas : Canvas,
  w : Double,
  h : Double,
  y? : Double,
  border? : Int32,
  dim~ : Double = 0.72,
) -> (Double, Double) {
  canvas.modal(alpha=dim)
  let x = (canvas.width - w) / 2.0
  let y = y.unwrap_or(((canvas.height - h) / 2.0).round())
  let theme = canvas.theme
  canvas.box(
    theme.window_box,
    x,
    y,
    w,
    h,
    fill=theme.panel,
    border=border.unwrap_or(theme.edge),
  )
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
  color? : Int32,
  border? : Int32,
  head~ : Double = 22.0,
  dim~ : Double = 0.72,
) -> (Double, Double) {
  let theme = canvas.theme
  let (x, y) = open_box(canvas, w, h, y?, border?, dim~)
  let middle = canvas.width / 2.0
  let color = match theme.head {
    Bare => color.unwrap_or(theme.gold)
    Banner(fill) => {
      canvas.rect(x + 12.0, y + 12.0, w - 24.0, head + 28.0, fill)
      match color {
        Some(color) => @skin.legible(color, on=fill)
        // The gold of a light theme is too dark for its banner.
        None =>
          if @skin.contrast(theme.gold, fill) >= 4.5 {
            theme.gold
          } else {
            theme.on(fill)
          }
      }
    }
    Rule(line) => {
      let (at, arm) = (y + head + 35.0, (w / 2.0 - 60.0).min(220.0))
      canvas.rect(middle - arm, at, arm * 2.0, 1.0, line)
      canvas.polygon(
        [
          (middle - 5.0, at + 0.5),
          (middle, at - 4.5),
          (middle + 5.0, at + 0.5),
          (middle, at + 5.5),
        ],
        line,
      )
      color.unwrap_or(theme.gold)
    }
  }
  canvas.text(middle, y + head, title, size=2.0, align=Center, color~)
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
  let (x, y) = window(canvas, w, h, title)
  canvas.paragraph(x + 30.0, y + 70.0, w - 60.0, goal) |> ignore
  let mut top = y + 86.0 + goal_lines * 18.0
  for i, step in steps {
    let color = canvas.theme.legible(step.color, ratio=3.0)
    canvas.tile(step.icon, x + 34.0, top, color)
    let lines = texts[i]
    let tall = lines.length().to_double() * 18.0
    canvas.text(
      x + 84.0,
      top + ((32.0 - tall) / 2.0).max(0.0) + 1.0,
      lines.join("\n"),
    )
    top += tall.max(32.0) + 12.0
  }
  canvas.text(
    canvas.width / 2.0,
    top + 2.0,
    controls,
    align=Center,
    color=canvas.theme.dim,
  )
  canvas.button(
    "start",
    canvas.width / 2.0 - 110.0,
    top + 32.0,
    220.0,
    44.0,
    start + "  [Enter]",
    hotkey=Enter,
    color=canvas.theme.go,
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
  let color = if won { None } else { Some(canvas.theme.bad) }
  let (x, y) = window(canvas, w, h, title, color?, head=24.0)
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
        color=canvas.theme.go,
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
        color=canvas.theme.go,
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
  color? : Int32,
) -> Unit {
  let theme = canvas.theme
  let color = color.unwrap_or(theme.sky)
  let middle = y + (h / 2.0).round()
  let pointer = () => {
    canvas.polygon(
      [(x + 10.0, middle - 6.0), (x + 17.0, middle), (x + 10.0, middle + 6.0)],
      color,
    )
  }
  let indent = match theme.hint {
    Stripe => {
      canvas.rect(x, y, w, h, theme.panel)
      canvas.rect(x, y, 5.0, h, color)
      18.0
    }
    Arrow => {
      canvas.panel(x, y, w, h)
      pointer()
      24.0
    }
    Lamp => {
      canvas.panel(x, y, w, h)
      canvas.circle(x + 14.0, middle, 5.0, color)
      canvas.circle(x + 13.0, middle - 1.0, 2.0, @skin.lighten(color, 0.6))
      26.0
    }
    Prompt => {
      canvas.rect(x, y, w, 1.0, color)
      pointer()
      24.0
    }
  }
  let lines = wrap(text, w - 12.0 - indent)
  let tall = lines.length().to_double() * 18.0 - 2.0
  canvas.text(x + indent, y + ((h - tall) / 2.0).round(), lines.join("\n"))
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
  color? : Int32,
  width~ : Double = 260.0,
) -> Unit {
  let lines = wrap(body, width - 24.0)
  let h = 34.0 + lines.length().to_double() * 18.0
  let x = x.min(canvas.width - width - 6.0).max(6.0)
  let y = y.min(canvas.height - h - 6.0).max(6.0)
  let theme = canvas.theme
  let color = color.unwrap_or(theme.gold)
  canvas.panel(x, y, width, h, fill=theme.tip, border=color)
  canvas.text(x + 12.0, y + 9.0, title, color~)
  canvas.text(x + 12.0, y + 29.0, lines.join("\n"))
}
