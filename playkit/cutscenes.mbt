///|
/// Plays cutscenes in a game of this kit: steps them, keeps their input from
/// the game, and draws what is said. `mizchi/kagura_core/cutscene` tells how to
/// write a scene.
///
/// `V` is what a scene looks through: `@stage.View` in 3D, `Camera` in 2D, or
/// `Unit` when no scene moves the picture.
pub struct Cutscenes[V] {
  /// For its `report`, and for `skip` in a test.
  director : @cutscene.Director[V]
  priv look : Array[Key]
  priv walk : Array[Key]
  /// Went down during a scene, so the game must not see them until they go up.
  priv mut kept : Array[Key]
  priv mut grip : Grip
  priv noise : SceneSounds
}

///|
/// What the pressed pointer is doing.
priv enum Grip {
  Playing
  TurningPage
  Skipping
  /// Pressed where a scene does not let it act.
  Kept
}

///|
/// `look` and `walk` are the keys that a scene leaves to the player after
/// `allow(Look)` and `allow(Move)`. Walking also takes those of `look`. `sounds`
/// has the voices that the lines name.
pub fn[V] Cutscenes::new(
  look~ : Array[Key] = [],
  walk~ : Array[Key] = [
    Left,
    Right,
    Up,
    Down,
    Char('A'),
    Char('D'),
    Char('W'),
    Char('S'),
  ],
  sounds~ : Sounds = Sounds::new(Map([])),
) -> Cutscenes[V] {
  let noise : SceneSounds = { notes: [], since: None, }
  {
    director: @cutscene.Director::new(
      begins=() => noise.begin(),
      skipped=() => noise.stop(),
      voices=name => sounds.voice(name),
      says=name => sounds.say(name),
      speaks=() => sounds.speaks(),
    ),
    look,
    walk: [..look, ..walk],
    kept: [],
    grip: Playing,
    noise,
  }
}

///|
/// Play `scene`, after those that are already waiting.
pub fn[V] Cutscenes::play(
  self : Cutscenes[V],
  scene : @cutscene.Cutscene[V],
) -> Unit {
  self.director.play(scene)
}

///|
/// The game decides what stands still meanwhile, such as enemies and clocks.
pub fn[V] Cutscenes::is_playing(self : Cutscenes[V]) -> Bool {
  self.director.is_playing()
}

///|
/// The words and voices of `scene` that are not finished: "scene: the words" and
/// "voice name". For the `stand_ins` in the state of a game.
pub fn[V] Cutscenes::stand_ins(
  self : Cutscenes[V],
  scene : @cutscene.Cutscene[V],
) -> Array[String] {
  self.director.stand_ins(scene)
}

///|
/// The view to draw, given the one the game would draw.
pub fn[V : @cutscene.Blend] Cutscenes::view(self : Cutscenes[V], game : V) -> V {
  self.director.view(game)
}

///|
/// Call it first in every step of the game, and go on with the frame it
/// returns: the input without what is the scene's.
///
/// Space, Enter or a press turns the page, and holding Escape skips. While the
/// scene is `Locked` nothing passes but the place of the pointer. `Look` and
/// `Move` let their keys and `Frame::down` pass, `Free` everything the scene does
/// not use.
pub fn[V] Cutscenes::step(self : Cutscenes[V], frame : Frame) -> Frame {
  let director = self.director
  let playing = director.is_playing()
  let down = (key : Key) => frame.is_held(key) || frame.key(key)
  let pointing = frame.down || frame.pressed
  if frame.pressed {
    self.grip = match frame.click {
      "line" if playing => TurningPage
      "skip" if playing => Skipping
      _ => Playing
    }
  }
  // Asked before the step: the page may be gone after it.
  let used : Array[Key] = if !playing {
    []
  } else if director.line() is Some({ waits: true, .. }) {
    [Escape, Space, Enter]
  } else {
    [Escape]
  }
  self.noise.listen()
  director.step(
    advance=down(Space) || down(Enter) || (self.grip is TurningPage && pointing),
    skip=down(Escape) ||
      (self.grip is Skipping && pointing && frame.hover == "skip"),
  )
  self.noise.rest()
  let control = director.control()
  if control is Locked && pointing && self.grip is Playing {
    self.grip = Kept
  }
  let passes = (key : Key) => {
    !used.contains(key) &&
    (match control {
      Locked => false
      Look => self.look.contains(key)
      Move => self.walk.contains(key)
      Free => true
    })
  }
  // Walking goes on at once after a scene; that is what one expects of it.
  self.kept = frame.held.filter(key => {
    self.kept.contains(key) || !(passes(key) || self.walk.contains(key))
  })
  let left = (keys : Array[Key]) => {
    keys.filter(key => passes(key) && !self.kept.contains(key))
  }
  let steers = !(control is Locked) && self.grip is Playing
  let acts = control is Free && self.grip is Playing
  let turned = frame.keys.iter().any(key => used.contains(key))
  let own = (id : String) => playing && (id == "line" || id == "skip")
  let spot = (id : String, passes : Bool) => {
    if passes && !own(id) {
      id
    } else {
      ""
    }
  }
  if !frame.down {
    self.grip = Playing
  }
  {
    ..frame,
    down: frame.down && steers,
    pressed: frame.pressed && acts,
    released: frame.released && acts,
    hover: spot(frame.hover, control is Free),
    click: spot(frame.click, acts && !turned),
    refused: spot(frame.refused, acts),
    drop: spot(frame.drop, acts),
    cancel: frame.cancel && acts && !turned,
    keys: left(frame.keys),
    held: left(frame.held),
    repeats: left(frame.repeats),
  }
}

