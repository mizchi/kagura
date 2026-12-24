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
  look : () -> String,
  play : (String) -> String,
) -> Unit =
  #| (snapshot, spots, tick, look, play) => {
  #|   globalThis.playkit = {
  #|     state: () => JSON.parse(snapshot()), spots: () => JSON.parse(spots()), tick,
  #|     /** What the screen says: texts, buttons, and problems found by looking. */
  #|     look: () => JSON.parse(look()),
  #|     /** Freeze the clock and play one script line now. Returns what went wrong, or "". */
  #|     play,
  #|     /** The sounds asked for since the last time this was called. */
  #|     heard: () => (globalThis.__playkitHeard ??= []).splice(0),
  #|   };
  #| }

///|
/// Pictures taken by the script, with what the game said at that moment.
extern "js" fn publish_shot(file : String, png : Bytes, ui : String) -> Unit =
  #| (file, png, ui) => {
  #|   const { state, tick, look } = globalThis.playkit;
  #|   (globalThis.__playkitShots ??= []).push(
  #|     { file, png, ui, state: state(), tick: tick(), look: look(), heard: globalThis.playkit.heard() });
  #| }

///|
/// Remember which sounds the game asked for, so a tool can tell without ears.
extern "js" fn host_heard(name : String) -> Unit =
  #| name => {
  #|   const names = (globalThis.__playkitHeard ??= []);
  #|   if (names.push(name) > 200) names.shift();
  #| }

///|
/// `kagura play` collects shots; the tools that render a last frame do not.
extern "js" fn wants_only_shots() -> Bool =
  #| () => globalThis.__kaguraHeadless != null && Array.isArray(globalThis.__playkitShots)

///|
fn headless_textures() -> Array[@engine.HeadlessTexture] {
  @engine.headless_textures()
}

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
/// The page's `?seed=`, or a different number every visit. Headless runs always
/// get 1 so a capture is reproducible.
pub extern "js" fn host_seed() -> Int32 =
  #| () => {
  #|   if (globalThis.__kaguraHeadless) return Number(globalThis.__playkitSeed ?? 1) | 0;
  #|   const asked = Number(new URLSearchParams(globalThis.location?.search ?? "").get("seed"));
  #|   return Number.isInteger(asked) && asked > 0 ? asked | 0 : 1 + Math.floor(Math.random() * 1e6);
  #| }

///|
/// The name given to `kagura play --start`, or the page's `?start=`. "" for the
/// beginning. A game that knows the name can begin at that moment.
pub extern "js" fn host_start() -> String =
  #| () => {
  #|   if (globalThis.__kaguraHeadless) return String(globalThis.__playkitStart ?? "");
  #|   return new URLSearchParams(globalThis.location?.search ?? "").get("start") ?? "";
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
