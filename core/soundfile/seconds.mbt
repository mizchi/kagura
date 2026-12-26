///|
/// How long a sound file takes, in seconds, or None when it is none of WAV, Ogg
/// (Vorbis or Opus) and MP3. It reads the headers and decodes nothing, so a game
/// can ask on every target and before anything can be heard.
pub fn seconds(file : Bytes) -> Double? {
  if tagged(file, 0, "RIFF") && tagged(file, 8, "WAVE") {
    wav_seconds(file)
  } else if tagged(file, 0, "OggS") {
    ogg_seconds(file)
  } else {
    mp3_seconds(file)
  }
}

///|
/// Past the end there is nothing but zeros.
fn byte(file : Bytes, at : Int32) -> Int32 {
  file.get(at).map_or(0, byte => byte.to_int())
}

///|
fn tagged(file : Bytes, at : Int32, tag : String) -> Bool {
  for i, letter in tag {
    if byte(file, at + i) != letter.to_int() {
      return false
    }
  }
  true
}

///|
/// Without a sign, which is why it is no `Int32`.
fn little(file : Bytes, at : Int32, bytes : Int32) -> Double {
  let mut value = 0.0
  for i in 0..<bytes {
    value = value * 256.0 + byte(file, at + bytes - 1 - i).to_double()
  }
  value
}

///|
fn wav_seconds(file : Bytes) -> Double? {
  let mut at = 12
  let mut rate = 0.0
  while at + 8 <= file.length() {
    let left = (file.length() - at - 8).to_double()
    // One that was written while it was recorded may not know its size.
    let size = little(file, at + 4, 4).min(left)
    if tagged(file, at, "fmt ") {
      rate = little(file, at + 16, 4)
    } else if tagged(file, at, "data") {
      return if rate > 0.0 { Some(size / rate) } else { None }
    }
    // Chunks begin at even places.
    at += 8 + (size / 2.0).ceil().to_int() * 2
  }
  None
}

///|
/// The last numbered page of a stream tells how many samples there are up to its
/// end. Joined files are several streams, one after another. Opus that was cut from
/// something longer may go on counting from there.
fn ogg_seconds(file : Bytes) -> Double? {
  let mut earlier = 0.0
  let mut seconds = 0.0
  let mut rate = 0.0
  let mut before = 0.0
  let mut opening : Opening? = None
  let mut at = 0
  while tagged(file, at, "OggS") {
    let parts = byte(file, at + 26)
    let packet = at + 27 + parts
    if (byte(file, at + 5) & 2) != 0 {
      // The first page of a stream.
      earlier += seconds
      seconds = 0.0
      if tagged(file, packet, "\u{1}vorbis") {
        rate = little(file, packet + 12, 4)
        before = 0.0
        opening = None
      } else if tagged(file, packet, "OpusHead") {
        rate = 48000.0
        before = little(file, packet + 10, 2)
        opening = Some({ packets: 0, samples: 0.0, begun: None, })
      } else {
        return None
      }
    }
    guard rate > 0.0 else { return None }
    // A page in which no packet ends has no number but -1.
    let number = if byte(file, at + 13) < 128 {
      Some(little(file, at + 6, 8))
    } else {
      None
    }
    at = packet
    for i in 0..<parts {
      let size = byte(file, packet - parts + i)
      if opening is Some(opening) {
        opening.take(file, at, size)
      }
      at += size
    }
    if number is Some(number) {
      if opening is Some({ samples, .. }) && samples > 0.0 {
        before += (number - samples).max(0.0)
        opening = None
      }
      seconds = (number - before).max(0.0) / rate
    }
  }
  if rate > 0.0 {
    Some(earlier + seconds)
  } else {
    None
  }
}

///|
/// The packets of Opus up to the first page that tells how many samples there are.
priv struct Opening {
  mut packets : Int32
  mut samples : Double
  /// The samples of a packet whose end is still to come.
  mut begun : Double?
}

///|
/// The next part of a packet; one of less than 255 bytes is its last. The first two
/// packets are about the file, and have no sound.
fn Opening::take(
  self : Opening,
  file : Bytes,
  at : Int32,
  size : Int32,
) -> Unit {
  let samples = self.begun.unwrap_or(opus_samples(file, at))
  if size == 255 {
    self.begun = Some(samples)
    return
  }
  self.begun = None
  self.packets += 1
  if self.packets > 2 {
    self.samples += samples
  }
}

///|
/// The first byte of a packet tells how long its frames are and how many, or that
/// the second byte does (RFC 6716, section 3.1).
fn opus_samples(file : Bytes, at : Int32) -> Double {
  let first = byte(file, at)
  let kind = first >> 3
  let frame = if kind < 12 {
    [480, 960, 1920, 2880][kind & 3]
  } else if kind < 16 {
    [480, 960][kind & 1]
  } else {
    [120, 240, 480, 960][kind & 3]
  }
  let frames = match first & 3 {
    0 => 1
    3 => byte(file, at + 1) & 63
    _ => 2
  }
  (frame * frames).to_double()
}

///|
/// kbit/s of layer 3, for MPEG 1 and for the lower rates of MPEG 2 and 2.5.
let mp3_rates : Array[Array[Int32]] = [
  [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
  [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
]

///|
priv struct Mp3Frame {
  size : Int32
  seconds : Double
  /// Where an encoder puts notes in the place of sound, in the first frame.
  notes : Int32
}

///|
fn mp3_frame(file : Bytes, at : Int32) -> Mp3Frame? {
  let (second, third) = (byte(file, at + 1), byte(file, at + 2))
  let version = (second >> 3) & 3
  let (rate, sampling) = (third >> 4, (third >> 2) & 3)
  // Eleven bits that are set, a version that exists, and layer 3.
  guard byte(file, at) == 255 &&
    second >= 224 &&
    version != 1 &&
    ((second >> 1) & 3) == 1 &&
    rate is (1..<=14) &&
    sampling != 3 else {
    return None
  }
  let first = version == 3
  let hz = [44100, 48000, 32000][sampling] /
    (match version {
      3 => 1
      2 => 2
      _ => 4
    })
  let samples = if first { 1152 } else { 576 }
  let bits = mp3_rates[if first { 0 } else { 1 }][rate - 1] * 1000
  let mono = byte(file, at + 3) >> 6 == 3
  let side = match (first, mono) {
    (true, false) => 32
    (false, true) => 9
    _ => 17
  }
  Some({
    size: samples / 8 * bits / hz + ((third >> 1) & 1),
    seconds: samples.to_double() / hz.to_double(),
    notes: at + 4 + side,
  })
}

///|
/// Counts the frames, since a file of varying rate says nothing reliable.
fn mp3_seconds(file : Bytes) -> Double? {
  let mut at = 0
  if tagged(file, 0, "ID3") {
    // Four times seven bits.
    for i in 6..<10 {
      at = (at << 7) | (byte(file, i) & 127)
    }
    at += if (byte(file, 5) & 16) == 0 { 10 } else { 20 }
  }
  while at < file.length() && byte(file, at) == 0 {
    at += 1
  }
  let mut seconds = 0.0
  let mut frames = 0
  while at + 4 <= file.length() && mp3_frame(file, at) is Some(frame) {
    let silent = frames == 0 &&
      (tagged(file, frame.notes, "Xing") || tagged(file, frame.notes, "Info"))
    if !silent {
      seconds += frame.seconds
    }
    frames += 1
    at += frame.size
  }
  // Two bytes that look like a frame can stand at the start of anything.
  if frames >= 2 {
    Some(seconds)
  } else {
    None
  }
}
