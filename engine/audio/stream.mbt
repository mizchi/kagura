///|
pub fn AudioClipStream::new(clip : AudioClip) -> AudioClipStream {
  { clip, position: 0, }
}

///|
pub fn AudioClipStream::reset(self : AudioClipStream) -> Unit {
  self.position = 0
}

///|
pub fn AudioClipStream::remaining(self : AudioClipStream) -> Int32 {
  self.clip.data.length() - self.position
}

///|
pub impl AudioStream for AudioClipStream with fn read(self, buf, length) {
  let available = self.clip.data.length() - self.position
  let to_read = if length < available { length } else { available }
  if to_read > buf.length() {
    let actual = buf.length()
    for i = 0; i < actual; i = i + 1 {
      buf[i] = self.clip.data[self.position + i]
    }
    self.position = self.position + actual
    return actual
  }
  for i = 0; i < to_read; i = i + 1 {
    buf[i] = self.clip.data[self.position + i]
  }
  self.position = self.position + to_read
  to_read
}

///|
pub impl AudioStream for AudioClipStream with fn content_length(self) {
  self.clip.data.length()
}

///|
/// Buffered stream that accumulates audio data chunks progressively.
/// Useful for network streaming or progressive decoding.
pub struct BufferedAudioStream {
  chunks : Array[Bytes]
  mut total_bytes : Int32
  mut read_chunk_idx : Int32
  mut read_byte_idx : Int32
  mut finalized : Bool
  mut final_length : Int32
}

///|
pub fn BufferedAudioStream::new() -> BufferedAudioStream {
  {
    chunks: [],
    total_bytes: 0,
    read_chunk_idx: 0,
    read_byte_idx: 0,
    finalized: false,
    final_length: -1,
  }
}

///|
/// Append a data chunk to the stream buffer.
pub fn BufferedAudioStream::push_chunk(
  self : BufferedAudioStream,
  data : Bytes,
) -> Unit {
  self.total_bytes = self.total_bytes + data.length()
  self.chunks.push(data)
}

///|
/// Mark the stream as complete with known total length.
pub fn BufferedAudioStream::finalize(self : BufferedAudioStream) -> Unit {
  self.finalized = true
  self.final_length = self.total_bytes
}

///|
/// Check if more data is available to read.
pub fn BufferedAudioStream::has_data(self : BufferedAudioStream) -> Bool {
  self.buffered_bytes() > 0
}

///|
/// Get the number of bytes available for reading.
pub fn BufferedAudioStream::buffered_bytes(self : BufferedAudioStream) -> Int32 {
  let mut read_pos = 0
  for i = 0; i < self.read_chunk_idx; i = i + 1 {
    read_pos = read_pos + self.chunks[i].length()
  }
  read_pos = read_pos + self.read_byte_idx
  self.total_bytes - read_pos
}

///|
pub fn BufferedAudioStream::is_finalized(self : BufferedAudioStream) -> Bool {
  self.finalized
}

///|
pub fn BufferedAudioStream::reset(self : BufferedAudioStream) -> Unit {
  self.read_chunk_idx = 0
  self.read_byte_idx = 0
}

///|
pub impl AudioStream for BufferedAudioStream with fn read(self, buf, length) {
  let mut written = 0
  let to_read = if length < buf.length() { length } else { buf.length() }
  while written < to_read && self.read_chunk_idx < self.chunks.length() {
    let chunk = self.chunks[self.read_chunk_idx]
    let chunk_remaining = chunk.length() - self.read_byte_idx
    let need = to_read - written
    let take = if need < chunk_remaining { need } else { chunk_remaining }
    for i = 0; i < take; i = i + 1 {
      buf[written + i] = chunk[self.read_byte_idx + i]
    }
    written = written + take
    self.read_byte_idx = self.read_byte_idx + take
    if self.read_byte_idx >= chunk.length() {
      self.read_chunk_idx = self.read_chunk_idx + 1
      self.read_byte_idx = 0
    }
  }
  written
}

///|
pub impl AudioStream for BufferedAudioStream with fn content_length(self) {
  if self.finalized {
    self.final_length
  } else {
    -1
  }
}

///|
pub extend AudioClipStream with AudioStream::{read, content_length}

///|
pub extend BufferedAudioStream with AudioStream::{read, content_length}
