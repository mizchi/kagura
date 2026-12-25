///|
fn approx(a : Double, b : Double) -> Bool {
  (a - b).abs() < 0.01
}

///|
test "default_audio_format" {
  let fmt = default_audio_format()
  assert_eq(fmt.sample_rate, 44100)
  assert_eq(fmt.channels, 2)
  assert_eq(fmt.bits_per_sample, 16)
}

///|
test "bytes_per_sample" {
  let fmt = default_audio_format()
  // 16-bit stereo = 4 bytes per sample
  assert_eq(bytes_per_sample(fmt), 4)
  let mono = mono_format(22050)
  // 16-bit mono = 2 bytes per sample
  assert_eq(bytes_per_sample(mono), 2)
}

///|
test "sample byte conversion" {
  let fmt = default_audio_format()
  assert_eq(samples_to_bytes(fmt, 100), 400)
  assert_eq(bytes_to_samples(fmt, 400), 100)
}

///|
test "duration conversion" {
  let fmt = default_audio_format()
  let samples = duration_to_samples(fmt, 1.0)
  assert_eq(samples, 44100)
  let dur = samples_to_duration(fmt, 44100)
  assert_true(approx(dur, 1.0))
}

///|
test "clip_duration" {
  let fmt = default_audio_format()
  // 1 second of audio = 44100 * 4 bytes
  let data = Bytes::make(44100 * 4, 0)
  let clip = new_audio_clip(fmt, data, false)
  assert_eq(clip_sample_count(clip), 44100)
  assert_true(approx(clip_duration(clip), 1.0))
}

///|
test "SimpleAudioContext create and play" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let data = Bytes::make(1000, 0)
  let clip = new_audio_clip(default_audio_format(), data, false)
  let id = ctx.create_player(clip)
  assert_eq(ctx.player_count(), 1)
  // Initial state is stopped
  match ctx.state(id) {
    PlayerState::Stopped => ()
    _ => fail("expected Stopped")
  }
  ctx.play(id)
  match ctx.state(id) {
    PlayerState::Playing => ()
    _ => fail("expected Playing")
  }
  ctx.pause(id)
  match ctx.state(id) {
    PlayerState::Paused => ()
    _ => fail("expected Paused")
  }
  ctx.stop(id)
  match ctx.state(id) {
    PlayerState::Stopped => ()
    _ => fail("expected Stopped")
  }
}

///|
test "SimpleAudioContext volume" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let data = Bytes::make(1000, 0)
  let clip = new_audio_clip(default_audio_format(), data, false)
  let id = ctx.create_player(clip)
  ctx.set_volume(id, 0.5)
  // Volume is clamped
  ctx.set_volume(id, -0.5)
  ctx.set_volume(id, 2.0)
}

///|
test "SimpleAudioContext tick advances position" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let fmt = default_audio_format()
  let data = Bytes::make(44100 * 4, 0) // 1 second
  let clip = new_audio_clip(fmt, data, false)
  let id = ctx.create_player(clip)
  ctx.play(id)
  // Advance 22050 samples (0.5s)
  ctx.tick(22050)
  assert_true(approx(ctx.current_position(id), 0.5))
  // Advance past end
  ctx.tick(44100)
  // Should stop (non-looping)
  match ctx.state(id) {
    PlayerState::Stopped => ()
    _ => fail("expected Stopped after end")
  }
}

///|
test "SimpleAudioContext tick loops" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let fmt = default_audio_format()
  let data = Bytes::make(44100 * 4, 0) // 1 second
  let clip = new_audio_clip(fmt, data, true) // looping
  let id = ctx.create_player(clip)
  ctx.play(id)
  // Advance past end
  ctx.tick(66150) // 1.5 seconds
  // Should still be playing (looping)
  match ctx.state(id) {
    PlayerState::Playing => ()
    _ => fail("expected Playing for loop")
  }
  // Position should wrap around to ~0.5s
  assert_true(approx(ctx.current_position(id), 0.5))
}

///|
test "SimpleAudioContext seek" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let fmt = default_audio_format()
  let data = Bytes::make(44100 * 4, 0)
  let clip = new_audio_clip(fmt, data, false)
  let id = ctx.create_player(clip)
  ctx.seek(id, 0.5)
  assert_true(approx(ctx.current_position(id), 0.5))
}

