///|
/// Nothing asks a desktop build for a picture without a GPU.
fn register_preview(
  _image_id : Int32,
  _width : Int32,
  _height : Int32,
  _paint : () -> Bytes,
) -> Unit {
  ()
}
