///|
/// Audio subsystem contracts.
///
/// Reference:
/// - Ebiten audio package (Context, Player, stream)
/// - Web Audio API / native audio backends

///|
#derive(Debug)
pub struct AudioFormat {
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
}

///|
pub impl Show for AudioFormat with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub fn default_audio_format() -> AudioFormat {
  { sample_rate: 44100, channels: 2, bits_per_sample: 16, }
}

///|
pub fn cd_quality_format() -> AudioFormat {
  { sample_rate: 44100, channels: 2, bits_per_sample: 16, }
}

///|
pub fn mono_format(sample_rate : Int32) -> AudioFormat {
  { sample_rate, channels: 1, bits_per_sample: 16, }
}

///|
pub fn pcm16_format(sample_rate : Int32, channels : Int32) -> AudioFormat {
  { sample_rate, channels, bits_per_sample: 16, }
}

///|
pub fn bytes_per_sample(format : AudioFormat) -> Int32 {
  format.bits_per_sample / 8 * format.channels
}

///|
pub fn samples_to_bytes(format : AudioFormat, sample_count : Int32) -> Int32 {
  sample_count * bytes_per_sample(format)
}

///|
pub fn bytes_to_samples(format : AudioFormat, byte_count : Int32) -> Int32 {
  let bps = bytes_per_sample(format)
  if bps <= 0 {
    0
  } else {
    byte_count / bps
  }
}

///|
pub fn duration_to_samples(format : AudioFormat, seconds : Double) -> Int32 {
  (format.sample_rate.to_double() * seconds).to_int()
}

///|
pub fn samples_to_duration(
  format : AudioFormat,
  sample_count : Int32,
) -> Double {
  if format.sample_rate <= 0 {
    0.0
  } else {
    sample_count.to_double() / format.sample_rate.to_double()
  }
}

///|
#derive(Debug)
pub enum PlayerState {
  Stopped
  Playing
  Paused
}

///|
pub impl Show for PlayerState with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub(all) struct PlayerId {
  value : Int32
}

///|
pub impl Show for PlayerId with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub struct AudioClip {
  format : AudioFormat
  data : Bytes
  loop_ : Bool
}

///|
pub impl Show for AudioClip with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub fn new_audio_clip(
  format : AudioFormat,
  data : Bytes,
  loop_ : Bool,
) -> AudioClip {
  { format, data, loop_, }
}

///|
pub fn clip_sample_count(clip : AudioClip) -> Int32 {
  bytes_to_samples(clip.format, clip.data.length())
}

///|
pub fn clip_duration(clip : AudioClip) -> Double {
  samples_to_duration(clip.format, clip_sample_count(clip))
}

///|
pub trait AudioStream {
  /// Read PCM samples into the buffer. Returns number of bytes read.
  fn read(Self, buf : FixedArray[Byte], length : Int32) -> Int32
  /// Total length in bytes, or -1 if unknown (e.g., streaming).
  fn content_length(Self) -> Int32
}

///|
pub trait AudioContext {
  /// Create a player for the given clip.
  fn create_player(Self, clip : AudioClip) -> PlayerId raise
  /// Start playback.
  fn play(Self, id : PlayerId) -> Unit raise
  /// Pause playback.
  fn pause(Self, id : PlayerId) -> Unit raise
  /// Stop and rewind.
  fn stop(Self, id : PlayerId) -> Unit raise
  /// Get current state.
  fn state(Self, id : PlayerId) -> PlayerState
  /// Set volume (0.0 to 1.0).
  fn set_volume(Self, id : PlayerId, volume : Double) -> Unit
  /// Get current playback position in seconds.
  fn current_position(Self, id : PlayerId) -> Double
  /// Seek to position in seconds.
  fn seek(Self, id : PlayerId, position : Double) -> Unit raise
  /// Set stereo pan (-1.0 left, 0.0 center, 1.0 right).
  fn set_pan(Self, id : PlayerId, pan : Double) -> Unit
  /// Dispose player.
  fn dispose(Self, id : PlayerId) -> Unit
}

///|
pub extend AudioFormat with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AudioFormat with Show::{to_string, output}

///|
pub extend PlayerState with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PlayerState with Show::{to_string, output}

///|
pub extend PlayerId with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PlayerId with Show::{to_string, output}

///|
pub extend AudioClip with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AudioClip with Show::{to_string, output}