///|
test "SimpleAudioContext dispose" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let data = Bytes::make(1000, 0)
  let clip = new_audio_clip(default_audio_format(), data, false)
  let id = ctx.create_player(clip)
  assert_eq(ctx.player_count(), 1)
  ctx.dispose(id)
  assert_eq(ctx.player_count(), 0)
}

///|
test "audio_buffer_to_clip roundtrip" {
  // Create a simple AudioBuffer with known samples
  let buffer = @ma.new_audio_buffer(1, 44100, 4)
  @ma.set_sample(buffer, 0, 0, 0.0)
  @ma.set_sample(buffer, 1, 0, 0.5)
  @ma.set_sample(buffer, 2, 0, -0.5)
  @ma.set_sample(buffer, 3, 0, 1.0)
  let clip = audio_buffer_to_clip(buffer, false)
  assert_eq(clip.format.sample_rate, 44100)
  assert_eq(clip.format.channels, 1)
  assert_eq(clip_sample_count(clip), 4)
  // Roundtrip back
  let buffer2 = clip_to_audio_buffer(clip)
  assert_eq(@ma.frame_count(buffer2), 4)
  // Check samples are approximately preserved
  assert_true((@ma.get_sample(buffer2, 0, 0) - 0.0).abs() < 0.001)
  assert_true((@ma.get_sample(buffer2, 1, 0) - 0.5).abs() < 0.001)
  assert_true((@ma.get_sample(buffer2, 2, 0) - -0.5).abs() < 0.001)
  assert_true((@ma.get_sample(buffer2, 3, 0) - 1.0).abs() < 0.001)
}

///|
test "audio_buffer_to_clip stereo" {
  let buffer = @ma.new_audio_buffer(2, 48000, 2)
  @ma.set_sample(buffer, 0, 0, 0.25)
  @ma.set_sample(buffer, 0, 1, -0.25)
  @ma.set_sample(buffer, 1, 0, 0.75)
  @ma.set_sample(buffer, 1, 1, -0.75)
  let clip = audio_buffer_to_clip(buffer, true)
  assert_eq(clip.format.channels, 2)
  assert_eq(clip.format.sample_rate, 48000)
  assert_eq(clip.loop_, true)
  assert_eq(clip_sample_count(clip), 2)
}

///|
test "MixerAudioContext create and lifecycle" {
  let ctx = MixerAudioContext::new(44100)
  let fmt : AudioFormat = {
    sample_rate: 44100,
    channels: 1,
    bits_per_sample: 16,
  }
  let data = Bytes::make(44100 * 2, 0) // 1 second mono 16-bit
  let clip = new_audio_clip(fmt, data, false)
  let id = ctx.create_player(clip)
  // Initial state is Paused (voice is paused to prevent GC, not stopped)
  match ctx.state(id) {
    PlayerState::Paused => ()
    _ => fail("expected Paused")
  }
}

///|
test "detect_audio_format" {
  // Unknown format
  let unknown = Bytes::make(10, 0)
  assert_eq(detect_audio_format(unknown), "")
  // WAV magic bytes
  let wav_bytes = Bytes::from_array([
    b'R', b'I', b'F', b'F', b'\x00', b'\x00', b'\x00', b'\x00',
  ])
  assert_eq(detect_audio_format(wav_bytes), "wav")
  // OGG magic bytes
  let ogg_bytes = Bytes::from_array([
    b'O', b'g', b'g', b'S', b'\x00', b'\x00', b'\x00', b'\x00',
  ])
  assert_eq(detect_audio_format(ogg_bytes), "ogg")
}

///|
test "decode_audio_clip_auto unknown returns None" {
  let data = Bytes::make(10, 0)
  let result = decode_audio_clip_auto(data, false)
  match result {
    None => ()
    Some(_) => fail("expected None for unknown format")
  }
}

