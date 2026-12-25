///|
/// Where a game looks at its map from: the place in the middle of the screen,
/// and how much larger than usual everything appears. For maps larger than the
/// screen, and for the shots of a cutscene.
pub struct Camera {
  x : Double
  y : Double
  zoom : Double
  /// Size of the picture in logical pixels, as in `run`.
  width : Double
  height : Double
  /// The map is the screen itself, so nothing may be cut off at its edges.
  priv whole : Bool
}

///|
/// Without `x`, `y` and `zoom` it shows what a canvas shows without a camera: for
/// games on one screen that only move it in a cutscene. Small letters and pixels
/// are sharpest at a whole `zoom`.
pub fn Camera::new(
  x? : Double,
  y? : Double,
  zoom~ : Double = 1.0,
  width~ : Double = 960.0,
  height~ : Double = 540.0,
) -> Camera {
  {
    x: x.unwrap_or(width / 2.0),
    y: y.unwrap_or(height / 2.0),
    zoom,
    width,
    height,
    whole: x is None && y is None && zoom == 1.0,
  }
}

///|
/// The same screen, with `x`, `y` of the map in its middle: for the shots of a
/// cutscene.
pub fn Camera::framing(
  self : Camera,
  x : Double,
  y : Double,
  zoom~ : Double = self.zoom,
) -> Camera {
  { ..self, x, y, zoom, whole: false, }
}

///|
/// Moved as little as needed to show nothing outside of this part of the map. A
/// part smaller than the picture is in its middle.
pub fn Camera::within(
  self : Camera,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Camera {
  let keep = (at : Double, from : Double, size : Double, seen : Double) => {
    let half = (seen / self.zoom).min(size) / 2.0
    at.max(from + half).min(from + size - half)
  }
  {
    ..self,
    x: keep(self.x, x, w, self.width),
    y: keep(self.y, y, h, self.height),
  }
}

///|
/// Where on the screen 0, 0 of the map is.
fn Camera::origin(self : Camera) -> (Double, Double) {
  let x = self.width / 2.0 - self.x * self.zoom
  let y = self.height / 2.0 - self.y * self.zoom
  // Between two pixels the strokes of a letter would come out uneven.
  if self.zoom == self.zoom.round() {
    (x.round(), y.round())
  } else {
    (x, y)
  }
}

///|
/// Where a place on the map is on the screen, for effects and labels that keep
/// their size.
pub fn Camera::screen(
  self : Camera,
  x : Double,
  y : Double,
) -> (Double, Double) {
  let (left, top) = self.origin()
  (x * self.zoom + left, y * self.zoom + top)
}

///|
/// The other way round: the place on the map under `Frame::x` and `Frame::y`.
pub fn Camera::place(self : Camera, x : Double, y : Double) -> (Double, Double) {
  let (left, top) = self.origin()
  ((x - left) / self.zoom, (y - top) / self.zoom)
}

///|
/// So that a cutscene can take the camera from one place to another. It gets
/// larger by the same factor in each step, and heads for its goal in a straight
/// line on the map. A place that both show at the same point of the screen stays
/// there, and what is `within` a map at both ends is so between them.
pub impl @cutscene.Blend for Camera with fn blend(self, other, t) {
  let ratio = self.zoom / other.zoom
  // How much of the way is done, measured by how much of the map is in sight.
  let done = if (ratio - 1.0).abs() < 1.0e-6 {
    t
  } else {
    (@math.pow(ratio, t) - 1.0) / (ratio - 1.0)
  }
  {
    ..self,
    x: lerp(self.x, other.x, done),
    y: lerp(self.y, other.y, done),
    zoom: self.zoom / @math.pow(ratio, t),
    whole: false,
  }
}

///|
/// Draw the map as `camera` sees it. Buttons and areas inside are where they
/// appear, and what is out of sight cannot be pressed. Draw the background
/// before and the HUD after, outside of `map`. A game on one screen can draw all
/// of it inside.
///
/// `problems` does not report text inside that leaves the screen, unless the
/// camera is `Camera::new()` and nothing moved it.
pub fn Canvas::through(
  self : Canvas,
  camera : Camera,
  map : () -> Unit,
) -> Unit {
  let (x, y) = camera.origin()
  let before = self.filming
  self.filming = before || !camera.whole
  self.placed(x, y, camera.zoom, map)
  self.filming = before
}
