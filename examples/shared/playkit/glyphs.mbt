///|
/// One atlas page shared by text, tiles and solid fills. Because a fill samples
/// a white texel of the same page, consecutive shapes of one color become one
/// draw command whatever they are.
let page_id : Int32 = 7100

///|
let page_size : Int32 = 512

///|
/// 16 px glyph plus a transparent gutter so scaled sampling cannot bleed.
let cell_size : Int32 = 18

///|
let cells_per_row : Int32 = page_size / cell_size

///|
/// Kenney's sheet is 49 tiles wide.
let tiles_per_row : Int32 = 49

///|
let glyph_chars : Int32 = 43

///|
let glyphs_per_line : Int32 = 32

///|
/// Tiles share the cell map with characters, above the Unicode range.
let tile_base : Int32 = 0x200000

///|
priv struct GlyphPage {
  pixels : Array[Int32]
  /// Glyph key to cell index.
  cells : Map[Int32, Int32]
  characters : Map[Int32, Int32]
  mut dirty : Bool
}

///|
fn GlyphPage::new() -> GlyphPage {
  let pixels = Array::make(page_size * page_size * 4, 0)
  // Cell 0 is solid white for fills.
  for y in 0..<cell_size {
    for x in 0..<cell_size {
      let at = (y * page_size + x) * 4
      for channel in 0..<4 {
        pixels[at + channel] = 255
      }
    }
  }
  let characters : Map[Int32, Int32] = Map([])
  let mut index = 0
  for line in font_characters {
    for ch in line {
      characters[ch.to_int()] = index
      index += 1
    }
  }
  { pixels, cells: Map([]), characters, dirty: true, }
}

///|
let glyph_page : Lazy[GlyphPage] = Lazy(() => GlyphPage::new())

///|
fn base64_value(code : Int32) -> Int32 {
  match code {
    'A'..<='Z' => code - 'A'
    'a'..<='z' => code - 'a' + 26
    '0'..<='9' => code - '0' + 52
    '+' => 62
    _ => 63
  }
}

///|
/// The 256 bits of a packed glyph, row by row.
fn unpack_glyph(line : String, start : Int32) -> Array[Bool] {
  let bits : Array[Bool] = []
  for i in 0..<glyph_chars {
    let value = base64_value(line.code_unit_at(start + i).to_int())
    for shift = 5; shift >= 0; shift = shift - 1 {
      if bits.length() < 256 {
        bits.push(((value >> shift) & 1) == 1)
      }
    }
  }
  bits
}

///|
fn glyph_bits(key : Int32, characters : Map[Int32, Int32]) -> Array[Bool]? {
  let (table, index) = if key >= tile_base {
    (tile_glyphs, key - tile_base)
  } else {
    match characters.get(key) {
      Some(index) => (font_glyphs, index)
      None => return None
    }
  }
  let line = index / glyphs_per_line
  if line >= table.length() {
    return None
  }
  let start = index % glyphs_per_line * glyph_chars
  if start + glyph_chars > table[line].length() {
    return None
  }
  Some(unpack_glyph(table[line], start))
}

///|
/// Cell holding this glyph, baking it on first use. Unknown glyphs, and glyphs
/// beyond the page's capacity, come back as None.
fn GlyphPage::cell(self : GlyphPage, key : Int32) -> Int32? {
  if self.cells.get(key) is Some(cell) {
    return Some(cell)
  }
  let cell = self.cells.length() + 1
  if cell >= cells_per_row * cells_per_row {
    return None
  }
  guard glyph_bits(key, self.characters) is Some(bits) else { return None }
  let left = cell % cells_per_row * cell_size + 1
  let top = cell / cells_per_row * cell_size + 1
  for y in 0..<16 {
    for x in 0..<16 {
      if bits[y * 16 + x] {
        let at = ((top + y) * page_size + left + x) * 4
        for channel in 0..<4 {
          self.pixels[at + channel] = 255
        }
      }
    }
  }
  self.cells[key] = cell
  self.dirty = true
  Some(cell)
}