///|
test "AudioClipStream read full" {
  let fmt = mono_format(44100)
  // 10 bytes of data
  let data = Bytes::from_array([
    b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08', b'\x09',
    b'\x0A',
  ])
  let clip = new_audio_clip(fmt, data, false)
  let stream = AudioClipStream::new(clip)
  assert_eq(stream.content_length(), 10)
  assert_eq(stream.remaining(), 10)

  let buf : FixedArray[Byte] = FixedArray::make(20, b'\x00')
  let n = stream.read(buf, 20)
  assert_eq(n, 10) // Only 10 bytes available
  assert_eq(buf[0], b'\x01')
  assert_eq(buf[9], b'\x0A')
  assert_eq(stream.remaining(), 0)
}

///|
test "AudioClipStream partial read" {
  let fmt = mono_format(44100)
  let data = Bytes::from_array([
    b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06',
  ])
  let clip = new_audio_clip(fmt, data, false)
  let stream = AudioClipStream::new(clip)

  // Read first 3 bytes
  let buf : FixedArray[Byte] = FixedArray::make(10, b'\x00')
  let n1 = stream.read(buf, 3)
  assert_eq(n1, 3)
  assert_eq(buf[0], b'\x01')
  assert_eq(buf[2], b'\x03')
  assert_eq(stream.remaining(), 3)

  // Read remaining 3 bytes
  let n2 = stream.read(buf, 10)
  assert_eq(n2, 3)
  assert_eq(buf[0], b'\x04')
  assert_eq(buf[2], b'\x06')
  assert_eq(stream.remaining(), 0)
}

///|
test "AudioClipStream reset" {
  let fmt = mono_format(44100)
  let data = Bytes::from_array([b'\x0A', b'\x0B'])
  let clip = new_audio_clip(fmt, data, false)
  let stream = AudioClipStream::new(clip)

  let buf : FixedArray[Byte] = FixedArray::make(10, b'\x00')
  let _ = stream.read(buf, 10)
  assert_eq(stream.remaining(), 0)

  stream.reset()
  assert_eq(stream.remaining(), 2)
  let n = stream.read(buf, 10)
  assert_eq(n, 2)
  assert_eq(buf[0], b'\x0A')
}

///|
test "BufferedAudioStream push and read" {
  let stream = BufferedAudioStream::new()
  assert_eq(stream.content_length(), -1) // Unknown until finalized
  assert_eq(stream.has_data(), false)

  // Push first chunk
  stream.push_chunk(Bytes::from_array([b'\x01', b'\x02', b'\x03']))
  assert_eq(stream.buffered_bytes(), 3)
  assert_eq(stream.has_data(), true)

  // Read 2 bytes
  let buf : FixedArray[Byte] = FixedArray::make(10, b'\x00')
  let n1 = stream.read(buf, 2)
  assert_eq(n1, 2)
  assert_eq(buf[0], b'\x01')
  assert_eq(buf[1], b'\x02')
  assert_eq(stream.buffered_bytes(), 1)

  // Push second chunk
  stream.push_chunk(Bytes::from_array([b'\x04', b'\x05']))
  assert_eq(stream.buffered_bytes(), 3) // 1 remaining + 2 new

  // Read across chunk boundary
  let n2 = stream.read(buf, 10)
  assert_eq(n2, 3)
  assert_eq(buf[0], b'\x03') // End of first chunk
  assert_eq(buf[1], b'\x04') // Start of second chunk
  assert_eq(buf[2], b'\x05')
}

///|
test "BufferedAudioStream finalize" {
  let stream = BufferedAudioStream::new()
  stream.push_chunk(Bytes::from_array([b'\x01', b'\x02']))
  stream.push_chunk(Bytes::from_array([b'\x03']))
  assert_eq(stream.is_finalized(), false)
  assert_eq(stream.content_length(), -1)

  stream.finalize()
  assert_eq(stream.is_finalized(), true)
  assert_eq(stream.content_length(), 3)
}

///|
test "BufferedAudioStream reset" {
  let stream = BufferedAudioStream::new()
  stream.push_chunk(Bytes::from_array([b'\x01', b'\x02', b'\x03']))

  let buf : FixedArray[Byte] = FixedArray::make(10, b'\x00')
  let _ = stream.read(buf, 10)
  assert_eq(stream.buffered_bytes(), 0)

  stream.reset()
  assert_eq(stream.buffered_bytes(), 3)
  let n = stream.read(buf, 10)
  assert_eq(n, 3)
  assert_eq(buf[0], b'\x01')
}

