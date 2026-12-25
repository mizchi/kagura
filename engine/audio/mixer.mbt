///|
/// MixerAudioContext wraps mizchi/audio's Mixer to implement AudioContext.
pub struct MixerAudioContext {
  mixer : @ma.Mixer
  mut player_map : Array[(PlayerId, @ma.VoiceId)]
  mut next_id : Int32
  mut bgm_player_id : PlayerId?
  mut bgm_fade_target : Double
  mut bgm_fade_speed : Double
  mut bgm_current_volume : Double
  mut bgm_outgoing_id : PlayerId?
  mut bgm_outgoing_volume : Double
  mut bgm_outgoing_fade_speed : Double
}

///|
pub fn MixerAudioContext::new(sample_rate : Int32) -> MixerAudioContext {
  {
    mixer: @ma.new_mixer(sample_rate),
    player_map: [],
    next_id: 1,
    bgm_player_id: None,
    bgm_fade_target: 1.0,
    bgm_fade_speed: 0.0,
    bgm_current_volume: 1.0,
    bgm_outgoing_id: None,
    bgm_outgoing_volume: 0.0,
    bgm_outgoing_fade_speed: 0.0,
  }
}

///|
fn MixerAudioContext::find_voice_id(
  self : MixerAudioContext,
  id : PlayerId,
) -> @ma.VoiceId? {
  for pair in self.player_map {
    let (pid, vid) = pair
    if pid.value == id.value {
      return Some(vid)
    }
  }
  None
}

///|
pub impl AudioContext for MixerAudioContext with fn create_player(self, clip) {
  let buffer = clip_to_audio_buffer(clip)
  let voice = @ma.new_voice_from_buffer(self.mixer, buffer, looping=clip.loop_)
  let voice_id = @ma.add_voice(self.mixer, voice)
  // Pause immediately - AudioContext contract expects Stopped initial state.
  // Using pause (not stop) so the voice is not garbage-collected by collect_stopped.
  let _ = @ma.pause_voice(self.mixer, voice_id)
  let player_id : PlayerId = { value: self.next_id, }
  self.next_id = self.next_id + 1
  self.player_map.push((player_id, voice_id))
  player_id
}

