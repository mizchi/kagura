///|
extern "js" fn js_decode_image(
  bytes : Bytes,
  mime : String,
  max_size : Int32,
  done : (Int32, Int32, FixedArray[Int32]) -> Unit,
) -> Unit =
  #| async (bytes, mime, maxSize, done) => {
  #|   try {
  #|     const bitmap = await createImageBitmap(new Blob([bytes], { type: mime }));
  #|     const scale = Math.min(1, maxSize / Math.max(bitmap.width, bitmap.height));
  #|     const w = Math.max(1, Math.round(bitmap.width * scale));
  #|     const h = Math.max(1, Math.round(bitmap.height * scale));
  #|     const context = new OffscreenCanvas(w, h).getContext("2d");
  #|     context.drawImage(bitmap, 0, 0, w, h);
  #|     done(w, h, Array.from(context.getImageData(0, 0, w, h).data));
  #|   } catch (error) {
  #|     console.warn("image was not decoded:", error);
  #|     done(0, 0, []);
  #|   }
  #| }

///|
extern "js" fn js_has_image_decoder() -> Bool =
  #| () => typeof createImageBitmap === "function"

///|
/// Decode a PNG, JPEG or WebP file and register it as a source image, at most
/// `max_size` px per side. `done` receives whether the image can be drawn. In
/// `kagura play` and `just render`, which have no browser, `done` runs before this
/// returns, the image keeps its size, and WebP is not supported.
pub fn load_source_image(
  source_image_id : Int32,
  bytes : Bytes,
  mime : String,
  max_size~ : Int32 = 1024,
  done : (Bool) -> Unit,
) -> Unit {
  if !js_has_image_decoder() {
    let image = try @atlas.decode_image_spec_auto(bytes) catch {
      _ => None
    } noraise {
      image => image
    }
    match image {
      Some(image) =>
        register_source_image_rgba8(
          source_image_id,
          image.width,
          image.height,
          image.pixels_rgba8,
        )
      None => println("image was not decoded: \{mime}")
    }
    done(image is Some(_))
    return
  }
  js_decode_image(bytes, mime, max_size, fn(width, height, rgba8) {
    if width > 0 {
      register_source_image_rgba8(
        source_image_id,
        width,
        height,
        Array::from_fixed_array(rgba8),
      )
    }
    done(width > 0)
  })
}
