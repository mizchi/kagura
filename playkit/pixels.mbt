///|
/// Colors for `Canvas::pixels`, one letter each: `k` black, `w` white, `s`
/// silver, `a` gray, `r` red, `m` dark red, `o` orange, `y` yellow, `g` green,
/// `e` dark green, `c` cyan, `b` blue, `n` navy, `p` purple, `t` brown, `f` skin.
pub let paints : Map[Char, Int32] = {
  'k': 0x151a28,
  'w': 0xf2f0e6,
  's': 0xb9c3d6,
  'a': 0x7482a0,
  'r': 0xe2574c,
  'm': 0x9c2f3f,
  'o': 0xf09048,
  'y': 0xf3c550,
  'g': 0x6fd08c,
  'e': 0x3c9463,
  'c': 0x66d9e8,
  'b': 0x4e86e0,
  'n': 0x2c4c97,
  'p': 0x9a6bdc,
  't': 0x8a5a3c,
  'f': 0xf0c49a,
}

///|
/// A picture of your own in several colors, from its top left corner. Each
/// character of `rows` is a square of `size`, painted as `colors` says; one that
/// `colors` lacks, such as `.`, stays empty. `flash` paints it all in one color,
/// for the moment something is hit.
pub fn Canvas::pixels(
  self : Canvas,
  rows : Array[String],
  x : Double,
  y : Double,
  size~ : Double = 4.0,
  colors~ : Map[Char, Int32] = paints,
  flash? : Int32,
  alpha~ : Double = 1.0,
  flip~ : Bool = false,
) -> Unit {
  let width = rows.iter().fold(init=0, (most, row) => most.max(row.length()))
  // Runs of one color, gathered by color so that each costs one draw command.
  let runs : Map[Int32, Array[(Int32, Int32, Int32)]] = Map([])
  for line, row in rows {
    let mut start = 0
    let mut before : Int32? = None
    let cells = row.to_array()
    for column in 0..<=cells.length() {
      let color = if column == cells.length() {
        None
      } else {
        colors.get(cells[column]).map(color => flash.unwrap_or(color))
      }
      if color != before {
        if before is Some(color) {
          let left = if flip { width - column } else { start }
          runs.get_or_init(color, () => []).push((left, line, column - start))
        }
        start = column
        before = color
      }
    }
  }
  for color, pieces in runs {
    for piece in pieces {
      self.rect(
        x + piece.0.to_double() * size,
        y + piece.1.to_double() * size,
        piece.2.to_double() * size,
        size,
        color,
        alpha~,
      )
    }
  }
}