///|
test "BufferedAudioStream empty read" {
  let stream = BufferedAudioStream::new()
  let buf : FixedArray[Byte] = FixedArray::make(10, b'\x00')
  let n = stream.read(buf, 10)
  assert_eq(n, 0)
}

///|
test "SimpleAudioContext multiple players" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let fmt = default_audio_format()
  let data = Bytes::make(44100 * 4, 0)
  let ids : Array[PlayerId] = []
  for _i in 0..<5 {
    let clip = new_audio_clip(fmt, data, false)
    ids.push(ctx.create_player(clip))
  }
  assert_eq(ctx.player_count(), 5)
  // Play some, pause others
  ctx.play(ids[0])
  ctx.play(ids[2])
  ctx.play(ids[4])
  ctx.pause(ids[2])
  match ctx.state(ids[0]) {
    PlayerState::Playing => ()
    _ => panic()
  }
  match ctx.state(ids[1]) {
    PlayerState::Stopped => ()
    _ => panic()
  }
  match ctx.state(ids[2]) {
    PlayerState::Paused => ()
    _ => panic()
  }
  // Dispose one
  ctx.dispose(ids[3])
  assert_eq(ctx.player_count(), 4)
}

///|
test "SimpleAudioContext seek negative resets to zero" {
  let ctx = SimpleAudioContext::new(default_audio_format())
  let fmt = default_audio_format()
  let data = Bytes::make(44100 * 4, 0) // 1 second
  let clip = new_audio_clip(fmt, data, false)
  let id = ctx.create_player(clip)
  ctx.seek(id, 0.5)
  assert_true(approx(ctx.current_position(id), 0.5))
  ctx.seek(id, 0.0)
  assert_true(approx(ctx.current_position(id), 0.0))
}

///|
test "AudioClipStream read zero bytes" {
  let fmt = mono_format(44100)
  let data = Bytes::from_array([b'\x01', b'\x02'])
  let clip = new_audio_clip(fmt, data, false)
  let stream = AudioClipStream::new(clip)
  let buf : FixedArray[Byte] = FixedArray::make(10, b'\x00')
  let n = stream.read(buf, 0)
  assert_eq(n, 0)
  assert_eq(stream.remaining(), 2)
}

///|
test "clip_to_audio_buffer preserves sample count" {
  let fmt : AudioFormat = {
    sample_rate: 44100,
    channels: 1,
    bits_per_sample: 16,
  }
  // 100 frames * 1ch * 2bytes = 200 bytes
  let data = Bytes::make(200, 0)
  let clip = new_audio_clip(fmt, data, false)
  let buffer = clip_to_audio_buffer(clip)
  assert_eq(@ma.frame_count(buffer), 100)
}

///|
#cfg(target="js")
extern "js" fn is_compact_pcm(samples : FixedArray[Float]) -> Bool =
  #| samples => samples instanceof Float32Array

///|
#cfg(target="js")
test "decoded PCM uses compact Float32 storage on JS" {
  let clip = new_audio_clip(mono_format(44100), Bytes::make(200, 0), false)
  assert_true(is_compact_pcm(clip_to_audio_buffer(clip).data))
}

///|
test "compact PCM preserves every signed 16-bit sample" {
  let bytes = FixedArray::make(65536 * 2, b'\x00')
  for i in 0..<65536 {
    bytes[i * 2] = (i & 255).to_byte()
    bytes[i * 2 + 1] = (i >> 8).to_byte()
  }
  let clip = new_audio_clip(
    mono_format(44100),
    Bytes::from_array(bytes[:]),
    false,
  )
  let buffer = clip_to_audio_buffer(clip)
  for i in 0..<65536 {
    let signed = if i >= 32768 { i - 65536 } else { i }
    assert_eq(@ma.get_sample(buffer, i, 0), Float::from_int(signed) / 32767.0)
  }
}

///|
test "mono_format creates correct format" {
  let fmt = mono_format(22050)
  assert_eq(fmt.sample_rate, 22050)
  assert_eq(fmt.channels, 1)
  assert_eq(fmt.bits_per_sample, 16)
}

