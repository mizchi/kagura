///|
priv struct DrawnEntry {
  path : String
  id : Int32?
  part : String?
  subject : String?
  mesh : @mesh3d.Mesh3D?
  world : @math3d.Mat4
}

///|
/// What a game drew this frame, named for tools. For games that build their own
/// draw commands; `SceneRoot` games get the same snapshot from their tree.
///
/// Adding stores references only. Paths, bounds and JSON are computed when a
/// tool reads the snapshot.
pub struct DrawnScene {
  camera : @camera3d.Camera3D
  priv entries : Array[DrawnEntry]
}

///|
/// `camera` is the one the frame is drawn with, after `devtools3d.view_camera`.
pub fn DrawnScene::new(camera : @camera3d.Camera3D) -> DrawnScene {
  { camera, entries: [], }
}

///|
/// Record one node at `path`, `path/id` or `path/id/part`. Characters a key
/// cannot hold (see `@hierarchy.valid_key`) become `_`, and long keys are cut. Without a mesh it is a group: give it the
/// object's transform before adding its parts. Missing parents become groups at
/// the origin, and a path used twice gets a `-2`, `-3` suffix.
pub fn DrawnScene::add(
  self : DrawnScene,
  path : String,
  world : @math3d.Mat4,
  mesh? : @mesh3d.Mesh3D,
  id? : Int32,
  part? : String,
  subject? : String,
) -> Unit {
  self.entries.push({ path, id, part, subject, mesh, world, })
}

///|
/// Record an `Object3D` as it is drawn.
pub fn DrawnScene::add_object(
  self : DrawnScene,
  path : String,
  object : Object3D,
  id? : Int32,
  subject? : String,
) -> Unit {
  self.add(path, object.transform.to_mat4(), mesh=object.mesh, id?, subject?)
}

///|
/// Radius of the ball around each mesh's bounds centre. Reading a snapshot must
/// not walk every vertex of every instance, and tools read it many times.
let ball_radii : Array[(Array[Double], Double)] = []

///|
/// Meshes rebuilt every frame would otherwise grow the cache without end.
let max_ball_radii : Int32 = 512

///|
fn cached_ball_radius(mesh : @mesh3d.Mesh3D) -> Double {
  for entry in ball_radii {
    if physical_equal(entry.0, mesh.vertex_data) {
      return entry.1
    }
  }
  if ball_radii.length() >= max_ball_radii {
    ball_radii.clear()
  }
  let radius = local_ball_radius(mesh)
  ball_radii.push((mesh.vertex_data, radius))
  radius
}

///|
/// Keys hold 128 characters; the rest is room for the suffix of a repeat.
let max_key_length : Int32 = 112

///|
/// Keys may come from asset and level files; one that tools reject would hide
/// the whole tree.
fn valid_path(path : String) -> String {
  path
  .split("/")
  .map(part => {
    let key = part.to_owned()
    if key.length() <= max_key_length && @hierarchy.valid_key(key) {
      return key
    }
    let out = StringBuilder::new()
    for c in key.iter().take(max_key_length) {
      out.write_char(
        match c {
          'a'..<='z' | 'A'..<='Z' | '0'..<='9' | '_' | '.' | '-' => c
          _ => '_'
        },
      )
    }
    if key.is_empty() {
      "_"
    } else {
      out.to_string()
    }
  })
  .collect()
  .join("/")
}

///|
fn last_key(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path.unsafe_substring(start=i + 1, end=path.length())
    None => path
  }
}

///|
pub fn DrawnScene::snapshot(self : DrawnScene) -> Scene3DSnapshot {
  // Children of each path in the order they were added; the root is "".
  let children : Map[String, Array[String]] = { "": [] }
  let nodes : Map[String, Scene3DSnapshotNode] = Map([])
  fn put(path : String, entry : DrawnEntry?) -> Unit {
    let parent = match path.rev_find("/") {
      Some(i) => path.unsafe_substring(start=0, end=i)
      None => ""
    }
    if !children.contains(parent) {
      put(parent, None)
    }
    children[parent].push(path)
    children[path] = []
    let world = match entry {
      Some(e) => e.world
      None => @math3d.Mat4::identity()
    }
    let mesh = entry.bind(e => e.mesh)
    let t = @transform3d.Transform3D::from_mat4(world)
    nodes[path] = {
      path,
      name: last_key(path),
      kind: if mesh is Some(_) {
        "mesh"
      } else {
        "group"
      },
      subject: entry.bind(e => e.subject),
      position: t.position,
      rotation: t.rotation.normalize(),
      scale: t.scale,
      box: mesh.map(m => world_box(world, m)),
      sphere: mesh.map(m => ball_in_world(world, m, cached_ball_radius(m))),
    }
  }

  for entry in self.entries {
    let mut path = entry.path
    if entry.id is Some(id) {
      path = "\{path}/\{id}"
    }
    if entry.part is Some(part) {
      path = "\{path}/\{part}"
    }
    path = valid_path(path)
    let mut unique = path
    let mut n = 2
    while nodes.contains(unique) {
      unique = "\{path}-\{n}"
      n += 1
    }
    put(unique, Some(entry))
  }
  let ordered = []
  fn visit(path : String) -> Unit {
    for child in children[path] {
      ordered.push(nodes[child])
      visit(child)
    }
  }
  visit("")
  { camera: Some(self.camera), nodes: ordered, }
}

///|
/// Make this frame available to tools. Call once per draw.
pub fn DrawnScene::publish(self : DrawnScene) -> Unit {
  publish_scene3d_snapshot_lazy(() => self.snapshot())
}
