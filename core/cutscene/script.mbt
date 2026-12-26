///|
/// What a scene looks through: a 3D camera, or a place on a 2D map.
pub(open) trait Blend {
  /// `self` at 0 and `other` at 1.
  fn blend(Self, Self, Double) -> Self
}

///|
pub impl Blend for @camera3d.Camera3D with fn blend(self, other, t) {
  self.blend(other, t)
}

///|
/// What the player may do during a scene. The game decides which keys that is.
#derive(Eq, Debug)
pub(all) enum Control {
  /// Only turn the page and skip.
  Locked
  Look
  /// Walk and look, but not act.
  Move
  Free
}

///|
pub fn Control::name(self : Control) -> String {
  match self {
    Locked => "locked"
    Look => "look"
    Move => "move"
    Free => "free"
  }
}

///|
priv enum Step[V] {
  Wait(Int32)
  Say(Page)
  Until(String, () -> Bool, Int32)
  Shot((V, Double) -> V, Int32, Int32)
  During(Int32, (Double) -> Unit)
  Cue(() -> Unit)
  Fact(() -> Unit)
  Allow(Control)
}

///|
priv struct Page {
  by : String
  text : String
  length : Int32
  ticks : Int32?
  voice : String
  draft : Bool
}

///|
/// The recording of a line, as the game knows it by the name in the line.
pub(all) struct Voice {
  /// How long it takes.
  ticks : Int32
  /// It will be recorded again.
  stand_in : Bool
}

///|
/// A scene as a list of steps, read from top to bottom. `wait`, `line` and
/// `until` take time. Every other step starts something and goes on at once.
/// All times are in ticks, 60 a second.
///
/// The player can skip a scene at any time, and the game must be the same
/// afterwards. So write what is only to see or hear as a `cue`, and what stays
/// true as a `fact`. `uneven_skips` tests it.
struct Cutscene[V] {
  id : String
  bars : Bool
  back : Int32
  steps : Array[Step[V]]
}

///|
/// `back` is how long the camera takes to return to the game at the end.
pub fn[V] Cutscene::new(
  id : String,
  bars~ : Bool = true,
  back~ : Int32 = 30,
) -> Cutscene[V] {
  { id, bars, back, steps: [], }
}

///|
pub fn[V] Cutscene::wait(self : Cutscene[V], ticks : Int32) -> Unit {
  self.steps.push(Wait(ticks))
}

///|
/// Without `ticks` the line stays until the player turns the page.
///
/// `voice` names a recording, which may not exist yet. Once it does, a line with
/// `ticks` stays for as long as the recording takes instead. `draft` marks words
/// that are still to be decided. `Director::stand_ins` lists both.
pub fn[V] Cutscene::line(
  self : Cutscene[V],
  text : String,
  by~ : String = "",
  ticks? : Int32,
  voice~ : String = "",
  draft~ : Bool = false,
) -> Unit {
  let length = text.char_length()
  self.steps.push(Say({ by, text, length, ticks, voice, draft, }))
}

///|
/// Wait for something in the game. After `limit` ticks the scene goes on
/// anyway, so that it cannot hang, and `Director::overdue` tells `what`.
pub fn[V] Cutscene::until(
  self : Cutscene[V],
  what : String,
  done : () -> Bool,
  limit~ : Int32,
) -> Unit {
  self.steps.push(Until(what, done, limit))
}

///|
/// Look from elsewhere until the next shot. `view` gets the game's own view and
/// how far through `over` ticks the shot is, from 0 to 1. It is called whenever
/// the game draws, so it can follow someone but must not change anything.
/// `blend` is how long the camera takes to get there; 0 is a cut.
pub fn[V] Cutscene::shot(
  self : Cutscene[V],
  view : (V, Double) -> V,
  blend~ : Int32 = 0,
  over~ : Int32 = 0,
) -> Unit {
  self.steps.push(Shot(view, blend, over))
}

///|
/// Call `run` with 0 to 1 over the next ticks, while the steps go on. The last
/// call is always with 1, and a skipped scene makes only that one. So `run` has
/// to set a value and not add to it.
pub fn[V] Cutscene::during(
  self : Cutscene[V],
  ticks : Int32,
  run : (Double) -> Unit,
) -> Unit {
  self.steps.push(During(ticks.max(1), run))
}

///|
/// Something only to see or hear. A skipped scene leaves it out.
pub fn[V] Cutscene::cue(self : Cutscene[V], run : () -> Unit) -> Unit {
  self.steps.push(Cue(run))
}

///|
/// Something that stays true. It happens exactly once, also when skipped.
pub fn[V] Cutscene::fact(self : Cutscene[V], run : () -> Unit) -> Unit {
  self.steps.push(Fact(run))
}

///|
/// Every scene begins `Locked`.
pub fn[V] Cutscene::allow(self : Cutscene[V], control : Control) -> Unit {
  self.steps.push(Allow(control))
}
