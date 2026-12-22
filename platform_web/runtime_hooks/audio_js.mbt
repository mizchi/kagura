///|
extern "js" fn js_audio_try_initialize(
  sample_rate : Int32,
  channels : Int32,
) -> Bool =
  #| (sampleRate, channels) => {
  #|   try {
  #|     const root = globalThis;
  #|     const state = root.__kaguraWebRuntime ?? (root.__kaguraWebRuntime = {});
  #|     if (state.audio && state.audio.ctx) return true;
  #|     const helper = root.__kaguraAudio;
  #|     if (!helper) return false;
  #|     const audio = helper.create(sampleRate, channels);
  #|     if (!audio) return false;
  #|     state.audio = audio;
  #|     return true;
  #|   } catch(e) { return false; }
  #| }

///|
extern "js" fn js_audio_write_frames(frames : Int32) -> Int32 =
  #| (frames) => {
  #|   const root = globalThis;
  #|   const a = root.__kaguraWebRuntime?.audio;
  #|   if (!a) return 0;
  #|   return frames;
  #| }

///|
extern "js" fn js_audio_write_sample(
  pos : Int32,
  channel : Int32,
  value : Double,
) -> Unit =
  #| (pos, channel, value) => {
  #|   const root = globalThis;
  #|   const a = root.__kaguraWebRuntime?.audio;
  #|   if (!a) return;
  #|   const idx = (pos % a.ringSize) * a.channels + channel;
  #|   a.ring[idx] = value;
  #| }

///|
extern "js" fn js_audio_advance_write(frames : Int32) -> Unit =
  #| (frames) => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (!a) return;
  #|   const helper = globalThis.__kaguraAudio;
  #|   if (helper) { helper.advance(a, frames); return; }
  #|   a.writePos = (a.writePos + frames) % a.ringSize;
  #| }

///|
extern "js" fn js_audio_get_write_pos() -> Int32 =
  #| () => {
  #|   const root = globalThis;
  #|   const a = root.__kaguraWebRuntime?.audio;
  #|   return a ? a.writePos : 0;
  #| }

///|
extern "js" fn js_audio_suspend() -> Unit =
  #| () => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (a?.ctx) a.ctx.suspend();
  #| }

///|
extern "js" fn js_audio_resume() -> Unit =
  #| () => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (a?.ctx) a.ctx.resume();
  #| }

///|
extern "js" fn js_audio_close() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const a = state?.audio;
  #|   if (a) {
  #|     const helper = globalThis.__kaguraAudio;
  #|     if (helper) { helper.close(a); } else {
  #|       if (a.workletNode) { a.workletNode.disconnect(); }
  #|       if (a.node) { a.node.disconnect(); }
  #|       if (a.ctx) { a.ctx.close(); }
  #|     }
  #|     state.audio = null;
  #|   }
  #| }

///|
extern "js" fn js_audio_output_latency() -> Double =
  #| () => {
  #|   const a = globalThis.__kaguraWebRuntime?.audio;
  #|   if (a?.ctx) return a.ctx.outputLatency || 0;
  #|   return 0;
  #| }

///|
fn bridge_audio_try_initialize(format : @audio.AudioFormat) -> Bool {
  js_audio_try_initialize(format.sample_rate, format.channels)
}

///|
fn bridge_audio_write_frames(
  output : FixedArray[Float],
  frames : Int32,
) -> Int32 {
  let channels = 2
  let write_pos = js_audio_get_write_pos()
  for i in 0..<frames {
    for ch in 0..<channels {
      let idx = i * channels + ch
      let value = if idx < output.length() {
        output[idx].to_double()
      } else {
        0.0
      }
      js_audio_write_sample(write_pos + i, ch, value)
    }
  }
  js_audio_advance_write(frames)
  let _ = js_audio_write_frames(frames)
  frames
}

///|
fn bridge_audio_suspend() -> Unit {
  js_audio_suspend()
}

///|
fn bridge_audio_resume() -> Unit {
  js_audio_resume()
}

///|
fn bridge_audio_close() -> Unit {
  js_audio_close()
}
