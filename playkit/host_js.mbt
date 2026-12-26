///|
/// Whether a tool renders this run on the CPU, without a page or a GPU.
pub extern "js" fn is_headless() -> Bool =
  #| () => globalThis.__kaguraHeadless != null

///|
extern "js" fn headless_script() -> FixedArray[String] =
  #| () => globalThis.__kaguraHeadless ? [...(globalThis.__playkitScript ?? [])] : []

///|
/// For whoever captures a frame, and for whoever reads the console.
extern "js" fn report_script_error(message : String) -> Unit =
  #| message => { (globalThis.__playkitErrors ??= []).push(message); console.error(message); }

///|
extern "js" fn publish_probe(
  width : Int32,
  height : Int32,
  snapshot : () -> String,
  spots : () -> String,
  tick : () -> Int32,
  ready : () -> Bool,
  read : (String) -> String,
  play : (FixedArray[String]) -> String,
  play_on : () -> String,
) -> Unit =
  #| (width, height, snapshot, spots, tick, ready, read, play, playOn) => {
  #|   const state = () => JSON.parse(snapshot());
  #|   globalThis.playkit = {
  #|     width, height, state, spots: () => JSON.parse(spots()), tick,
  #|     /** Whether the game's pictures and sounds have arrived, or will not. */
  #|     ready,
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
/// From here on time passes only as a script says.
extern "js" fn wait_for_script() -> Unit =
  #| () => { globalThis.__playkitWaits = true; }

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
/// Replace the text under this key by what `change` makes of it. True once the
/// text is stored. For what several windows add to, such as a record: with `load`
/// and `save` apart, one window can undo what another has saved in between.
pub fn update(key : String, change : (String) -> String) -> Bool {
  let before = load(key)
  let after = change(before)
  if after == before {
    return true
  }
  save(key, after)
  load(key) == after
}

///|
/// Whether anybody can hear something. If so, the page's shared AudioContext is
/// there, which browsers only start after a gesture.
extern "js" fn host_sounds() -> Bool =
  #| () => {
  #|   if (globalThis.__kaguraHeadless || globalThis.__playkitMuted) return false;
  #|   const Context = globalThis.AudioContext ?? globalThis.webkitAudioContext;
  #|   if (!Context || globalThis.navigator?.userActivation?.hasBeenActive === false) return false;
  #|   const audio = (globalThis.__playkitAudio ??= new Context());
  #|   if (audio.state === "suspended") audio.resume();
  #|   globalThis.__playkitNotes ??= new Map();
  #|   return true;
  #| }

///|
/// Decode a sound file, which needs no click yet.
extern "js" fn host_record(
  file : Int32,
  bytes : Bytes,
  done : (Double) -> Unit,
) -> Unit =
  #| (file, bytes, done) => {
  #|   const Context = globalThis.OfflineAudioContext ?? globalThis.webkitOfflineAudioContext;
  #|   // Without ears only its length matters.
  #|   if (globalThis.__kaguraHeadless || !Context) { done(0); return; }
  #|   new Context(1, 1, 48000).decodeAudioData(bytes.slice().buffer).then(sound => {
  #|     (globalThis.__playkitRecordings ??= new Map()).set(file, sound);
  #|     done(sound.duration);
  #|   }, () => done(-1));
  #| }

///|
fn host_recording(id : Int32, file : Int32, gain : Double) -> Unit {
  if host_sounds() {
    start_recording(id, file, gain)
  }
}

///|
extern "js" fn start_recording(id : Int32, file : Int32, gain : Double) -> Unit =
  #| (id, file, gain) => {
  #|   const audio = globalThis.__playkitAudio, notes = globalThis.__playkitNotes;
  #|   const note = audio.createBufferSource(), volume = audio.createGain(), fade = audio.createGain();
  #|   note.buffer = globalThis.__playkitRecordings.get(file);
  #|   volume.gain.setValueAtTime(gain, audio.currentTime);
  #|   note.connect(volume).connect(fade).connect(audio.destination);
  #|   note.start();
  #|   notes.set(id, { note, fade });
  #|   note.onended = () => notes.delete(id);
  #| }

///|
/// One enveloped oscillator note.
fn host_tone(
  id : Int32,
  wave : String,
  from : Double,
  to : Double,
  delay_ms : Double,
  length_ms : Double,
  gain : Double,
) -> Unit {
  if host_sounds() {
    start_tone(id, wave, from, to, delay_ms, length_ms, gain)
  }
}

///|
extern "js" fn start_tone(
  id : Int32,
  wave : String,
  from : Double,
  to : Double,
  delay_ms : Double,
  length_ms : Double,
  gain : Double,
) -> Unit =
  #| (id, wave, from, to, delay, length, gain) => {
  #|   const audio = globalThis.__playkitAudio, notes = globalThis.__playkitNotes;
  #|   const start = audio.currentTime + delay / 1000, end = start + length / 1000;
  #|   const note = audio.createOscillator(), volume = audio.createGain(), fade = audio.createGain();
  #|   note.type = wave;
  #|   note.frequency.setValueAtTime(from, start);
  #|   note.frequency.exponentialRampToValueAtTime(Math.max(20, to), end);
  #|   volume.gain.setValueAtTime(gain, start);
  #|   volume.gain.exponentialRampToValueAtTime(0.0001, end);
  #|   note.connect(volume).connect(fade).connect(audio.destination);
  #|   note.start(start);
  #|   note.stop(end);
  #|   notes.set(id, { note, fade });
  #|   note.onended = () => notes.delete(id);
  #| }

///|
/// Whether this note sounds, or is still to come.
extern "js" fn host_sounding(id : Int32) -> Bool =
  #| id => globalThis.__playkitNotes?.has(id) === true

///|
/// Stop these notes, whether they sound or are still to come. They fade out over a
/// few hundredths of a second: cut off at once, they would click.
extern "js" fn host_hush(ids : FixedArray[Int32]) -> Unit =
  #| ids => {
  #|   const audio = globalThis.__playkitAudio, notes = globalThis.__playkitNotes;
  #|   for (const id of audio ? ids : []) {
  #|     const sound = notes.get(id);
  #|     sound?.fade.gain.setTargetAtTime(0, audio.currentTime, 0.012);
  #|     sound?.note.stop(audio.currentTime + 0.06);
  #|   }
  #| }

///|
/// Turn all sounds off or on again; `run` does it for the M key. A recording can
/// be long, so what sounds already stops as well.
pub fn toggle_mute() -> Unit {
  host_hush(flip_mute())
}

///|
/// The notes to stop.
extern "js" fn flip_mute() -> FixedArray[Int32] =
  #| () => {
  #|   globalThis.__playkitMuted = !globalThis.__playkitMuted;
  #|   return globalThis.__playkitMuted ? [...(globalThis.__playkitNotes?.keys() ?? [])] : [];
  #| }

///|
fn publish_ui(build : () -> @ui.UISnapshot) -> Unit {
  @ui.publish_ui_snapshot_lazy(build)
}
