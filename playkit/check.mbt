///|
fn Note::left_edge(self : Note) -> Double {
  if self.role is Button {
    self.x + (self.w - self.text_w) / 2.0
  } else {
    self.x
  }
}

///|
fn Note::top_edge(self : Note) -> Double {
  if self.role is Button {
    self.y + (self.h - self.text_h) / 2.0
  } else {
    self.y
  }
}

///|
/// What a player would call broken, found without looking at the pixels: text
/// outside the screen, wider than its button, printed over other text, or
/// written with characters the font does not have. Only what is on top counts:
/// `modal` hides the rest, and a filled box covers the text under it.
pub fn Canvas::problems(self : Canvas) -> Array[String] {
  let problems : Array[String] = []
  let notes = self.notes.filter(note => note.text != "")
  for note in notes {
    let (left, top) = (note.left_edge(), note.top_edge())
    let missing = missing_glyphs(note.text)
    if missing != "" {
      problems.push("the font cannot draw \{missing} in: \{note.text}")
    }
    // A camera may well cut something off at the edge.
    if !note.filmed &&
      (
        left < 0.0 ||
        top < 0.0 ||
        left + note.text_w > self.width ||
        top + note.text_h > self.height
      ) {
      problems.push("text leaves the screen: \{note.text}")
    }
    if note.role is Button && note.text_w > note.w {
      problems.push("label is wider than button \{note.id}: \{note.text}")
    }
  }
  for i, note in notes {
    for other in notes[i + 1:] {
      if note.covered || other.covered {
        continue
      }
      let (left, top) = (note.left_edge(), note.top_edge())
      let across = (left + note.text_w).min(other.left_edge() + other.text_w) -
        left.max(other.left_edge())
      let down = (top + note.text_h).min(other.top_edge() + other.text_h) -
        top.max(other.top_edge())
      if across > 2.0 && down > 2.0 {
        problems.push("texts overlap: \{note.text} / \{other.text}")
      }
    }
  }
  problems
}

///|
/// Remember which texts an opaque box hides.
fn Canvas::cover(
  self : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let { x, y, w, h, } = self.on_screen(x, y, w, h)
  if w <= 8.0 || h <= 8.0 {
    return
  }
  for note in self.notes {
    let (left, top) = (note.left_edge(), note.top_edge())
    if left < x + w &&
      x < left + note.text_w &&
      top < y + h &&
      y < top + note.text_h {
      note.covered = true
    }
  }
}
