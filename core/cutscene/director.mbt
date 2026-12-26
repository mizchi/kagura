///|
/// One shot, or the way back to the game when `view` is missing.
priv struct Layer[V] {
  view : ((V, Double) -> V)?
  blend : Int32
  over : Int32
  mut age : Int32
}

///|
priv struct Span {
  run : (Double) -> Unit
  ticks : Int32
  mut age : Int32
}

///|
/// The line on the screen.
pub struct Line {
  by : String
  text : String
  /// How many characters of `text` have appeared.
  shown : Int32
  /// It stays until the player turns the page.
  waits : Bool
}

///|
/// Plays scenes one after another. Only `step`, `play` and `skip` change it, so
/// a game can draw as often as it likes.
struct Director[V] {
  skip_ticks : Int32
  letters : Double
  queue : Array[Cutscene[V]]
  overdue : Array[String]
  mut now : Cutscene[V]?
  /// The step that has not ended yet, and for how long it has been going on.
  mut at : Int32
  mut waited : Int32
  mut revealed : Bool
  /// The line that is going on has called its voice, and that is what it got.
  mut called : Bool
  mut voice : Voice?
  mut control : Control
  /// The last step was a part of a scene, also when it ended there.
  mut ruled : Bool
  mut spans : Array[Span]
  /// Later ones cover earlier ones.
  mut layers : Array[Layer[V]]
  mut bars : Int32
  mut advance_held : Bool
  mut skip_held : Int32
  mut skip_armed : Bool
  /// Skip in the next step, as if the key had been held long enough.
  mut leaving : Bool
  begins : () -> Unit
  skipped : () -> Unit
  voices : (String) -> Voice?
  says : (String) -> Unit
  speaks : () -> Bool
}

///|
let bars_ticks : Int32 = 20

///|
/// A scene is skipped when skip is held for `skip_ticks`. `letters` is how many
/// characters of a line appear in a tick.
///
/// `begins` is called before the first step of every scene, and `skipped` when one
/// is left, before its remaining facts happen: there, stop what the scene started
/// that goes on by itself, such as a long sound.
///
/// `voices` tells what is known of the recording that a line names, or None while
/// there is none. `says` is called with that name when the line begins, and with ""
/// when it is over before its recording is: then, stop it. `speaks` tells whether
/// that voice can still be heard. A line with `ticks` does not end before, also where
/// the game runs faster than the sound.
pub fn[V] Director::new(
  skip_ticks~ : Int32 = 36,
  letters~ : Double = 0.5,
  begins~ : () -> Unit = () => (),
  skipped~ : () -> Unit = () => (),
  voices~ : (String) -> Voice? = _ => None,
  says~ : (String) -> Unit = _ => (),
  speaks~ : () -> Bool = () => false,
) -> Director[V] {
  {
    skip_ticks: skip_ticks.max(1),
    letters,
    queue: [],
    overdue: [],
    now: None,
    at: 0,
    waited: 0,
    revealed: false,
    called: false,
    voice: None,
    control: Locked,
    ruled: false,
    spans: [],
    layers: [],
    bars: 0,
    advance_held: false,
    skip_held: 0,
    skip_armed: false,
    leaving: false,
    begins,
    skipped,
    voices,
    says,
    speaks,
  }
}

///|
/// Play `scene`, after those that are already waiting. It begins with the next
/// `step`, but `is_playing` is true at once.
pub fn[V] Director::play(self : Director[V], scene : Cutscene[V]) -> Unit {
  self.queue.push(scene)
}

///|
/// True until the camera is back in the game.
pub fn[V] Director::is_playing(self : Director[V]) -> Bool {
  self.now is Some(_) || !self.queue.is_empty()
}

///|
/// Ask after `step`. In the tick that ends a scene it is still the scene's: the
/// key that turned the last page went down in that tick, and is not for the game.
pub fn[V] Director::control(self : Director[V]) -> Control {
  if self.now is Some(_) {
    self.control
  } else if !self.queue.is_empty() {
    Locked
  } else if self.ruled {
    self.control
  } else {
    Free
  }
}