///|
/// Draw the bars, what is said, and how to skip. Call it after everything else:
/// what was drawn before stops answering, unless the scene is `Free`. A press
/// anywhere turns the page while it is `Locked`, otherwise a press on the box.
pub fn[V] Cutscenes::draw(
  self : Cutscenes[V],
  canvas : Canvas,
  skip? : String,
) -> Unit {
  canvas.cutscene(self.director, skip?)
}

///|
/// The same for a game that steps its `director` itself.
pub fn[V] Canvas::cutscene(
  self : Canvas,
  director : @cutscene.Director[V],
  skip~ : String = "長押しで飛ばす",
) -> Unit {
  self.scene = () => director.report()
  let bar = (self.height * 0.1).round()
  let bars = (bar * director.bars()).round()
  self.rect(0.0, 0.0, self.width, bars, 0x000000)
  self.rect(0.0, self.height - bars, self.width, bars, 0x000000)
  guard director.is_playing() else { return }
  let control = director.control()
  if !(control is Free) {
    self.silence()
  }
  if director.line() is Some(line) {
    let (x, y, w, h) = self.speech(line, self.height - 14.0)
    if control is Locked {
      self.area("line", 0.0, 0.0, self.width, self.height) |> ignore
    } else {
      self.area("line", x, y, w, h) |> ignore
    }
  }
  let text = skip + " [Esc]"
  let w = text_width(text)
  let (x, y) = (self.width - w - 24.0, (bar - 16.0) / 2.0)
  self.rect(x - 10.0, y - 7.0, w + 20.0, 30.0, 0x000000, alpha=0.8)
  self.text(x, y, text, color=dim)
  self.rect(x, y + 19.0, w * director.skipping(), 2.0, ink)
  self.area("skip", x - 10.0, y - 7.0, w + 20.0, 30.0) |> ignore
}

///|
/// A box with its lower edge at `bottom`. Tests and tools read the whole line at
/// once; on the screen it appears letter by letter.
fn Canvas::speech(
  self : Canvas,
  line : @cutscene.Line,
  bottom : Double,
) -> (Double, Double, Double, Double) {
  let theme = self.theme
  let size = 2.0
  let w = (self.width - 48.0).min(820.0)
  let rows = wrap(line.text, w - 72.0, size~)
  let name = if line.by == "" { 0.0 } else { 26.0 }
  // Two lines at least, so that the box stays while people talk.
  let h = 38.0 + name + rows.length().max(2).to_double() * 18.0 * size
  let (x, y) = ((self.width - w) / 2.0, bottom - h)
  self.box(theme.window_box, x, y, w, h, fill=theme.panel, border=theme.edge)
  self.text(x + 36.0, y + 20.0, line.by, color=theme.gold)
  let all = rows.join("\n")
  let whole = line.shown >= line.text.char_length()
  let shown = if whole { all } else { reveal(all, line.shown) }
  let (left, top) = (x + 36.0, y + 21.0 + name)
  self.write(left, top, shown, theme.ink, size, Left, 1.0) |> ignore
  let tall = rows.length().to_double() * 18.0 * size - 2.0 * size
  self.label(all, left, top, text_width(all, size~), tall)
  if whole && line.waits && self.tick / 30 % 2 == 0 {
    let (cx, cy) = (x + w - 44.0, y + h - 24.0)
    self.polygon(
      [(cx - 7.0, cy - 5.0), (cx + 7.0, cy - 5.0), (cx, cy + 5.0)],
      theme.gold,
    )
  }
  (x, y, w, h)
}

///|
/// The first `count` letters of a wrapped text. Line breaks do not count.
fn reveal(text : String, count : Int32) -> String {
  let shown = StringBuilder()
  let mut left = count
  for letter in text {
    if letter != '\n' {
      if left <= 0 {
        break
      }
      left -= 1
    }
    shown.write_char(letter)
  }
  shown.to_string()
}
