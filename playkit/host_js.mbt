///|
/// Whether a tool renders this run on the CPU, without a page or a GPU.
pub extern "js" fn is_headless() -> Bool =
  #| () => globalThis.__kaguraHeadless != null

///|
extern "js" fn headless_script() -> FixedArray[String] =
  #| () => globalThis.__kaguraHeadless ? [...(globalThis.__playkitScript ?? [])] : []

///|
extern "js" fn report_script_error(message : String) -> Unit =
  #| message => { (globalThis.__playkitErrors ??= []).push(message); }

///|
extern "js" fn publish_probe(
  snapshot : () -> String,
  spots : () -> String,
  tick : () -> Int32,
  read : (String) -> String,
  play : (FixedArray[String]) -> String,
  play_on : () -> String,
) -> Unit =
  #| (snapshot, spots, tick, read, play, playOn) => {
  #|   const state = () => JSON.parse(snapshot());
  #|   globalThis.playkit = {
  #|     state, spots: () => JSON.parse(spots()), tick,
  #|     /** JSON text of what a playtest reads; see `core/playtest`. */
  #|     read,
  #|     /**
  #|      * Stop the clock for good and play script lines now. Returns `{shots, report}`.
  #|      * Take the `shots`, then call `resume` until there is a `report`.
  #|      */
  #|     play: lines => JSON.parse(play(lines)), resume: () => JSON.parse(playOn()),
  #|   };
  #|   // Studio and `kagura play` read this one.
  #|   globalThis.kaguraGame = { snapshot: state };
  #| }

///|
/// Whether a tool opened the page to play a script, so that no time passes before.
extern "js" fn waits_for_script() -> Bool =
  #| () => globalThis.__playkitWaits === true

///|
/// Remember which sounds the game asked for, so a tool can tell without ears.
extern "js" fn host_heard(name : String) -> Unit =
  #| name => {
  #|   const names = (globalThis.__playkitHeard ??= []);
  #|   if (names.push(name) > 200) names.shift();
  #| }

///|
/// The names since the last time, as a JSON list.
extern "js" fn take_heard() -> String =
  #| () => JSON.stringify((globalThis.__playkitHeard ??= []).splice(0))

///|
extern "js" fn canvas_css(axis : String) -> Double =
  #| axis => globalThis.document?.querySelector("canvas")?.getBoundingClientRect()[axis] ?? 0

///|
fn canvas_css_size(width : Int32, height : Int32) -> (Double, Double) {
  let (w, h) = (canvas_css("width"), canvas_css("height"))
  if w > 0.0 && h > 0.0 {
    (w, h)
  } else {
    (width.to_double(), height.to_double())
  }
}

///|
/// The page's `?seed=`, or a different number every visit. Headless runs get 1
/// unless the request names a seed, so a capture is reproducible.
pub extern "js" fn host_seed() -> Int32 =
  #| () => {
  #|   if (globalThis.__kaguraHeadless) return Number(globalThis.__playkitSeed ?? globalThis.__kaguraHeadless.seed ?? 1) | 0;
  #|   const asked = Number(new URLSearchParams(globalThis.location?.search ?? "").get("seed"));
  #|   return Number.isInteger(asked) && asked > 0 ? asked | 0 : 1 + Math.floor(Math.random() * 1e6);
  #| }

///|
/// The page's `?initial-state=`.
extern "js" fn page_initial_state() -> String =
  #| () => new URLSearchParams(globalThis.location?.search ?? "").get("initial-state") ?? ""

///|
/// The name given to `kagura play --initial-state`, or in the page's
/// `?initial-state=`. "" for the beginning. A game that knows the name can begin
/// at that moment.
pub fn host_start() -> String {
  if is_headless() {
    @engine.take_initial_state().unwrap_or("")
  } else {
    page_initial_state()
  }
}

///|
/// Text saved under this key in the browser, or "". A tool that draws one frame
/// may bring saves in `globalThis.__playkitStore`; `kagura play` has a storage of
/// its own.
pub extern "js" fn load(key : String) -> String =
  #| key => {
  #|   if (globalThis.__playkitStore) return globalThis.__playkitStore[key] ?? "";
  #|   try { return globalThis.localStorage?.getItem(key) ?? ""; } catch { return ""; }
  #| }

///|
pub extern "js" fn save(key : String, value : String) -> Unit =
  #| (key, value) => {
  #|   if (globalThis.__playkitStore) return void (globalThis.__playkitStore[key] = value);
  #|   try { globalThis.localStorage?.setItem(key, value); } catch { /* storage is optional */ }
  #| }

///|
/// One enveloped oscillator note through the page's shared AudioContext, which
/// browsers only start after a gesture.
extern "js" fn host_tone(
  wave : String,
  from : Double,
  to : Double,
  delay_ms : Double,
  length_ms : Double,
  gain : Double,
) -> Unit =
  #| (wave, from, to, delay, length, gain) => {
  #|   if (globalThis.__kaguraHeadless || globalThis.__playkitMuted) return;
  #|   const Context = globalThis.AudioContext ?? globalThis.webkitAudioContext;
  #|   if (!Context || globalThis.navigator?.userActivation?.hasBeenActive === false) return;
  #|   const audio = (globalThis.__playkitAudio ??= new Context());
  #|   if (audio.state === "suspended") audio.resume();
  #|   const start = audio.currentTime + delay / 1000, end = start + length / 1000;
  #|   const note = audio.createOscillator(), volume = audio.createGain();
  #|   note.type = wave;
  #|   note.frequency.setValueAtTime(from, start);
  #|   note.frequency.exponentialRampToValueAtTime(Math.max(20, to), end);
  #|   volume.gain.setValueAtTime(gain, start);
  #|   volume.gain.exponentialRampToValueAtTime(0.0001, end);
  #|   note.connect(volume).connect(audio.destination);
  #|   note.start(start);
  #|   note.stop(end);
  #| }

///|
extern "js" fn toggle_mute() -> Unit =
  #| () => { globalThis.__playkitMuted = !globalThis.__playkitMuted; }

///|
fn publish_ui(build : () -> @ui.UISnapshot) -> Unit {
  @ui.publish_ui_snapshot_lazy(build)
}
