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
  _width : Int32,
  _height : Int32,
  _snapshot : () -> String,
  _spots : () -> String,
  _tick : () -> Int32,
  _ready : () -> Bool,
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
fn wait_for_script() -> Unit {
  ()
}

///|
fn host_heard(_ : String) -> Unit {

}

///|
fn take_heard() -> String {
  "[]"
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
/// Text saved under this key in the player's data directory, or "".
pub fn load(key : String) -> String {
  @services.load_save(key)
}

///|
pub fn save(key : String, value : String) -> Unit {
  @services.store_save(key, value) |> ignore
}

///|
pub fn update(key : String, change : (String) -> String) -> Bool {
  @services.update_save(key, change)
}

///|
fn host_tone(
  _id : Int32,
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
fn host_record(_file : Int32, _bytes : Bytes, done : (Double) -> Unit) -> Unit {
  done(0.0)
}

///|
fn host_recording(_id : Int32, _file : Int32, _gain : Double) -> Unit {
  ()
}

///|
fn host_sounding(_id : Int32) -> Bool {
  false
}

///|
fn host_hush(_ids : FixedArray[Int32]) -> Unit {
  ()
}

///|
/// The desktop build is silent.
pub fn toggle_mute() -> Unit {
  ()
}

///|
/// The tools read the snapshot from a JS global, so there is none on desktop.
fn publish_ui(_build : () -> @ui.UISnapshot) -> Unit {
  ()
}
