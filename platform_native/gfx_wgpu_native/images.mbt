///|
priv struct Rect {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
}

///|
fn Rect::union(self : Rect, other : Rect) -> Rect {
  let x = @cmp.minimum(self.x, other.x)
  let y = @cmp.minimum(self.y, other.y)
  let right = @cmp.maximum(self.x + self.width, other.x + other.width)
  let bottom = @cmp.maximum(self.y + self.height, other.y + other.height)
  { x, y, width: right - x, height: bottom - y, }
}

///|
/// RGBA pixels of a source image. `dirty` is the part the GPU does not have
/// yet; it grows with every patch until a frame uses the image.
priv struct Image {
  width : Int32
  height : Int32
  pixels : FixedArray[Byte]
  mut generation : Int32
  mut dirty : Rect?
}

///|
/// Source images by id. They live outside the renderer, so that games can
/// register them before there is a window. An image wins over a palette with
/// the same id.
priv struct Images {
  sources : Map[Int32, Image]
  palettes : Map[Int32, Image]
}

///|
fn Images::new() -> Images {
  { sources: Map([]), palettes: Map([]), }
}

///|
fn Images::clear(self : Images) -> Unit {
  self.sources.clear()
  self.palettes.clear()
}

///|
fn Images::find(self : Images, id : Int32) -> Image? {
  match self.sources.get(id) {
    None => self.palettes.get(id)
    image => image
  }
}

///|
/// `pixels` holds the whole image, 0 to 255 per channel; only `rect` is copied.
fn Image::write(self : Image, rect : Rect, pixels : Array[Int32]) -> Unit {
  for y in rect.y..<(rect.y + rect.height) {
    let start = (y * self.width + rect.x) * 4
    for i in start..<(start + rect.width * 4) {
      self.pixels[i] = pixels[i].clamp(min=0, max=255).to_byte()
    }
  }
  self.generation += 1
  self.dirty = match self.dirty {
    None => Some(rect)
    Some(dirty) => Some(dirty.union(rect))
  }
}

///|
fn store(
  images : Map[Int32, Image],
  id : Int32,
  width : Int32,
  height : Int32,
  pixels : Array[Int32],
) -> Unit {
  let previous = images.get(id)
  let image = match previous {
    // Keeping the image lets the renderer keep its texture.
    Some(image) if image.width == width && image.height == height => image
    _ =>
      {
        width,
        height,
        pixels: FixedArray::make(width * height * 4, 0),
        generation: previous.map_or(0, image => image.generation),
        dirty: None,
      }
  }
  image.write({ x: 0, y: 0, width, height, }, pixels)
  images[id] = image
}

///|
/// Images without enough pixels and negative ids are ignored.
fn Images::register(
  self : Images,
  id : Int32,
  width : Int32,
  height : Int32,
  pixels : Array[Int32],
) -> Unit {
  let width = @cmp.maximum(width, 1)
  let height = @cmp.maximum(height, 1)
  if id >= 0 && pixels.length() >= width * height * 4 {
    store(self.sources, id, width, height, pixels)
  }
}

///|
/// A 2x2 image given as its four texels, row by row.
fn Images::register_palette(
  self : Images,
  id : Int32,
  texels : Array[Int32],
) -> Unit {
  if id >= 0 && texels.length() >= 16 {
    store(self.palettes, id, 2, 2, texels)
  }
}

///|
/// Update part of an image from `pixels`, which hold the whole image. Returns
/// false when there is no image of that size to update.
fn Images::patch(
  self : Images,
  id : Int32,
  width : Int32,
  height : Int32,
  rect : Rect,
  pixels : Array[Int32],
) -> Bool {
  guard self.sources.get(id) is Some(image) &&
    image.width == width &&
    image.height == height &&
    pixels.length() >= width * height * 4 else {
    return false
  }
  let x = @cmp.maximum(rect.x, 0)
  let y = @cmp.maximum(rect.y, 0)
  let clipped = {
    x,
    y,
    width: @cmp.minimum(rect.width, width - x),
    height: @cmp.minimum(rect.height, height - y),
  }
  guard clipped.width > 0 && clipped.height > 0 else { return false }
  image.write(clipped, pixels)
  true
}
