///|
pub fn is_headless() -> Bool {
  false
}

///|
fn headless_script() -> FixedArray[String] {
  []
}

///|
fn report_script_error(_message : String) -> Unit {
  ()
}

///|
fn publish_probe(
  _snapshot : () -> String,
  _spots : () -> String,
  _tick : () -> Int32,
  _read : (String) -> String,
  _play : (FixedArray[String]) -> String,
  _play_on : () -> String,
) -> Unit {
  ()
}

///|
fn waits_for_script() -> Bool {
  false
}

///|
fn host_heard(_ : String) -> Unit {

}

///|
fn take_heard() -> String {
  "[]"
}

///|
fn canvas_css_size(width : Int32, height : Int32) -> (Double, Double) {
  (width.to_double(), height.to_double())
}

///|
/// The desktop build has no page to read a seed from.
pub fn host_seed() -> Int32 {
  1
}

///|
pub fn host_start() -> String {
  @engine.take_initial_state().unwrap_or("")
}

///|
pub fn load(_key : String) -> String {
  ""
}

///|
pub fn save(_key : String, _value : String) -> Unit {
  ()
}

///|
fn host_tone(
  _wave : String,
  _from : Double,
  _to : Double,
  _delay_ms : Double,
  _length_ms : Double,
  _gain : Double,
) -> Unit {
  ()
}

///|
fn toggle_mute() -> Unit {
  ()
}

///|
/// The tools read the snapshot from a JS global, so there is none on desktop.
fn publish_ui(_build : () -> @ui.UISnapshot) -> Unit {
  ()
}
