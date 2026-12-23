///|
/// Generated models arrive at whatever size and origin the endpoint chose.
/// Every one is shown at this longest side, standing on the ground.
let display_size : Double = 2.4

///|
/// World bounds as (min, max), or `None` when the graph has no mesh.
fn graph_bounds(graph : @scene3d.SceneGraph) -> (@math3d.Vec3, @math3d.Vec3)? {
  let mut lo = @math3d.Vec3::new(1.0e30, 1.0e30, 1.0e30)
  let mut hi = @math3d.Vec3::new(-1.0e30, -1.0e30, -1.0e30)
  let mut found = false
  fn visit(id : Int32, parent : @math3d.Mat4) -> Unit {
    guard graph.nodes.get(id) is Some(node) else { return }
    let world = parent.multiply(node.transform.to_mat4())
    if node.mesh is Some(mesh) {
      found = true
      let b = mesh.bounds()
      for x in [b.min_x, b.max_x] {
        for y in [b.min_y, b.max_y] {
          for z in [b.min_z, b.max_z] {
            let p = world.mul_vec4(@math3d.Vec4::new(x, y, z, 1.0))
            lo = @math3d.Vec3::new(
              @cmp.minimum(lo.x, p.x),
              @cmp.minimum(lo.y, p.y),
              @cmp.minimum(lo.z, p.z),
            )
            hi = @math3d.Vec3::new(
              @cmp.maximum(hi.x, p.x),
              @cmp.maximum(hi.y, p.y),
              @cmp.maximum(hi.z, p.z),
            )
          }
        }
      }
    }
    for child in node.children {
      visit(child, world)
    }
  }
  for id in graph.roots {
    visit(id, @math3d.Mat4::identity())
  }
  if found {
    Some((lo, hi))
  } else {
    None
  }
}

///|
/// Scale the model to `display_size` and stand it on y = 0 at the origin.
fn fit_to_ground(graph : @scene3d.SceneGraph) -> Unit {
  guard graph_bounds(graph) is Some((lo, hi)) else { return }
  let longest = @cmp.maximum(
    hi.x - lo.x,
    @cmp.maximum(hi.y - lo.y, hi.z - lo.z),
  )
  if longest <= 0.0 {
    return
  }
  let scale = display_size / longest
  graph.apply_root_transform(
    @transform3d.Transform3D::from_components(
      @math3d.Vec3::new(
        -(lo.x + hi.x) / 2.0 * scale,
        -lo.y * scale,
        -(lo.z + hi.z) / 2.0 * scale,
      ),
      @math3d.Quaternion::identity(),
      @math3d.Vec3::new(scale, scale, scale),
    ),
  )
}

///|
let base_color_image_id : Int32 = 900

///|
/// The engine's glTF loader reads colors but not textures. Image-to-3D output
/// is one textured material, so the demo puts that texture on every mesh.
fn apply_base_color_texture(
  graph : @scene3d.SceneGraph,
  image_id : Int32,
) -> Unit {
  for id, node in graph.nodes {
    if node.mesh is Some(_) {
      let material = @scene3d.Material::new(
        color=node.color,
        src_image_id=image_id,
      )
      graph.nodes[id] = { ..node, material: Some(material), }
    }
  }
}
