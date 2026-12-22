///|
/// Audio output hooks for backend integration (Web Audio API / native audio).
pub struct AudioOutputHooks {
  /// Initialize the audio output device with the given format. Returns true on success.
  try_initialize : (AudioFormat) -> Bool
  /// Write PCM frames to the output device. Returns number of frames written.
  write_frames : (FixedArray[Float], Int32) -> Int32
  /// Suspend audio output (e.g., tab hidden, app backgrounded).
  suspend : () -> Unit
  /// Resume audio output after suspend.
  resume_playback : () -> Unit
  /// Close the audio output device and release resources.
  close : () -> Unit
  /// Query the actual output latency in seconds. Returns 0.0 if unknown.
  output_latency : () -> Double
}

///|
pub fn new_audio_output_hooks(
  try_initialize : (AudioFormat) -> Bool,
  write_frames : (FixedArray[Float], Int32) -> Int32,
  suspend : () -> Unit,
  resume_playback : () -> Unit,
  close : () -> Unit,
) -> AudioOutputHooks {
  {
    try_initialize,
    write_frames,
    suspend,
    resume_playback,
    close,
    output_latency: default_audio_output_latency,
  }
}

///|
pub fn new_audio_output_hooks_full(
  try_initialize : (AudioFormat) -> Bool,
  write_frames : (FixedArray[Float], Int32) -> Int32,
  suspend : () -> Unit,
  resume_playback : () -> Unit,
  close : () -> Unit,
  output_latency : () -> Double,
) -> AudioOutputHooks {
  {
    try_initialize,
    write_frames,
    suspend,
    resume_playback,
    close,
    output_latency,
  }
}

///|
fn default_audio_try_initialize(_format : AudioFormat) -> Bool {
  false
}

///|
fn default_audio_write_frames(
  _output : FixedArray[Float],
  _frames : Int32,
) -> Int32 {
  0
}

///|
fn default_audio_suspend() -> Unit {
  ()
}

///|
fn default_audio_resume() -> Unit {
  ()
}

///|
fn default_audio_close() -> Unit {
  ()
}

///|
fn default_audio_output_latency() -> Double {
  0.0
}

///|
fn default_audio_output_hooks() -> AudioOutputHooks {
  new_audio_output_hooks(
    default_audio_try_initialize, default_audio_write_frames, default_audio_suspend,
    default_audio_resume, default_audio_close,
  )
}

///|
let audio_output_hooks : Ref[AudioOutputHooks] = Ref(
  default_audio_output_hooks(),
)

///|
pub fn set_audio_output_hooks(hooks : AudioOutputHooks) -> Unit {
  audio_output_hooks.val = hooks
}

///|
pub fn reset_audio_output_hooks() -> Unit {
  audio_output_hooks.val = default_audio_output_hooks()
}

///|
pub fn audio_try_initialize(format : AudioFormat) -> Bool {
  (audio_output_hooks.val.try_initialize)(format)
}

///|
pub fn audio_write_frames(output : FixedArray[Float], frames : Int32) -> Int32 {
  (audio_output_hooks.val.write_frames)(output, frames)
}

///|
pub fn audio_suspend() -> Unit {
  (audio_output_hooks.val.suspend)()
}

///|
pub fn audio_resume() -> Unit {
  (audio_output_hooks.val.resume_playback)()
}

///|
pub fn audio_close() -> Unit {
  (audio_output_hooks.val.close)()
}

///|
pub fn audio_output_latency() -> Double {
  (audio_output_hooks.val.output_latency)()
}

///|
#derive(Debug)
pub struct AudioOutputStats {
  initialized : Bool
  frames_written : Int32
  suspended : Bool
}

///|
pub impl Show for AudioOutputStats with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
/// Render audio from a MixerAudioContext and write to output hooks.
/// Returns the number of frames actually written.
pub fn audio_render_and_write(
  mixer : MixerAudioContext,
  frames : Int32,
) -> Int32 {
  let channels = 2 // stereo
  let buf : FixedArray[Float] = FixedArray::make(frames * channels, 0.0)
  mixer.render(frames, buf)
  audio_write_frames(buf, frames)
}

///|
/// Create default AudioOutputStats.
pub fn default_audio_output_stats() -> AudioOutputStats {
  { initialized: false, frames_written: 0, suspended: false, }
}

///|
/// Create a tracked AudioOutputHooks wrapper that updates stats.
pub fn new_tracked_audio_output_hooks(
  inner : AudioOutputHooks,
  stats : Ref[AudioOutputStats],
) -> AudioOutputHooks {
  {
    try_initialize: fn(fmt) {
      let ok = (inner.try_initialize)(fmt)
      if ok {
        stats.val = { ..stats.val, initialized: true, }
      }
      ok
    },
    write_frames: fn(output, frames) {
      let written = (inner.write_frames)(output, frames)
      stats.val = {
        ..stats.val,
        frames_written: stats.val.frames_written + written,
      }
      written
    },
    suspend: fn() {
      (inner.suspend)()
      stats.val = { ..stats.val, suspended: true, }
    },
    resume_playback: fn() {
      (inner.resume_playback)()
      stats.val = { ..stats.val, suspended: false, }
    },
    close: inner.close,
    output_latency: inner.output_latency,
  }
}

///|
pub extend AudioOutputStats with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AudioOutputStats with Show::{to_string, output}