///|
fn ease(t : Double) -> Double {
  t * t * (3.0 - 2.0 * t)
}

///|
fn portion(age : Int32, ticks : Int32) -> Double {
  if age >= ticks {
    1.0
  } else {
    age.to_double() / ticks.to_double()
  }
}

///|
/// The view to draw, given the one the game would draw.
pub fn[V : Blend] Director::view(self : Director[V], game : V) -> V {
  let mut shown = game
  for layer in self.layers {
    let next = match layer.view {
      Some(view) => view(game, portion(layer.age, layer.over))
      None => game
    }
    shown = if layer.age >= layer.blend {
      next
    } else {
      shown.blend(next, ease(portion(layer.age, layer.blend)))
    }
  }
  shown
}

///|
/// How far the black bars have come in, from 0 to 1.
pub fn[V] Director::bars(self : Director[V]) -> Double {
  ease(portion(self.bars, bars_ticks))
}

///|
/// How long skip has been held, from 0 to 1.
pub fn[V] Director::skipping(self : Director[V]) -> Double {
  portion(self.skip_held, self.skip_ticks)
}

///|
/// The step that is going on.
fn[V] Director::current(self : Director[V]) -> Step[V]? {
  self.now.bind(scene => scene.steps.get(self.at))
}

///|
pub fn[V] Director::line(self : Director[V]) -> Line? {
  guard self.current() is Some(Say(page)) else { return None }
  Some({
    by: page.by,
    text: page.text,
    shown: self.shown(page),
    waits: page.ticks is None,
  })
}

///|
fn[V] Director::shown(self : Director[V], page : Page) -> Int32 {
  if self.revealed {
    page.length
  } else {
    // 90 ticks of 0.7 letters are a little less than 63.
    (self.waited.to_double() * self.letters + 1.0e-6).to_int().min(page.length)
  }
}

///|
/// For how long the line stays, or None when the player turns the page. All the
/// words are seen, however short the recording is.
fn[V] Director::stays(
  self : Director[V],
  page : Page,
  voice : Voice?,
) -> Int32? {
  guard (page.ticks, voice) is (Some(_), Some(voice)) else { return page.ticks }
  let appears = if self.letters > 0.0 {
    (page.length.to_double() / self.letters).ceil().to_int() + 1
  } else {
    0
  }
  Some(voice.ticks.max(appears))
}

///|
fn[V] Director::recording(self : Director[V], page : Page) -> Voice? {
  if page.voice == "" {
    None
  } else {
    (self.voices)(page.voice)
  }
}

///|
/// The line that is going on calls its voice, once.
fn[V] Director::call(self : Director[V], page : Page) -> Unit {
  if self.called || page.voice == "" {
    return
  }
  self.called = true
  self.voice = self.recording(page)
  (self.says)(page.voice)
}

///|
fn[V] Director::is_speaking(self : Director[V]) -> Bool {
  self.voice is Some(voice) && (self.waited < voice.ticks || (self.speaks)())
}

///|
/// The line is over. A recording that has come to its end rings out.
fn[V] Director::hush(self : Director[V]) -> Unit {
  let cut = self.called && (self.voice is None || self.is_speaking())
  self.called = false
  self.voice = None
  if cut {
    (self.says)("")
  }
}

///|
/// What in this line waits for its finished version.
fn[V] Director::unfinished(self : Director[V], page : Page) -> Array[String] {
  let found = []
  if page.draft {
    found.push("line")
  }
  if page.voice != "" &&
    self.recording(page).map_or(true, voice => voice.stand_in) {
    found.push("voice \{page.voice}")
  }
  found
}

