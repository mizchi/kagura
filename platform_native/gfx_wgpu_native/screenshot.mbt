///|
/// A 24-bit BMP of RGBA channels. Rows go bottom up, blue first, padded to four
/// bytes.
fn encode_bmp(width : Int32, height : Int32, pixels : Array[Int32]) -> Bytes {
  let row = (width * 3 + 3) / 4 * 4
  let header = 54
  let out = Buffer(capacity=header + row * height)
  out.write_bytesview(b"BM")
  out.write_int_le(header + row * height)
  out.write_int_le(0)
  out.write_int_le(header)
  out.write_int_le(40)
  out.write_int_le(width)
  out.write_int_le(height)
  out.write_int_le(1 | (24 << 16)) // one plane, 24 bits per pixel
  out.write_int_le(0)
  out.write_int_le(row * height)
  for _ in 0..<4 {
    out.write_int_le(0)
  }
  for y = height - 1; y >= 0; y = y - 1 {
    for x in 0..<width {
      let base = (y * width + x) * 4
      out.write_byte(pixels[base + 2].to_byte())
      out.write_byte(pixels[base + 1].to_byte())
      out.write_byte(pixels[base].to_byte())
    }
    for _ in 0..<(row - width * 3) {
      out.write_byte(b'\x00')
    }
  }
  out.to_bytes()
}

///|
/// Save the last frame as a BMP file.
pub fn save_screenshot(path : String) -> Bool {
  guard runtime_context.val is Some(ctx) else { return false }
  let width = ctx.renderer.width
  let height = ctx.renderer.height
  guard ctx.renderer.read_pixels(0, 0, width, height) is Some(pixels) else {
    return false
  }
  // The frame may be older than a resize.
  guard pixels.length() == width * height * 4 else { return false }
  write_file_bytes(path, encode_bmp(width, height, pixels))
}
