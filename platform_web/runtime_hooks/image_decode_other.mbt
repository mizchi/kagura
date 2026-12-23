///|
/// Only the JS target has an image decoder here, so `done` receives `false`.
pub fn load_source_image(
  _source_image_id : Int32,
  _bytes : Bytes,
  _mime : String,
  max_size~ : Int32 = 1024,
  done : (Bool) -> Unit,
) -> Unit {
  ignore(max_size)
  done(false)
}