///|
test "audio output hooks can be set and reset" {
  let init_calls : Ref[Int32] = Ref(0)
  let write_calls : Ref[Int32] = Ref(0)
  let suspend_calls : Ref[Int32] = Ref(0)
  let resume_calls : Ref[Int32] = Ref(0)
  let close_calls : Ref[Int32] = Ref(0)
  set_audio_output_hooks(
    new_audio_output_hooks(
      fn(_fmt) {
        init_calls.val = init_calls.val + 1
        true
      },
      fn(_output, _frames) {
        write_calls.val = write_calls.val + 1
        128
      },
      fn() { suspend_calls.val = suspend_calls.val + 1 },
      fn() { resume_calls.val = resume_calls.val + 1 },
      fn() { close_calls.val = close_calls.val + 1 },
    ),
  )
  let ok = audio_try_initialize(default_audio_format())
  assert_true(ok)
  assert_eq(init_calls.val, 1)
  let buf : FixedArray[Float] = FixedArray::make(256, 0.0)
  let written = audio_write_frames(buf, 128)
  assert_eq(written, 128)
  assert_eq(write_calls.val, 1)
  audio_suspend()
  assert_eq(suspend_calls.val, 1)
  audio_resume()
  assert_eq(resume_calls.val, 1)
  audio_close()
  assert_eq(close_calls.val, 1)
  reset_audio_output_hooks()
}

///|
test "audio output hooks default returns false and zero" {
  reset_audio_output_hooks()
  let ok = audio_try_initialize(default_audio_format())
  assert_true(!ok)
  let buf : FixedArray[Float] = FixedArray::make(256, 0.0)
  let written = audio_write_frames(buf, 128)
  assert_eq(written, 0)
  assert_eq(audio_output_latency(), 0.0)
}

///|
test "default_audio_output_stats" {
  let stats = default_audio_output_stats()
  assert_eq(stats.initialized, false)
  assert_eq(stats.frames_written, 0)
  assert_eq(stats.suspended, false)
}

///|
test "audio_render_and_write calls mixer and hooks" {
  let written_ref : Ref[Int32] = Ref(0)
  set_audio_output_hooks(
    new_audio_output_hooks(
      fn(_fmt) { true },
      fn(_output, frames) {
        written_ref.val = written_ref.val + frames
        frames
      },
      fn() {  },
      fn() {  },
      fn() {  },
    ),
  )
  let ctx = MixerAudioContext::new(44100)
  let result = audio_render_and_write(ctx, 256)
  assert_eq(result, 256)
  assert_eq(written_ref.val, 256)
  reset_audio_output_hooks()
}

///|
test "tracked hooks updates stats on initialize" {
  let stats : Ref[AudioOutputStats] = Ref(default_audio_output_stats())
  let inner = new_audio_output_hooks(
    fn(_fmt) { true },
    fn(_output, frames) { frames },
    fn() {  },
    fn() {  },
    fn() {  },
  )
  let tracked = new_tracked_audio_output_hooks(inner, stats)
  assert_eq(stats.val.initialized, false)
  let ok = (tracked.try_initialize)(default_audio_format())
  assert_true(ok)
  assert_eq(stats.val.initialized, true)
}

///|
test "tracked hooks accumulates frames_written" {
  let stats : Ref[AudioOutputStats] = Ref(default_audio_output_stats())
  let inner = new_audio_output_hooks(
    fn(_fmt) { true },
    fn(_output, frames) { frames },
    fn() {  },
    fn() {  },
    fn() {  },
  )
  let tracked = new_tracked_audio_output_hooks(inner, stats)
  let buf : FixedArray[Float] = FixedArray::make(512, 0.0)
  let _ = (tracked.write_frames)(buf, 100)
  assert_eq(stats.val.frames_written, 100)
  let _ = (tracked.write_frames)(buf, 200)
  assert_eq(stats.val.frames_written, 300)
}

///|
test "tracked hooks tracks suspend and resume" {
  let stats : Ref[AudioOutputStats] = Ref(default_audio_output_stats())
  let inner = new_audio_output_hooks(
    fn(_fmt) { true },
    fn(_output, frames) { frames },
    fn() {  },
    fn() {  },
    fn() {  },
  )
  let tracked = new_tracked_audio_output_hooks(inner, stats)
  assert_eq(stats.val.suspended, false)
  (tracked.suspend)()
  assert_eq(stats.val.suspended, true)
  (tracked.resume_playback)()
  assert_eq(stats.val.suspended, false)
}

