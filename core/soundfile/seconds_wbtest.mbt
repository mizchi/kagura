///|
/// Numbers are bytes; letters stand for themselves.
fn put(file : Array[Byte], text : String, more : Array[Int32]) -> Unit {
  for letter in text {
    file.push(letter.to_int().to_byte())
  }
  for value in more {
    file.push(value.to_byte())
  }
}

///|
fn words(value : Int32) -> Array[Int32] {
  [value & 255, (value >> 8) & 255, (value >> 16) & 255, (value >> 24) & 255]
}

///|
fn seconds_of(file : Array[Byte]) -> Double? {
  seconds(Bytes::from_array(file))
}

///|
/// 16 bits, one channel, 8000 a second, with a chunk of odd size before the sound.
fn wav(samples : Int32, told? : Int32) -> Array[Byte] {
  let file : Array[Byte] = []
  put(file, "RIFF", words(0))
  put(
    file,
    "WAVEfmt ",
    [..words(16), 1, 0, 1, 0, ..words(8000), ..words(16000), 2, 0, 16, 0],
  )
  put(file, "LIST", [..words(3), 1, 2, 3, 0])
  put(file, "data", words(told.unwrap_or(samples * 2)))
  put(file, "", Array::make(samples * 2, 0))
  file
}

///|
test "a WAV file is as long as its sound chunk" {
  debug_inspect(seconds_of(wav(4000)), content="Some(0.5)")
  // Written while it was recorded: the size is still the largest there is.
  debug_inspect(seconds_of(wav(4000, told=-1)), content="Some(0.5)")
  debug_inspect(seconds_of(wav(0)), content="Some(0)")
  debug_inspect(seconds(b"RIFF....WAVE"), content="None")
}

///|
/// One packet in a page that ends at sample `number`.
fn page(
  file : Array[Byte],
  number : Int32,
  packet : Array[Byte],
  first~ : Bool = false,
) -> Unit {
  let sign = if number < 0 { 255 } else { 0 }
  let kind = if first { 2 } else { 0 }
  put(file, "OggS", [0, kind, ..words(number), sign, sign, sign, sign])
  put(file, "", [..Array::make(12, 0), 1, packet.length()])
  file.append(packet)
}

///|
/// These packets in a page that ends at sample `number`. One of 255 bytes goes on in
/// the next page.
fn pages(
  file : Array[Byte],
  number : Int32,
  packets : Array[Array[Byte]],
) -> Unit {
  let sign = if number < 0 { 255 } else { 0 }
  put(file, "OggS", [0, 0, ..words(number), sign, sign, sign, sign])
  put(
    file,
    "",
    [
      ..Array::make(12, 0),
      packets.length(),
      ..packets.map(packet => packet.length()),
    ],
  )
  for packet in packets {
    file.append(packet)
  }
}

///|
test "an Ogg file ends where its last numbered page does" {
  let vorbis : Array[Byte] = []
  put(vorbis, "\u{1}vorbis", [0, 0, 0, 0, 1, ..words(22050)])
  let file : Array[Byte] = []
  page(file, 0, vorbis, first=true)
  page(file, 11025, [1, 2, 3])
  page(file, 33075, [1, 2, 3])
  page(file, -1, [1, 2, 3])
  debug_inspect(seconds_of(file), content="Some(1.5)")
  // Opus counts 48000 a second, and some samples before the sound begins.
  let opus : Array[Byte] = []
  put(opus, "OpusHead", [1, 1, 64, 1, ..words(16000)])
  let file : Array[Byte] = []
  page(file, 0, opus, first=true)
  page(file, 96320, [1, 2, 3])
  debug_inspect(seconds_of(file), content="Some(2)")
  // Joined to another one, whose samples are counted anew.
  page(file, 0, vorbis, first=true)
  page(file, 11025, [1, 2, 3])
  debug_inspect(seconds_of(file), content="Some(2.5)")
  // What looks like a page inside of a packet is none.
  let fake : Array[Byte] = []
  page(fake, 999999, Array::make(20, 0))
  page(file, 22050, fake)
  debug_inspect(seconds_of(file), content="Some(3)")
  let other : Array[Byte] = []
  page(other, 9, [1, 2, 3], first=true)
  debug_inspect(seconds_of(other), content="None")
}

///|
test "Opus that was cut from something longer goes on counting" {
  let opus : Array[Byte] = []
  put(opus, "OpusHead", [1, 1, 0, 0, ..words(48000)])
  // Packets of 2 x 20 ms, 3 x 10 ms (the second byte tells), 60 ms and 2.5 ms.
  let packets : Array[Array[Byte]] = [
    [0xf9, 0],
    [0x73, 3],
    [0x18, 0],
    [0x80, 0],
  ]
  let samples = 1920 + 1440 + 2880 + 120
  // `tags` is so long that it goes on in a second page.
  let cut = (from : Int32) => {
    let file : Array[Byte] = []
    page(file, 0, opus, first=true)
    pages(file, -1, [Array::make(255, 1)])
    pages(file, 0, [Array::make(9, 1)])
    pages(file, from + samples, packets)
    pages(file, from + 48000, [[0xf8, 0]])
    seconds_of(file)
  }
  debug_inspect(cut(0), content="Some(1)")
  debug_inspect(cut(2880000), content="Some(1)")
  // Its only page ends before its packets do: what is too much at the end is cut.
  let file : Array[Byte] = []
  page(file, 0, opus, first=true)
  page(file, 0, [1])
  pages(file, 4800, packets)
  debug_inspect(seconds_of(file), content="Some(0.1)")
}

///|
/// 64 kbit/s and 32000 a second, one channel: 288 bytes and 36 ms each.
fn mp3(frames : Int32, first~ : String) -> Array[Byte] {
  let file : Array[Byte] = []
  put(file, "ID3", [4, 0, 0, 0, 0, 0, 5, 1, 2, 3, 4, 5])
  for i in 0..<frames {
    let start = file.length()
    put(file, "", [255, 251, 88, 192, ..Array::make(17, 0)])
    put(file, if i == 0 { first } else { "" }, [])
    put(file, "", Array::make(288 - (file.length() - start), 0))
  }
  put(file, "TAG", Array::make(125, 0))
  file
}

///|
test "an MP3 file is as long as its frames of sound" {
  let ms = (file : Array[Byte]) => {
    seconds_of(file).map(seconds => (seconds * 1000.0).round())
  }
  debug_inspect(ms(mp3(50, first="")), content="Some(1800)")
  debug_inspect(ms(mp3(51, first="Xing")), content="Some(1800)")
  debug_inspect(ms(mp3(51, first="Info")), content="Some(1800)")
  debug_inspect(ms(mp3(1, first="")), content="None")
}

///|
test "anything else has no length" {
  for file in [b"", b"RIFF", b"OggS", b"ID3", b"\xff\xfb", b"<!doctype html>"] {
    debug_inspect(seconds(file), content="None")
  }
}