///|
pub impl AudioContext for MixerAudioContext with fn play(self, id) {
  match self.find_voice_id(id) {
    Some(vid) =>
      match @ma.find_voice(self.mixer, vid) {
        Some(voice) => voice.state = @ma.VoiceState::Playing
        None => ()
      }
    None => ()
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn pause(self, id) {
  match self.find_voice_id(id) {
    Some(vid) => {
      let _ = @ma.pause_voice(self.mixer, vid)
    }
    None => ()
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn stop(self, id) {
  match self.find_voice_id(id) {
    Some(vid) => {
      let _ = @ma.stop_voice(self.mixer, vid)
      // The mixer leaves the voice where it is.
      let _ = @ma.seek_voice(self.mixer, vid, 0)
    }
    None => ()
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn state(self, id) {
  match self.find_voice_id(id) {
    Some(vid) =>
      match @ma.voice_state(self.mixer, vid) {
        Some(@ma.VoiceState::Playing) => PlayerState::Playing
        Some(@ma.VoiceState::Paused) => PlayerState::Paused
        _ => PlayerState::Stopped
      }
    None => PlayerState::Stopped
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn set_volume(self, id, volume) {
  match self.find_voice_id(id) {
    Some(vid) =>
      match @ma.find_voice(self.mixer, vid) {
        Some(voice) => {
          let clamped = if volume < 0.0 {
            0.0
          } else if volume > 1.0 {
            1.0
          } else {
            volume
          }
          voice.gain = Float::from_double(clamped)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn set_pan(self, id, pan) {
  match self.find_voice_id(id) {
    Some(vid) =>
      match @ma.find_voice(self.mixer, vid) {
        Some(voice) => {
          let clamped = if pan < -1.0 {
            -1.0
          } else if pan > 1.0 {
            1.0
          } else {
            pan
          }
          voice.pan = Float::from_double(clamped)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn current_position(self, id) {
  // The mixer counts frames of the source, whatever its own rate is.
  match self.find_voice_id(id) {
    Some(vid) =>
      match
        (@ma.voice_position(self.mixer, vid), @ma.find_voice(self.mixer, vid)) {
        (Some(frames), Some(voice)) =>
          frames.to_double() / voice.sample_rate.to_double()
        _ => 0.0
      }
    None => 0.0
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn seek(self, id, position) {
  match self.find_voice_id(id) {
    Some(vid) =>
      match @ma.find_voice(self.mixer, vid) {
        Some(voice) => {
          let frame = (position * voice.sample_rate.to_double()).to_int()
          let _ = @ma.seek_voice(self.mixer, vid, frame)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub impl AudioContext for MixerAudioContext with fn dispose(self, id) {
  match self.find_voice_id(id) {
    Some(vid) => {
      let _ = @ma.stop_voice(self.mixer, vid)
      self.player_map = self.player_map.filter(fn(pair) {
        let (pid, _) = pair
        pid.value != id.value
      })
    }
    None => ()
  }
}

///|
/// Render audio frames into an output buffer.
pub fn MixerAudioContext::render(
  self : MixerAudioContext,
  frames : Int32,
  output : FixedArray[Float],
) -> Unit {
  @ma.tick(self.mixer, frames, output)
  // Protect managed voices from GC: set Stopped → Paused before collect
  for pair in self.player_map {
    let (_, vid) = pair
    match @ma.find_voice(self.mixer, vid) {
      Some(voice) =>
        if voice.state == @ma.VoiceState::Stopped {
          voice.state = @ma.VoiceState::Paused
        }
      None => ()
    }
  }
  @ma.collect_stopped(self.mixer)
}

///|
/// Play a BGM clip with looping. Stops any currently playing BGM.
pub fn MixerAudioContext::play_bgm(
  self : MixerAudioContext,
  clip : AudioClip,
  volume~ : Double = 1.0,
) -> Unit {
  // Stop existing BGM
  self.stop_bgm()
  // Create a looping clip
  let looping_clip = new_audio_clip(clip.format, clip.data, true)
  let id = self.create_player(looping_clip) catch { _ => return }
  let vol = clamp_volume(volume)
  self.set_volume(id, vol)
  self.play(id) catch {
    _ => ()
  }
  self.bgm_player_id = Some(id)
  self.bgm_current_volume = vol
  self.bgm_fade_target = vol
  self.bgm_fade_speed = 0.0
}

///|
/// Stop and dispose the current BGM and any outgoing BGM.
pub fn MixerAudioContext::stop_bgm(self : MixerAudioContext) -> Unit {
  self.dispose_outgoing_bgm()
  match self.bgm_player_id {
    Some(id) => {
      self.stop(id) catch {
        _ => ()
      }
      self.dispose(id)
      self.bgm_player_id = None
      self.bgm_fade_speed = 0.0
    }
    None => ()
  }
}

///|
/// Pause the current BGM.
pub fn MixerAudioContext::pause_bgm(self : MixerAudioContext) -> Unit {
  match self.bgm_player_id {
    Some(id) => self.pause(id) catch { _ => () }
    None => ()
  }
}

///|
/// Resume the current BGM.
pub fn MixerAudioContext::resume_bgm(self : MixerAudioContext) -> Unit {
  match self.bgm_player_id {
    Some(id) => self.play(id) catch { _ => () }
    None => ()
  }
}

///|
/// Set BGM volume immediately.
pub fn MixerAudioContext::set_bgm_volume(
  self : MixerAudioContext,
  volume : Double,
) -> Unit {
  let vol = clamp_volume(volume)
  self.bgm_current_volume = vol
  self.bgm_fade_target = vol
  self.bgm_fade_speed = 0.0
  match self.bgm_player_id {
    Some(id) => self.set_volume(id, vol)
    None => ()
  }
}

///|
/// Start a volume fade on the BGM.
pub fn MixerAudioContext::fade_bgm(
  self : MixerAudioContext,
  target_volume : Double,
  duration_seconds : Double,
) -> Unit {
  let target = clamp_volume(target_volume)
  self.bgm_fade_target = target
  if duration_seconds <= 0.0 {
    self.set_bgm_volume(target)
  } else {
    let diff = (target - self.bgm_current_volume).abs()
    self.bgm_fade_speed = diff / duration_seconds
  }
}

///|
/// Advance BGM fade by the given number of audio frames.
/// Call this once per audio tick from the engine loop.
pub fn MixerAudioContext::tick_bgm(
  self : MixerAudioContext,
  frames : Int32,
) -> Unit {
  let sample_rate = self.mixer.sample_rate
  let dt = frames.to_double() / sample_rate.to_double()
  // Process incoming BGM fade
  if self.bgm_fade_speed > 0.0 {
    match self.bgm_player_id {
      Some(id) => {
        let delta = self.bgm_fade_speed * dt
        let current = self.bgm_current_volume
        let target = self.bgm_fade_target
        let new_vol = if current < target {
          let v = current + delta
          if v >= target {
            target
          } else {
            v
          }
        } else {
          let v = current - delta
          if v <= target {
            target
          } else {
            v
          }
        }
        self.bgm_current_volume = new_vol
        self.set_volume(id, new_vol)
        if (new_vol - target).abs() < 0.0001 {
          self.bgm_current_volume = target
          self.bgm_fade_speed = 0.0
        }
      }
      None => self.bgm_fade_speed = 0.0
    }
  }
  // Process outgoing BGM fade
  if self.bgm_outgoing_fade_speed > 0.0 {
    match self.bgm_outgoing_id {
      Some(id) => {
        let delta = self.bgm_outgoing_fade_speed * dt
        let new_vol = self.bgm_outgoing_volume - delta
        if new_vol <= 0.0 {
          self.dispose_outgoing_bgm()
        } else {
          self.bgm_outgoing_volume = new_vol
          self.set_volume(id, new_vol)
        }
      }
      None => self.bgm_outgoing_fade_speed = 0.0
    }
  }
}

///|
/// Dispose the outgoing BGM player.
pub fn MixerAudioContext::dispose_outgoing_bgm(
  self : MixerAudioContext,
) -> Unit {
  match self.bgm_outgoing_id {
    Some(id) => {
      self.stop(id) catch {
        _ => ()
      }
      self.dispose(id)
      self.bgm_outgoing_id = None
      self.bgm_outgoing_volume = 0.0
      self.bgm_outgoing_fade_speed = 0.0
    }
    None => ()
  }
}

///|
/// Crossfade from the current BGM to a new BGM clip.
/// The old BGM fades out and the new BGM fades in over duration_seconds.
pub fn MixerAudioContext::crossfade_bgm(
  self : MixerAudioContext,
  clip : AudioClip,
  duration_seconds : Double,
  volume~ : Double = 1.0,
) -> Unit {
  let target_vol = clamp_volume(volume)
  // If there's already an outgoing BGM, dispose it immediately
  self.dispose_outgoing_bgm()
  // Move current BGM to outgoing slot
  match self.bgm_player_id {
    Some(id) => {
      self.bgm_outgoing_id = Some(id)
      self.bgm_outgoing_volume = self.bgm_current_volume
      if duration_seconds > 0.0 {
        self.bgm_outgoing_fade_speed = self.bgm_current_volume /
          duration_seconds
      } else {
        self.dispose_outgoing_bgm()
      }
    }
    None => ()
  }
  // Start new BGM at volume 0, fade in
  let looping_clip = new_audio_clip(clip.format, clip.data, true)
  let id = self.create_player(looping_clip) catch { _ => return }
  self.set_volume(id, 0.0)
  self.play(id) catch {
    _ => ()
  }
  self.bgm_player_id = Some(id)
  self.bgm_current_volume = 0.0
  self.bgm_fade_target = target_vol
  if duration_seconds > 0.0 {
    self.bgm_fade_speed = target_vol / duration_seconds
  } else {
    self.bgm_current_volume = target_vol
    self.set_volume(id, target_vol)
    self.bgm_fade_speed = 0.0
  }
}

///|
fn clamp_volume(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
pub extend MixerAudioContext with AudioContext::{
  state,
  set_pan,
  dispose,
  create_player,
  play,
  set_volume,
  stop,
  current_position,
  pause,
  seek,
}