///|
test "audio output hooks latency can be overridden" {
  set_audio_output_hooks({
    try_initialize: fn(_fmt) { true },
    write_frames: fn(_output, _frames) { 0 },
    suspend: fn() {  },
    resume_playback: fn() {  },
    close: fn() {  },
    output_latency: fn() { 0.023 },
  })
  assert_true(audio_output_latency() > 0.022)
  assert_true(audio_output_latency() < 0.024)
  reset_audio_output_hooks()
}

///|
fn make_test_clip(duration_seconds : Double) -> AudioClip {
  let fmt : AudioFormat = {
    sample_rate: 44100,
    channels: 1,
    bits_per_sample: 16,
  }
  let sample_count = (44100.0 * duration_seconds).to_int()
  let data = Bytes::make(sample_count * 2, 0)
  new_audio_clip(fmt, data, false)
}

///|
test "MixerAudioContext play_bgm and stop_bgm" {
  let ctx = MixerAudioContext::new(44100)
  let clip = make_test_clip(1.0)
  ctx.play_bgm(clip)
  // BGM should be playing
  match ctx.bgm_player_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Playing => ()
        _ => fail("expected BGM Playing")
      }
    None => fail("expected bgm_player_id to be set")
  }
  ctx.stop_bgm()
  match ctx.bgm_player_id {
    None => ()
    Some(_) => fail("expected bgm_player_id to be None after stop")
  }
}

///|
test "MixerAudioContext set_bgm_volume" {
  let ctx = MixerAudioContext::new(44100)
  let clip = make_test_clip(1.0)
  ctx.play_bgm(clip, volume=0.8)
  assert_true(approx(ctx.bgm_current_volume, 0.8))
  ctx.set_bgm_volume(0.3)
  assert_true(approx(ctx.bgm_current_volume, 0.3))
  ctx.stop_bgm()
}

///|
test "MixerAudioContext fade_bgm interpolation" {
  let ctx = MixerAudioContext::new(44100)
  let clip = make_test_clip(2.0)
  ctx.play_bgm(clip, volume=1.0)
  assert_true(approx(ctx.bgm_current_volume, 1.0))
  // Fade to 0.0 over 1 second
  ctx.fade_bgm(0.0, 1.0)
  // Tick half a second (22050 frames at 44100Hz)
  ctx.tick_bgm(22050)
  // Should be approximately 0.5
  assert_true(ctx.bgm_current_volume > 0.4)
  assert_true(ctx.bgm_current_volume < 0.6)
  // Tick remaining half second
  ctx.tick_bgm(22050)
  // Should be at target (0.0)
  assert_true(ctx.bgm_current_volume < 0.01)
  ctx.stop_bgm()
}

///|
test "MixerAudioContext double play_bgm stops previous" {
  let ctx = MixerAudioContext::new(44100)
  let clip1 = make_test_clip(1.0)
  let clip2 = make_test_clip(1.0)
  ctx.play_bgm(clip1)
  let first_id = ctx.bgm_player_id
  ctx.play_bgm(clip2)
  // First BGM should be disposed
  match first_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Stopped => ()
        _ => ()
      }
    None => ()
  }
  // Second BGM should be playing
  match ctx.bgm_player_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Playing => ()
        _ => fail("expected second BGM Playing")
      }
    None => fail("expected bgm_player_id to be set")
  }
  ctx.stop_bgm()
}

///|
test "crossfade_bgm moves old BGM to outgoing" {
  let ctx = MixerAudioContext::new(44100)
  let clip1 = make_test_clip(2.0)
  let clip2 = make_test_clip(2.0)
  ctx.play_bgm(clip1, volume=0.8)
  let old_id = ctx.bgm_player_id
  ctx.crossfade_bgm(clip2, 1.0)
  // Old BGM should be in outgoing slot
  assert_true(ctx.bgm_outgoing_id is Some(_))
  match (ctx.bgm_outgoing_id, old_id) {
    (Some(out), Some(old)) => assert_eq(out.value, old.value)
    _ => fail("expected outgoing to match old BGM")
  }
  // New BGM should be playing
  assert_true(ctx.bgm_player_id is Some(_))
  match ctx.bgm_player_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Playing => ()
        _ => fail("expected new BGM Playing")
      }
    None => fail("expected bgm_player_id")
  }
  ctx.stop_bgm()
}

