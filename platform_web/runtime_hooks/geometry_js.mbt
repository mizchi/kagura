///|
/// Register immutable mesh arrays for repeated draws without scanning vertices.
/// Replace the arrays to change geometry. Registration is scoped to the current
/// GPU runtime and weakly owned, so it is safe to call before every draw.
/// Use the same pair registry as platform_web/render: the keys are opaque
/// MoonBit array identities, so replacing either input selects a new mesh.
pub fn register_static_geometry(
  vertices : Array[Double],
  indices : Array[Int32],
) -> Unit {
  js_register_static_geometry(
    geometry_key(vertices),
    geometry_key(indices),
    () => copy_vertices(vertices),
    () => copy_indices(indices),
  )
}

///|
extern "js" fn js_register_static_geometry(
  vertex_key : GeometryKey,
  index_key : GeometryKey,
  vertices : () -> FixedArray[Float],
  indices : () -> FixedArray[UInt32],
) -> Unit =
  #| (vertexKey, indexKey, vertices, indices) => {
  #|   const gpu = globalThis.__kaguraWebRuntime?.webgpu;
  #|   if (!gpu) return;
  #|   const pairs = gpu._registeredGeometry ??= new WeakMap();
  #|   let byIndex = pairs.get(vertexKey);
  #|   if (!byIndex) pairs.set(vertexKey, byIndex = new WeakMap());
  #|   if (!byIndex.has(indexKey)) byIndex.set(indexKey, {
  #|     id: Symbol("static MoonBit geometry"),
  #|     snapshot: {vertexData: vertices(), indices: indices(), immutableGeometry: true, sharedGeometry: true}
  #|   });
  #| }