///|
/// What in `scene` waits for its finished version: "scene: the words" for every
/// `draft`, and "voice name" for every voice without a recording, or with one that
/// will be made again. For the `stand_ins` in the state of a game.
pub fn[V] Director::stand_ins(
  self : Director[V],
  scene : Cutscene[V],
) -> Array[String] {
  let found : Array[String] = []
  for step in scene.steps {
    if step is Say(page) {
      for what in self.unfinished(page) {
        let name = if what == "line" {
          "\{scene.id}: \{page.text}"
        } else {
          what
        }
        if !found.contains(name) {
          found.push(name)
        }
      }
    }
  }
  found
}

///|
/// The part of `text` that has appeared.
pub fn Line::visible(self : Line) -> String {
  self.text
  .iter()
  .take(self.shown)
  .fold(init="", (text, letter) => text + letter.to_string())
}

///|
/// Every `until` that ran out of time, as "scene: what". A test wants none.
pub fn[V] Director::overdue(self : Director[V]) -> Array[String] {
  self.overdue.copy()
}

///|
/// What a picture of this tick is worth to the storyboard.
priv enum Moment {
  /// Something is still on its way.
  Moving
  /// The same, but the shot may be over before that. Better than no picture.
  MayEnd
  Still
}

///|
/// There is one picture for every line, and one for every shot in which nobody
/// speaks. It is taken when all has come to rest: the line has appeared, the
/// camera has arrived, and no `during` is going on. What moves on before that is
/// taken in its last tick. Nobody knows the last tick of an `until`, or of a line
/// whose voice is slower than the game.
///
/// It can be `Still` for many ticks on end; the first one is meant.
fn[V] Director::moment(self : Director[V]) -> Moment {
  guard self.now is Some(scene) && self.current() is Some(step) else {
    return Moving
  }
  let mut from = self.at
  while from > 0 && !(scene.steps[from - 1] is Shot(_, _, _)) {
    from -= 1
  }
  let rest = scene.steps[self.at + 1:]
    .iter()
    .take_while(step => !(step is Shot(_, _, _)))
    .to_array()
  // Below the last one that has arrived, `view` shows nothing.
  let mut lowest = 0
  for i, layer in self.layers {
    if layer.age >= layer.blend {
      lowest = i
    }
  }
  let seen = self.layers[lowest:]
  let arrived = seen.iter().all(layer => layer.age >= layer.blend)
  let quiet = arrived &&
    self.spans.is_empty() &&
    seen.iter().all(layer => layer.age >= layer.over)
  let when = (still : Bool) => if still { Still } else { Moving }
  let ends = (ticks : Int32) => self.waited >= ticks - 1
  if step is Say(page) {
    if quiet && self.shown(page) == page.length {
      return Still
    }
    guard self.stays(page, self.voice) is Some(ticks) && ends(ticks) else {
      return Moving
    }
    return if self.voice is Some(_) && (self.speaks)() { MayEnd } else { Still }
  }
  let speaks = (step : Step[V]) => step is Say(_)
  if scene.steps[from:self.at].iter().any(speaks) || rest.iter().any(speaks) {
    return Moving
  }
  let last = !rest.iter().any(step => step is (Wait(_) | Until(_, _, _)))
  match step {
    Wait(ticks) => when(quiet || (last && ends(ticks)))
    Until(_, _, _) if last && arrived && !quiet => MayEnd
    Until(_, _, _) => when(quiet)
    _ => Moving
  }
}

