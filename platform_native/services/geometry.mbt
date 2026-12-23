///|
/// Takes the vertices and indices of a mesh that does not change.
let geometry_sink_ref : Ref[((Array[Double], Array[Int32]) -> Unit)?] = Ref(
  None,
)

///|
pub fn set_static_geometry_sink(
  sink : (Array[Double], Array[Int32]) -> Unit,
) -> Unit {
  geometry_sink_ref.val = Some(sink)
}

///|
/// Hand a mesh to the native renderer. Nothing happens when the executable does
/// not link it.
pub fn register_static_geometry(
  vertices : Array[Double],
  indices : Array[Int32],
) -> Unit {
  if geometry_sink_ref.val is Some(sink) {
    sink(vertices, indices)
  }
}
