///|
#derive(Eq)
priv enum Arrival {
  Waiting
  Arrived
  Failed
}

///|
/// A picture file next to the game, such as `assets/units.png`. Hand it to
/// `run`, then draw parts of it with `Canvas::image`.
pub struct Sheet {
  path : String
  width : Int32
  height : Int32
  priv id : Int32
  priv smooth : Bool
  priv mut arrival : Arrival
}

///|
/// Pictures come after the page of glyphs and the images of `stage`, within the
/// ids playkit reserves.
let next_sheet : Ref[Int32] = Ref(page_id + 10)

///|
/// `width` and `height` are those of the file, so parts of it can be named
/// before it has loaded. `smooth` blends pixels when the picture is drawn at
/// another size; turn it off for pixel art drawn at whole multiples.
pub fn Sheet::new(
  path : String,
  width : Int32,
  height : Int32,
  smooth~ : Bool = true,
) -> Sheet {
  let id = next_sheet.val
  next_sheet.val += 1
  { path, width, height, id, smooth, arrival: Waiting, }
}

///|
/// Whether it can be drawn. Until then `Canvas::image` draws nothing.
pub fn Sheet::ready(self : Sheet) -> Bool {
  self.arrival == Arrived
}

///|
/// Whether loading is over, well or badly. A game that waits for its pictures
/// waits for this, so a missing file does not stop it.
pub fn Sheet::settled(self : Sheet) -> Bool {
  self.arrival != Waiting
}

///|
fn Sheet::load(self : Sheet) -> Unit {
  @hooks.set_source_image_smoothing(self.id, self.smooth)
  if is_headless() {
    self.decode(read_now(self.path))
    return
  }
  @fetch.fetch_bytes("./" + self.path, bytes => {
    match bytes {
      Some(bytes) => {
        let mime = if self.path.has_suffix(".jpg") {
          "image/jpeg"
        } else {
          "image/png"
        }
        // Browsers decode in the background. Elsewhere this says no at once.
        @hooks.load_source_image(self.id, bytes, mime, max_size=4096, done => {
          if done {
            self.arrival = Arrived
          } else {
            self.decode(bytes)
          }
        })
      }
      None => self.fail()
    }
  })
}

///|
/// The game goes on without the picture, but whoever captures a frame of it
/// hears that something is missing.
fn Sheet::fail(self : Sheet) -> Unit {
  self.arrival = Failed
  report_script_error("cannot read the picture \{self.path}")
}

///|
fn Sheet::decode(self : Sheet, bytes : Bytes) -> Unit {
  let spec = try @atlas.decode_image_spec_auto(bytes) catch {
    _ => None
  } noraise {
    spec => spec
  }
  match spec {
    Some(spec) => {
      @hooks.register_source_image_rgba8(
        self.id,
        spec.width,
        spec.height,
        spec.pixels_rgba8,
      )
      self.arrival = Arrived
    }
    None => self.fail()
  }
}

///|
/// Draw a part of a picture. `part` is left, top, width and height in the
/// file's own pixels; the rest is where it goes. `turn` is in radians, clockwise
/// around `pivot`, which is a share of the drawn size. `tint` multiplies the
/// colors, so white changes nothing.
pub fn Canvas::image(
  self : Canvas,
  sheet : Sheet,
  part : (Double, Double, Double, Double),
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  tint~ : Int32 = 0xffffff,
  alpha~ : Double = 1.0,
  flip~ : Bool = false,
  turn~ : Double = 0.0,
  pivot~ : (Double, Double) = (0.5, 0.5),
) -> Unit {
  if !sheet.ready() || w <= 0.0 || h <= 0.0 || alpha <= 0.0 {
    return
  }
  let (left, top, width, height) = part
  let (full_w, full_h) = (sheet.width.to_double(), sheet.height.to_double())
  let (u0, u1) = if flip {
    ((left + width) / full_w, left / full_w)
  } else {
    (left / full_w, (left + width) / full_w)
  }
  let (v0, v1) = (top / full_h, (top + height) / full_h)
  let batch = self.batch(tint, alpha, page=sheet.id)
  if turn == 0.0 {
    self.quad(batch, x, y, w, h, u0, v0, u1, v1)
    return
  }
  let (px, py) = (x + w * pivot.0, y + h * pivot.1)
  let (sin, cos) = (@math.sin(turn), @math.cos(turn))
  let base = batch.vertices.length() / 4
  let corner = (cx : Double, cy : Double, u : Double, v : Double) => {
    let (dx, dy) = (cx - px, cy - py)
    self.vertex(batch, px + dx * cos - dy * sin, py + dx * sin + dy * cos, u, v)
  }
  corner(x, y, u0, v0)
  corner(x + w, y, u1, v0)
  corner(x + w, y + h, u1, v1)
  corner(x, y + h, u0, v1)
  for i in [0, 1, 2, 0, 2, 3] {
    batch.indices.push(base + i)
  }
}