///|
/// For `publish_state`, so that `kagura play` can wait for a scene to end and
/// draw its storyboard. `shot` counts from 1, and is 0 before the first one.
/// `waits` says that the line stays until the player turns the page. `still` says
/// that this is the moment to show for the line or the shot, and `may_end` that
/// the shot may be over before there is one. `stand_ins` tells what in the line is
/// not finished, "line" for its words and "voice name", and `speaking` that its
/// recording is not over.
pub fn[V] Director::report(self : Director[V]) -> Json {
  let playing = self.is_playing()
  let control = if playing { self.control() } else { Free }
  let report : Map[String, Json] = {
    "playing": playing,
    "control": control.name(),
  }
  if self.now is Some(scene) {
    report["id"] = Json(scene.id)
    report["step"] = Json(self.at)
    report["steps"] = Json(scene.steps.length())
    let shots = scene.steps[:self.at]
      .iter()
      .filter(step => step is Shot(_, _, _))
    report["shot"] = Json(shots.count())
  }
  if self.line() is Some(line) {
    report["line"] = Json(line.text)
    if line.by != "" {
      report["by"] = Json(line.by)
    }
    if line.waits {
      report["waits"] = true
    }
  }
  if self.current() is Some(Say(page)) {
    let unfinished = self.unfinished(page)
    if !unfinished.is_empty() {
      report["stand_ins"] = Json(unfinished)
    }
    if self.is_speaking() {
      report["speaking"] = true
    }
  }
  match self.moment() {
    Still => report["still"] = true
    MayEnd => report["may_end"] = true
    Moving => ()
  }
  if !self.overdue.is_empty() {
    report["overdue"] = Json(self.overdue)
  }
  Json::object(report)
}

///|
fn[V] Director::begin(self : Director[V]) -> Unit {
  (self.begins)()
  self.now = Some(self.queue.remove(0))
  self.at = 0
  self.waited = 0
  self.revealed = false
  self.control = Locked
  self.skip_held = 0
  self.skip_armed = false
}

///|
/// One tick, before the rest of the game. `advance` and `skip` tell whether
/// their keys are down. A key that was already down when the scene began counts
/// only after it was let go.
pub fn[V] Director::step(
  self : Director[V],
  advance~ : Bool = false,
  skip~ : Bool = false,
) -> Unit {
  let begins = self.now is None && !self.queue.is_empty()
  if begins {
    self.begin()
  }
  let mut turns = advance && !self.advance_held && !begins
  self.advance_held = advance
  self.ruled = self.now is Some(_)
  self.move_bars()
  if self.now is None {
    return
  }
  // Before any time passes, or what is due in the same tick would change places.
  if self.holds_skip(skip) || self.leaving {
    self.leave()
    if self.queue.is_empty() {
      return
    }
    self.begin()
  } else if !begins {
    self.waited += 1
    for layer in self.layers {
      layer.age += 1
    }
  }
  self.run_spans()
  while self.current() is Some(step) {
    let ended = match step {
      Wait(ticks) => self.waited >= ticks
      Say(page) => {
        self.call(page)
        match self.stays(page, self.voice) {
          Some(ticks) => self.waited >= ticks && !self.is_speaking()
          None => {
            let turned = turns && self.shown(page) == page.length
            self.revealed = self.revealed || turns
            turns = false
            turned
          }
        }
      }
      Until(what, done, limit) => done() || self.runs_out(what, limit)
      _ => true
    }
    if !ended {
      return
    }
    self.hush()
    self.at += 1
    self.waited = 0
    self.revealed = false
    self.start(step)
  }
  self.finish()
}

///|
fn[V] Director::move_bars(self : Director[V]) -> Unit {
  // They leave while the camera returns.
  let wanted = self.now is Some(scene) &&
    scene.bars &&
    (self.current() is Some(_) || !self.spans.is_empty())
  self.bars = if wanted {
    (self.bars + 1).min(bars_ticks)
  } else {
    (self.bars - 1).max(0)
  }
}

///|
fn[V] Director::holds_skip(self : Director[V], down : Bool) -> Bool {
  if !down {
    self.skip_armed = true
    self.skip_held = 0
  } else if self.skip_armed {
    self.skip_held += 1
  }
  self.skip_held >= self.skip_ticks
}

///|
fn[V] Director::runs_out(
  self : Director[V],
  what : String,
  limit : Int32,
) -> Bool {
  guard self.now is Some(scene) && self.waited >= limit else { return false }
  self.overdue.push("\{scene.id}: \{what}")
  true
}

