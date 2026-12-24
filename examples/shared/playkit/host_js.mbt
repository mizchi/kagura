///|
extern "js" fn is_headless() -> Bool =
  #| () => globalThis.__kaguraHeadless != null

///|
/// A file of the game, now. A headless render draws one frame and is done, so
/// it cannot wait for a page's fetch. Empty when there is no such file.
extern "js" fn read_now(path : String) -> Bytes =
  #| path => {
  #|   const host = globalThis.__kaguraHeadless;
  #|   // `kagura play` decides which files a game may read.
  #|   if (host?.read_file) return host.read_file(path) ?? new Uint8Array(0);
  #|   try { return new Uint8Array(process.getBuiltinModule("node:fs").readFileSync(`${host.asset_root}/${path}`)); }
  #|   catch { return new Uint8Array(0); }
  #| }

///|
extern "js" fn headless_script() -> FixedArray[String] =
  #| () => globalThis.__kaguraHeadless ? [...(globalThis.__playkitScript ?? [])] : []

///|
extern "js" fn report_script_error(message : String) -> Unit =
  #| message => { (globalThis.__playkitErrors ??= []).push(message); }

///|
extern "js" fn publish_probe(
  width : Int32,
  height : Int32,
  snapshot : () -> String,
  spots : () -> String,
  tick : () -> Int32,
) -> Unit =
  #| (width, height, snapshot, spots, tick) => {
  #|   const state = () => JSON.parse(snapshot());
  #|   globalThis.playkit = { width, height, state, spots: () => JSON.parse(spots()), tick };
  #|   // Studio and `kagura play` read this one.
  #|   globalThis.kaguraGame = { snapshot: state };
  #| }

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
/// Text saved under this key in the browser, or "". Headless runs start with
/// whatever the tool put in `globalThis.__playkitStore`, normally nothing.
pub extern "js" fn load(key : String) -> String =
  #| key => {
  #|   if (globalThis.__kaguraHeadless) return globalThis.__playkitStore?.[key] ?? "";
  #|   try { return globalThis.localStorage?.getItem(key) ?? ""; } catch { return ""; }
  #| }

///|
pub extern "js" fn save(key : String, value : String) -> Unit =
  #| (key, value) => {
  #|   if (globalThis.__kaguraHeadless) return void ((globalThis.__playkitStore ??= {})[key] = value);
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
