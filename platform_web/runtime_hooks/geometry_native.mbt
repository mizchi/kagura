///|
/// Tell the native renderer that these arrays do not change, so that it keeps
/// them on the GPU. Safe to call before every draw.
pub fn register_static_geometry(
  vertices : Array[Double],
  indices : Array[Int32],
) -> Unit {
  @native_services.register_static_geometry(vertices, indices)
}