///|
fn[V] Director::run_spans(self : Director[V]) -> Unit {
  for span in self.spans.copy() {
    // One of the others may have skipped the scene, which ends them all.
    if span.age < span.ticks {
      span.age += 1
      (span.run)(portion(span.age, span.ticks))
    }
  }
  self.spans = self.spans.filter(span => span.age < span.ticks)
}

///|
fn[V] Director::start(self : Director[V], step : Step[V]) -> Unit {
  match step {
    Cue(run) | Fact(run) => run()
    During(ticks, run) => {
      self.spans.push({ run, ticks, age: 0, })
      run(0.0)
    }
    Shot(view, blend, over) => self.look(Some(view), blend, over)
    Allow(control) => self.control = control
    Wait(_) | Say(_) | Until(_, _, _) => ()
  }
}

///|
fn[V] Director::look(
  self : Director[V],
  view : ((V, Double) -> V)?,
  blend : Int32,
  over : Int32,
) -> Unit {
  // Forget the shots that another one covers.
  while self.layers is [_, next, ..] && next.age >= next.blend {
    ignore(self.layers.remove(0))
  }
  self.layers.push({ view, blend, over, age: 0, })
}

///|
/// After the last step: let what was started run out, then go on to the next
/// scene, or take the camera back to the game.
fn[V] Director::finish(self : Director[V]) -> Unit {
  guard self.now is Some(scene) && self.spans.is_empty() else { return }
  if !self.queue.is_empty() {
    self.begin()
    return
  }
  if self.layers is [.., { view: Some(_), .. }] {
    self.look(None, scene.back, 0)
  }
  if self.layers.last() is Some(layer) && layer.age < layer.blend {
    return
  }
  self.layers = []
  self.now = None
}

///|
/// Leave the scene now. Its remaining facts and the ends of its `during` happen
/// in the order they would have, and the camera is back at once.
pub fn[V] Director::skip(self : Director[V]) -> Unit {
  self.leave()
  self.ruled = false
}

///|
fn[V] Director::leave(self : Director[V]) -> Unit {
  self.leaving = false
  if self.now is None && !self.queue.is_empty() {
    self.begin()
  }
  guard self.now is Some(scene) else { return }
  let ends : Array[(Int32, (Double) -> Unit)] = []
  for span in self.spans {
    if span.age < span.ticks {
      ends.push((span.ticks - span.age, span.run))
      span.age = span.ticks
    }
  }
  let rest = scene.steps[self.at:].to_owned()
  let mut waited = self.waited
  let begun = if self.called { Some(self.voice) } else { None }
  // From here on the scene is over, also for a fact that asks or skips again.
  self.now = None
  self.spans = []
  self.layers = []
  self.skip_held = 0
  self.hush()
  (self.skipped)()
  let mut clock = 0
  for i, step in rest {
    match step {
      Wait(ticks) => clock += (ticks - waited).max(0)
      Say(page) => {
        let voice = match begun {
          Some(voice) if i == 0 => voice
          _ => self.recording(page)
        }
        clock += (self.stays(page, voice).unwrap_or(waited) - waited).max(0)
      }
      During(ticks, run) => ends.push((clock + ticks, run))
      Fact(run) => {
        end_until(ends, clock)
        run()
      }
      _ => ()
    }
    waited = 0
  }
  end_until(ends, 2147483647)
}

///|
/// End everything that is due at `clock`, the earliest first.
fn end_until(ends : Array[(Int32, (Double) -> Unit)], clock : Int32) -> Unit {
  while true {
    let mut first = -1
    for i, end in ends {
      if end.0 <= clock && (first < 0 || end.0 < ends[first].0) {
        first = i
      }
    }
    guard first >= 0 else { break }
    (ends.remove(first).1)(1.0)
  }
}
