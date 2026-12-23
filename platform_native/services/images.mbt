///|
/// Where the native renderer takes images. Games for js and native hand their
/// images to `web_runtime_hooks`, whose native build passes them on through this.
pub(all) struct ImageSink {
  /// Image id, width, height and RGBA channels from 0 to 255.
  register : (Int32, Int32, Int32, Array[Int32]) -> Unit
  /// Image id, width, height, changed x, y, width and height, and the channels
  /// of the whole image.
  patch : (Int32, Int32, Int32, Int32, Int32, Int32, Int32, Array[Int32]) -> Unit
  /// Image id and the channels of a 2x2 palette.
  register_palette : (Int32, Array[Int32]) -> Unit
  clear : () -> Unit
}

///|
let image_sink_ref : Ref[ImageSink?] = Ref(None)

///|
pub fn set_image_sink(sink : ImageSink) -> Unit {
  image_sink_ref.val = Some(sink)
}

///|
/// `None` when the executable does not link the native renderer.
pub fn image_sink() -> ImageSink? {
  image_sink_ref.val
}