///|
test "crossfade_bgm tick fades outgoing out and incoming in" {
  let ctx = MixerAudioContext::new(44100)
  let clip1 = make_test_clip(2.0)
  let clip2 = make_test_clip(2.0)
  ctx.play_bgm(clip1, volume=1.0)
  ctx.crossfade_bgm(clip2, 1.0)
  // After crossfade: incoming at 0.0, outgoing at 1.0
  assert_true(approx(ctx.bgm_current_volume, 0.0))
  assert_true(approx(ctx.bgm_outgoing_volume, 1.0))
  // Tick half a second
  ctx.tick_bgm(22050)
  // Incoming should be ~0.5, outgoing should be ~0.5
  assert_true(ctx.bgm_current_volume > 0.4)
  assert_true(ctx.bgm_current_volume < 0.6)
  assert_true(ctx.bgm_outgoing_volume > 0.4)
  assert_true(ctx.bgm_outgoing_volume < 0.6)
  ctx.stop_bgm()
}

///|
test "crossfade_bgm outgoing auto-disposes after fade completes" {
  let ctx = MixerAudioContext::new(44100)
  let clip1 = make_test_clip(2.0)
  let clip2 = make_test_clip(2.0)
  ctx.play_bgm(clip1, volume=1.0)
  ctx.crossfade_bgm(clip2, 1.0)
  // Tick past the fade duration
  ctx.tick_bgm(44100)
  // Outgoing should be auto-disposed
  match ctx.bgm_outgoing_id {
    None => ()
    Some(_) => fail("expected outgoing to be disposed after fade")
  }
  // Incoming should be at target volume
  assert_true(approx(ctx.bgm_current_volume, 1.0))
  ctx.stop_bgm()
}

///|
test "crossfade_bgm double crossfade disposes old outgoing" {
  let ctx = MixerAudioContext::new(44100)
  let clip1 = make_test_clip(2.0)
  let clip2 = make_test_clip(2.0)
  let clip3 = make_test_clip(2.0)
  ctx.play_bgm(clip1, volume=1.0)
  ctx.crossfade_bgm(clip2, 1.0)
  let first_outgoing_id = ctx.bgm_outgoing_id
  // Crossfade again before first completes
  ctx.crossfade_bgm(clip3, 1.0)
  // First outgoing should be disposed, second BGM is now outgoing
  match first_outgoing_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Stopped => ()
        PlayerState::Paused => ()
        _ => fail("expected first outgoing to be stopped/paused")
      }
    None => fail("expected first outgoing id")
  }
  assert_true(ctx.bgm_outgoing_id is Some(_))
  ctx.stop_bgm()
}

///|
test "stop_bgm also stops outgoing" {
  let ctx = MixerAudioContext::new(44100)
  let clip1 = make_test_clip(2.0)
  let clip2 = make_test_clip(2.0)
  ctx.play_bgm(clip1, volume=1.0)
  ctx.crossfade_bgm(clip2, 1.0)
  assert_true(ctx.bgm_outgoing_id is Some(_))
  ctx.stop_bgm()
  match ctx.bgm_outgoing_id {
    None => ()
    Some(_) => fail("expected outgoing to be None after stop_bgm")
  }
  match ctx.bgm_player_id {
    None => ()
    Some(_) => fail("expected bgm_player_id to be None after stop_bgm")
  }
}

///|
test "crossfade_bgm with no current BGM acts like play_bgm" {
  let ctx = MixerAudioContext::new(44100)
  let clip = make_test_clip(2.0)
  ctx.crossfade_bgm(clip, 1.0, volume=0.8)
  // No outgoing BGM
  match ctx.bgm_outgoing_id {
    None => ()
    Some(_) => fail("expected no outgoing when starting from nothing")
  }
  // New BGM should be playing
  match ctx.bgm_player_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Playing => ()
        _ => fail("expected BGM Playing")
      }
    None => fail("expected bgm_player_id")
  }
  // Tick to complete fade in
  ctx.tick_bgm(44100)
  assert_true(approx(ctx.bgm_current_volume, 0.8))
  ctx.stop_bgm()
}