///|
/// Upload the page when a draw added glyphs to it.
fn GlyphPage::sync(self : GlyphPage) -> Unit {
  if self.dirty {
    self.dirty = false
    @hooks.register_source_image_rgba8(
      page_id,
      page_size,
      page_size,
      self.pixels,
    )
  }
}

///|
/// Advance of one character at size 1: 8 px for Latin, 16 px for Japanese.
pub fn char_width(ch : Char) -> Double {
  if ch.to_int() < 0x80 {
    8.0
  } else {
    16.0
  }
}

///|
/// Width of the longest line of `text`.
pub fn text_width(text : String, size~ : Double = 1.0) -> Double {
  let mut longest = 0.0
  let mut width = 0.0
  for ch in text {
    if ch == '\n' {
      width = 0.0
    } else {
      width += char_width(ch) * size
      longest = longest.max(width)
    }
  }
  longest
}

///|
/// Characters the baked font cannot draw. Games assert this is empty.
pub fn missing_glyphs(text : String) -> String {
  let page = glyph_page.force()
  let missing = StringBuilder()
  for ch in text {
    if ch != '\n' && page.characters.get(ch.to_int()) is None {
      missing.write_char(ch)
    }
  }
  missing.to_string()
}

///|
let no_line_start : String = "、。，．・」』）】？！ー…,.)!?%"

///|
/// Break `text` into lines at most `width` px wide. Japanese may break between
/// any two characters except before closing punctuation; Latin words stay whole.
/// Lines break after punctuation, and are evened out, where that costs no line.
pub fn wrap(
  text : String,
  width : Double,
  size~ : Double = 1.0,
) -> Array[String] {
  let result : Array[String] = []
  for paragraph in text.split("\n") {
    let chars = paragraph.to_array()
    let mut lines = fill(chars, width, size)
    let phrased = fill(chars, width, size, phrases=true)
    if phrased.length() == lines.length() {
      result.append(phrased)
      continue
    }
    let mut narrower = width - 8.0 * size
    while lines.length() > 1 &&
          narrower > width * 0.5 &&
          text_width(lines[lines.length() - 1], size~) < narrower * 0.55 {
      let even = fill(chars, narrower, size)
      if even.length() > lines.length() {
        break
      }
      lines = even
      narrower -= 8.0 * size
    }
    result.append(lines)
  }
  result
}

///|
fn fill(
  chars : Array[Char],
  width : Double,
  size : Double,
  phrases~ : Bool = false,
) -> Array[String] {
  let lines : Array[String] = []
  let mut line : Array[Char] = []
  let mut used = 0.0
  let mut index = 0
  while index < chars.length() {
    // One unbreakable unit: a Latin word, or a single wide character.
    let unit = [chars[index]]
    index += 1
    if unit[0] != ' ' && unit[0].to_int() < 0x80 {
      while index < chars.length() &&
            chars[index] != ' ' &&
            chars[index].to_int() < 0x80 {
        unit.push(chars[index])
        index += 1
      }
    }
    while index < chars.length() && no_line_start.contains_char(chars[index]) {
      unit.push(chars[index])
      index += 1
    }
    let unit_width = unit.fold(init=0.0, (sum, ch) => {
      sum + char_width(ch) * size
    })
    if used + unit_width > width && line.length() > 0 {
      let mut cut = line.length()
      if phrases {
        while cut > line.length() / 3 &&
              !"、。！？".contains_char(line[cut - 1]) {
          cut -= 1
        }
        if cut <= line.length() / 3 {
          cut = line.length()
        }
      }
      let rest = line[cut:].to_owned()
      lines.push(String::from_array(line[:cut]).trim_end().to_owned())
      line = rest
      used = line.fold(init=0.0, (sum, ch) => sum + char_width(ch) * size)
      if line.length() == 0 && unit is [' '] {
        continue
      }
    }
    line.append(unit)
    used += unit_width
  }
  lines.push(String::from_array(line))
  lines
}
