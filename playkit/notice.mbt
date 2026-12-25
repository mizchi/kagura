///|
/// One line for the player that takes the hint's place for a while: a refusal,
/// or news that will not be repeated.
struct Notice {
  ticks : Int32
  mut text : String
  mut left : Int32
  mut warning : Bool
}

///|
/// `ticks` is how many steps a notice stays when `say` does not tell.
pub fn Notice::new(ticks~ : Int32 = 150) -> Notice {
  { ticks, text: "", left: 0, warning: false, }
}

///|
pub fn Notice::say(
  self : Notice,
  text : String,
  ticks? : Int32,
  warning~ : Bool = false,
) -> Unit {
  self.text = text
  self.left = ticks.unwrap_or(self.ticks)
  self.warning = warning
}

///|
/// Say why a command was not carried out, with the sound of a refusal.
pub fn Notice::refuse(self : Notice, text : String, ticks? : Int32) -> Unit {
  self.say(text, ticks?, warning=true)
  play(Deny)
}

///|
/// Call it once at the start of every game step.
pub fn Notice::step(self : Notice) -> Unit {
  self.left = (self.left - 1).max(0)
}

///|
pub fn Notice::clear(self : Notice) -> Unit {
  self.left = 0
}

///|
/// What is being said, or "" when the hint may show.
pub fn Notice::text(self : Notice) -> String {
  if self.left > 0 {
    self.text
  } else {
    ""
  }
}

///|
/// What is being said is a refusal or bad news.
pub fn Notice::is_warning(self : Notice) -> Bool {
  self.left > 0 && self.warning
}

///|
/// The hint bar: the notice in orange while there is one, else the hint.
pub fn Notice::bar(
  self : Notice,
  canvas : Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  hint~ : () -> String,
  color? : Int32,
) -> Unit {
  match self.text() {
    "" => hint_bar(canvas, x, y, w, h, hint(), color?)
    text => hint_bar(canvas, x, y, w, h, text, color=canvas.theme.orange)
  }
}