///|
test "MixerAudioContext pause_bgm and resume_bgm" {
  let ctx = MixerAudioContext::new(44100)
  let clip = make_test_clip(1.0)
  ctx.play_bgm(clip)
  ctx.pause_bgm()
  match ctx.bgm_player_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Paused => ()
        _ => fail("expected BGM Paused")
      }
    None => fail("expected bgm_player_id")
  }
  ctx.resume_bgm()
  match ctx.bgm_player_id {
    Some(id) =>
      match ctx.state(id) {
        PlayerState::Playing => ()
        _ => fail("expected BGM Playing after resume")
      }
    None => fail("expected bgm_player_id")
  }
  ctx.stop_bgm()
}

///|
test "a second of a long sound lasts a second" {
  // The rates differ, so the mixer moves by a fraction of a frame each time. A
  // minute into the sound it used to move by a whole one: too fast and too high.
  let clip = new_audio_clip(
    mono_format(44100),
    Bytes::make(44100 * 62 * 2, 0),
    false,
  )
  let ctx = MixerAudioContext::new(48000)
  let id = ctx.create_player(clip)
  ctx.seek(id, 60.0)
  ctx.play(id)
  ctx.render(48000, FixedArray::make(48000 * 2, 0.0))
  let position = ctx.current_position(id)
  assert_true((position - 61.0).abs() < 0.0001, msg="at \{position}")
}

///|
test "MixerAudioContext reports and takes positions in seconds" {
  // The clip has another rate than the mixer, and seconds do not depend on either.
  let format = pcm16_format(22050, 2)
  let clip = new_audio_clip(format, Bytes::make(22050 * 4 * 2, 0), false)
  let ctx = MixerAudioContext::new(44100)
  let id = ctx.create_player(clip)
  assert_eq(ctx.current_position(id), 0.0)
  ctx.play(id)
  ctx.render(22050, FixedArray::make(22050 * 2, 0.0))
  assert_true(approx(ctx.current_position(id), 0.5))
  ctx.seek(id, 1.25)
  assert_true(approx(ctx.current_position(id), 1.25))
  // What it reports can be passed back to `seek`.
  ctx.seek(id, ctx.current_position(id))
  assert_true(approx(ctx.current_position(id), 1.25))
}

///|
/// Plays a second of rising samples for half of it, stops, and plays again.
/// Returns the position after the stop and the first sample of the second time.
fn[C : AudioContext] stop_and_play_again(
  ctx : C,
  render : (Int32) -> Float,
) -> (Double, Float) raise {
  let bytes = Bytes::makei(44100 * 2, fn(i) {
    let value = i / 2 / 2 + 1000
    if i % 2 == 0 {
      (value & 0xFF).to_byte()
    } else {
      (value >> 8).to_byte()
    }
  })
  let id = ctx.create_player(new_audio_clip(mono_format(44100), bytes, false))
  ctx.play(id)
  let _ = render(22050)
  assert_true(approx(ctx.current_position(id), 0.5))
  ctx.stop(id)
  let position = ctx.current_position(id)
  // Nothing moves while it is stopped.
  let _ = render(100)
  assert_true(approx(ctx.current_position(id), position))
  ctx.play(id)
  (position, render(1))
}

///|
test "stop rewinds in every AudioContext" {
  let simple = SimpleAudioContext::new(mono_format(44100))
  let (position, _) = stop_and_play_again(simple, fn(frames) {
    simple.tick(frames)
    0.0
  })
  assert_eq(position, 0.0)
  let mixer = MixerAudioContext::new(44100)
  let (position, sample) = stop_and_play_again(mixer, fn(frames) {
    let output = FixedArray::make(frames * 2, (0.0 : Float))
    mixer.render(frames, output)
    output[0]
  })
  assert_eq(position, 0.0)
  // The first sample of the clip is 1000; half a second later it is 12025. Either
  // side gets it at the square root of a half.
  let first = 1000.0 / 32768.0 * 0.5.sqrt()
  assert_true((sample.to_double() - first).abs() < 0.001, msg="heard \{sample}")
}
