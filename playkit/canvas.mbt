///|
/// Where `x` sits in a run of text.
#derive(Eq, Debug)
pub(all) enum Align {
  Left
  Center
  Right
}

///|
/// Something the pointer can hit: a drawn button, or an invisible area.
#derive(Debug)
pub(all) struct Spot {
  id : String
  x : Double
  y : Double
  w : Double
  h : Double
  enabled : Bool
  hotkey : Key?
  button : Bool
}

///|
pub fn Spot::contains(self : Spot, x : Double, y : Double) -> Bool {
  x >= self.x && x < self.x + self.w && y >= self.y && y < self.y + self.h
}

///|
/// Geometry of one color from one picture. Fills and glyphs share a page, so
/// for them color is the only reason to start another.
priv struct Batch {
  /// The page for shapes and text, or a picture of the game's own.
  page : Int32
  color : Int32
  alpha : Double
  /// Commands that render `page`, submitted before it is shown.
  prepare : ((@engine.EngineContext) -> Array[@gfx.DrawTrianglesCommand])?
  vertices : Array[Double]
  indices : Array[Int32]
}

///|
priv struct Note {
  id : String
  path : String
  x : Double
  y : Double
  w : Double
  h : Double
  text : String
  text_w : Double
  text_h : Double
  role : Role
  focused : Bool
  enabled : Bool
  /// Seen through a camera.
  filmed : Bool
  /// Something opaque was drawn over it later.
  mut covered : Bool
}

///|
/// `Area` is an `area` spot: it answers the pointer but shows no text itself.
priv enum Role {
  Button
  Label
  Area
}

///|
/// One frame's drawing, in paint order, in logical pixels.
///
/// Buttons are declared while drawing, so what the player sees and what the
/// pointer hits are the same rectangle.
pub struct Canvas {
  width : Double
  height : Double
  /// Ticks since the game started, for idle animation.
  tick : Int32
  theme : Theme
  priv pointer_x : Double
  priv pointer_y : Double
  priv pointer_down : Bool
  priv focus : String
  priv batches : Array[Batch]
  priv spots : Array[Spot]
  priv notes : Array[Note]
  /// Texts that fly over the screen for a moment, which a script can wait for.
  priv passing : Array[String]
  /// What the scene that is drawn says of itself, for the same scripts.
  priv mut scene : () -> Json
  priv mut areas : Int32
  /// What is drawn at x, y shows at x * scale + dx, y * scale + dy.
  priv mut dx : Double
  priv mut dy : Double
  priv mut scale : Double
  /// Drawing through a camera, which need not show everything.
  priv mut filming : Bool
}

///|
/// A canvas with no pointer over it. The runner makes the real ones; tests use
/// this to draw a state and read its buttons back.
pub fn Canvas::new(
  width~ : Double = 960.0,
  height~ : Double = 540.0,
  tick~ : Int32 = 0,
  pointer~ : (Double, Double) = (-1.0, -1.0),
  down~ : Bool = false,
  focus~ : String = "",
  theme~ : Theme = standard,
) -> Canvas {
  {
    width,
    height,
    tick,
    theme,
    pointer_x: pointer.0,
    pointer_y: pointer.1,
    pointer_down: down,
    focus,
    batches: [],
    spots: [],
    notes: [],
    passing: [],
    scene: () => null,
    areas: 0,
    dx: 0.0,
    dy: 0.0,
    scale: 1.0,
    filming: false,
  }
}

///|
/// Buttons and areas declared so far, in paint order.
pub fn Canvas::spots(self : Canvas) -> Array[Spot] {
  self.spots
}

///|
/// Every string drawn so far, for tests.
pub fn Canvas::texts(self : Canvas) -> Array[String] {
  self.notes.map(note => note.text).filter(text => text != "")
}

///|
/// Where the pointer is, in logical pixels. Negative before it first moves.
pub fn Canvas::pointer(self : Canvas) -> (Double, Double) {
  (self.pointer_x, self.pointer_y)
}

///|
/// Topmost spot under a point, enabled or not. "" when there is none.
pub fn Canvas::spot_at(self : Canvas, x : Double, y : Double) -> Spot? {
  for i = self.spots.length() - 1; i >= 0; i = i - 1 {
    if self.spots[i].contains(x, y) {
      return Some(self.spots[i])
    }
  }
  None
}

///|
/// The spot that the mouse or a finger holds down, for a game that reads the
/// input itself. "" for none.
pub fn Canvas::held_spot(self : Canvas, input : @core.InputSnapshot) -> String {
  let (x, y) = match input.touches {
    [touch, ..] => (touch.x, touch.y)
    [] if input.pressed_mouse_buttons.is_empty() => return ""
    [] => (input.cursor_x, input.cursor_y)
  }
  let (width, height) = if is_headless() {
    (self.width, self.height)
  } else {
    @hooks.canvas_css_size().unwrap_or((self.width, self.height))
  }
  self
  .spot_at(x * self.width / width, y * self.height / height)
  .map_or("", spot => spot.id)
}

///|
/// Put the canvas on the screen, for a game that draws with the engine itself:
/// add these commands after its own. `run` does it for the others. `title` is
/// what tools call this screen.
pub fn Canvas::present(
  self : Canvas,
  ctx : @engine.EngineContext,
  title~ : String,
) -> Array[@gfx.DrawTrianglesCommand] {
  publish_ui(() => self.ui_snapshot(title))
  self.commands(ctx)
}

///|
/// Turn the frame into engine draw commands.
fn Canvas::commands(
  self : Canvas,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  glyph_page.force().sync()
  let blend = @gfx.BlendMode::from_int(1)
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  for batch in self.batches {
    if batch.prepare is Some(prepare) {
      commands.append(prepare(ctx))
    }
    let command = @gfx.new_draw_triangles_command(
      ctx.dst,
      ctx.shader,
      [
        @gfx.new_dst_region(
          0,
          0,
          ctx.screen_w,
          ctx.screen_h,
          batch.indices.length(),
        ),
      ],
      0,
      1,
      0,
      blend,
      batch.vertices,
      batch.indices,
      [batch.page],
      @renderer2d.color_to_uniform_dwords(
        @renderer2d.color_from_hex_alpha(batch.color, batch.alpha),
      ),
    )
    commands.push(command)
  }
  commands
}

///|
/// What `just ui-check` and `kagura play` read: text extents, focus, and the
/// rectangles that answer the pointer.
fn Canvas::ui_snapshot(self : Canvas, state : String) -> @ui.UISnapshot {
  let focus_order : Array[String] = []
  let nodes = self.notes.mapi((index, note) => {
    let focusable = note.role is Button && note.enabled
    if focusable {
      focus_order.push(note.id)
    }
    let at : Place = { x: note.x, y: note.y, w: note.w, h: note.h, }
    // Tools press the middle, which has to be on the screen.
    let at = if note.filmed { self.in_picture(at).unwrap_or(at) } else { at }
    let hit : @ui.UISnapshotRect = {
      left: at.x,
      top: at.y,
      width: at.w,
      height: at.h,
    }
    let measured : @ui.UITextMetrics = {
      width: note.text_w,
      height: note.text_h,
    }
    {
      ..@ui.default_ui_snapshot_node(),
      path: note.path,
      id: note.id,
      role: match note.role {
        Button => "button"
        Label => "label"
        Area => "area"
      },
      left: note.x,
      top: note.y,
      width: note.w,
      height: note.h,
      z: index,
      text: if note.text == "" {
        None
      } else {
        Some(note.text)
      },
      text_measured: if note.text == "" {
        None
      } else {
        Some(measured)
      },
      focusable,
      focus_index: if focusable {
        focus_order.length() - 1
      } else {
        -1
      },
      focused: note.focused,
      hit: if note.role is Label {
        None
      } else {
        Some(hit)
      },
    }
  })
  {
    ..@ui.default_ui_snapshot(
      screen_width=self.width,
      screen_height=self.height,
    ),
    frame: self.tick,
    state,
    nodes,
    focus_order,
  }
}
