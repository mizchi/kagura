///|
/// Off-screen images, within the ids playkit reserves.
let picture_id : Int32 = 7101

///|
let shadow_id : Int32 = 7102

///|
let shadow_size : Int32 = 2048

///|
/// One solid to draw.
priv struct Item {
  mesh : @mesh3d.Mesh3D
  model : @math3d.Mat4
  /// Rotation and inverse scale, for normals.
  normal : @math3d.Mat4
  red : Double
  green : Double
  blue : Double
  alpha : Double
  glow : Bool
}

///|
/// A 3D picture inside the canvas. Create it in `draw`, add solids, and draw
/// text and buttons over it afterwards.
///
/// Browsers render it with WebGPU. Headless runs have no GPU, so there the same
/// solids go through a small CPU renderer: `kagura play` shows 3D too.
pub struct Stage {
  view : View
  priv sun : @math3d.Vec3
  priv sky : Int32
  priv light : Double
  /// Where the group being drawn is, and only its turn.
  priv mut group : (@math3d.Mat4, @math3d.Mat4)?
  priv items : Array[Item]
  priv scene : @scene3d.DrawnScene
}

///|
/// `sun` is the direction light travels in, and `light` how bright the day is:
/// about 0.3 makes a night, in which only what has `glow` keeps its color. The
/// picture covers the view's size from `x`, `y`, and shows `sky` where nothing is
/// drawn.
pub fn Stage::new(
  canvas : @kit.Canvas,
  view : View,
  sky~ : Int32 = 0x8fb7d4,
  sun~ : @math3d.Vec3 = vec(-0.45, -1.0, -0.35),
  light~ : Double = 1.0,
  x~ : Double = 0.0,
  y~ : Double = 0.0,
) -> Stage {
  // Studio may look at the same scene from its own camera.
  let camera = @devtools3d.view_camera(view.camera)
  let view = if physical_equal(camera, view.camera) {
    view
  } else {
    View::of_camera(camera, view.width, view.height)
  }
  let stage = {
    view,
    sun: sun.normalize(),
    sky,
    light,
    group: None,
    items: [],
    scene: @scene3d.DrawnScene::new(camera),
  }
  canvas.picture(picture_id, x, y, view.width, view.height, prepare=ctx => {
    stage.render(ctx)
  })
  stage
}

///|
let meshes : Map[String, @mesh3d.Mesh3D] = Map([])

///|
/// Shapes are built once and shared, so the GPU keeps their geometry.
fn shared_mesh(key : String, build : () -> @mesh3d.Mesh3D) -> @mesh3d.Mesh3D {
  if meshes.get(key) is Some(mesh) {
    return mesh
  }
  let mesh = build()
  meshes[key] = mesh
  mesh
}

///|
fn still() -> @math3d.Quaternion {
  @math3d.Quaternion::identity()
}

///|
/// The move to `at` turned by `turn` inside the present group, and the turn alone.
fn Stage::placed(
  self : Stage,
  at : @math3d.Vec3,
  turn : @math3d.Quaternion,
) -> (@math3d.Mat4, @math3d.Mat4) {
  let rotation = turn.to_mat4()
  let place = @math3d.Mat4::translation(at.x, at.y, at.z).multiply(rotation)
  match self.group {
    None => (place, rotation)
    Some((outer, spin)) => (outer.multiply(place), spin.multiply(rotation))
  }
}

///|
/// Put everything that `parts` draws at `at`, turned by `turn`, so that a model
/// of several solids moves as one: inside, positions count from `at`, with -Z to
/// its front. Groups may hold groups.
pub fn Stage::group(
  self : Stage,
  at : @math3d.Vec3,
  turn~ : @math3d.Quaternion = still(),
  parts : () -> Unit,
) -> Unit {
  let outer = self.group
  self.group = Some(self.placed(at, turn))
  parts()
  self.group = outer
}

///|
/// Any mesh, from `@mesh3d.Mesh3D`, `kagura_core/procedural3d` or a model file.
/// Keep the mesh value: geometry is uploaded once per value.
///
/// `glow` ignores light and shadow. `name` is what the scene snapshot calls it.
pub fn Stage::mesh(
  self : Stage,
  mesh : @mesh3d.Mesh3D,
  at : @math3d.Vec3,
  color : Int32,
  turn~ : @math3d.Quaternion = still(),
  scale~ : @math3d.Vec3 = vec(1.0, 1.0, 1.0),
  alpha~ : Double = 1.0,
  glow~ : Bool = false,
  name~ : String = "mesh",
) -> Unit {
  if alpha <= 0.0 || scale.x == 0.0 || scale.y == 0.0 || scale.z == 0.0 {
    return
  }
  let (place, rotation) = self.placed(at, turn)
  let model = place.multiply(@math3d.Mat4::scaling(scale.x, scale.y, scale.z))
  let normal = rotation.multiply(
    @math3d.Mat4::scaling(1.0 / scale.x, 1.0 / scale.y, 1.0 / scale.z),
  )
  let light = if glow { 1.0 } else { self.light }
  let channel = (shift : Int32) => {
    ((color >> shift) & 255).to_double() / 255.0 * light
  }
  self.items.push({
    mesh,
    model,
    normal,
    red: channel(16),
    green: channel(8),
    blue: channel(0),
    alpha: alpha.min(1.0),
    glow,
  })
  self.scene.add(name, model, mesh~)
}

///|
/// A box centered at `at`, `size` long on each axis.
pub fn Stage::box(
  self : Stage,
  at : @math3d.Vec3,
  size : @math3d.Vec3,
  color : Int32,
  turn~ : @math3d.Quaternion = still(),
  alpha~ : Double = 1.0,
  glow~ : Bool = false,
  name~ : String = "box",
) -> Unit {
  let mesh = shared_mesh("box", () => @mesh3d.Mesh3D::cube(1.0))
  self.mesh(mesh, at, color, turn~, scale=size, alpha~, glow~, name~)
}

///|
/// A ball. `band` paints a stripe around it, so that rolling can be seen.
pub fn Stage::ball(
  self : Stage,
  at : @math3d.Vec3,
  radius : Double,
  color : Int32,
  turn~ : @math3d.Quaternion = still(),
  band? : Int32,
  alpha~ : Double = 1.0,
  glow~ : Bool = false,
  name~ : String = "ball",
) -> Unit {
  let mesh = shared_mesh("ball", () => @mesh3d.Mesh3D::sphere(1.0, 32, 20))
  let scale = vec(radius, radius, radius)
  self.mesh(mesh, at, color, turn~, scale~, alpha~, glow~, name~)
  if band is Some(color) {
    let mesh = shared_mesh("band", () => {
      @mesh3d.Mesh3D::cylinder(1.012, 0.3, 32)
    })
    self.mesh(
      mesh,
      at,
      color,
      turn~,
      scale~,
      alpha~,
      glow~,
      name="\{name} band",
    )
  }
}

///|
/// A cylinder standing on Y and centered at `at`. `top` is the radius of the
/// upper end: 0 makes a cone.
pub fn Stage::cylinder(
  self : Stage,
  at : @math3d.Vec3,
  radius : Double,
  height : Double,
  color : Int32,
  top~ : Double = radius,
  turn~ : @math3d.Quaternion = still(),
  alpha~ : Double = 1.0,
  glow~ : Bool = false,
  name~ : String = "cylinder",
) -> Unit {
  if radius <= 0.0 || height <= 0.0 {
    return
  }
  let taper = top / radius
  let mesh = shared_mesh("cylinder \{taper}", () => {
    @mesh3d.Mesh3D::cylinder(1.0, 1.0, 28, top_radius=taper)
  })
  let scale = vec(radius, height, radius)
  self.mesh(mesh, at, color, turn~, scale~, alpha~, glow~, name~)
}

///|
/// A straight rod between two points, `width` across: a laser, a rope, an aiming
/// line. When it is `end` across at the far point it is the cone of a searchlight;
/// draw that with an `alpha` of about 0.3.
pub fn Stage::line(
  self : Stage,
  from : @math3d.Vec3,
  to : @math3d.Vec3,
  color : Int32,
  width~ : Double = 0.05,
  end~ : Double = width,
  alpha~ : Double = 1.0,
  glow~ : Bool = true,
  name~ : String = "line",
) -> Unit {
  let along = to.sub(from)
  let length = along.length()
  if length < 1.0e-6 {
    return
  }
  let middle = from.lerp(to, 0.5)
  let along = facing(along)
  if end == width {
    let size = vec(width, width, length)
    self.box(middle, size, color, turn=along, alpha~, glow~, name~)
  } else {
    // A cylinder stands on Y, with its `top` at the far end.
    let lying = along.multiply(turn(pitch=-@math.PI / 2.0))
    let (radius, top) = (width.max(1.0e-3) / 2.0, end / 2.0)
    self.cylinder(
      middle,
      radius,
      length,
      color,
      top~,
      turn=lying,
      alpha~,
      glow~,
      name~,
    )
  }
}

///|
/// A checkered floor whose top is at `at`. The squares show distance and speed.
pub fn Stage::floor(
  self : Stage,
  at : @math3d.Vec3,
  width : Double,
  depth : Double,
  color : Int32,
  other~ : Int32 = @kit.darken(color, 0.08),
  cell~ : Double = 1.0,
  name~ : String = "floor",
) -> Unit {
  for parity in 0..<2 {
    let mesh = shared_mesh("floor \{width} \{depth} \{cell} \{parity}", () => {
      checker_mesh(width, depth, cell, parity)
    })
    if mesh.indices.length() > 0 {
      self.mesh(mesh, at, if parity == 0 { color } else { other }, name~)
    }
  }
}

///|
fn checker_mesh(
  width : Double,
  depth : Double,
  cell : Double,
  parity : Int32,
) -> @mesh3d.Mesh3D {
  let data : Array[Double] = []
  let indices : Array[Int32] = []
  let columns = (width / cell - 1.0e-6).ceil().to_int().max(1)
  let rows = (depth / cell - 1.0e-6).ceil().to_int().max(1)
  for row in 0..<rows {
    for column in 0..<columns {
      if (row + column) % 2 != parity {
        continue
      }
      let (x0, z0) = (
        column.to_double() * cell - width / 2.0,
        row.to_double() * cell - depth / 2.0,
      )
      let (x1, z1) = (
        (x0 + cell).min(width / 2.0),
        (z0 + cell).min(depth / 2.0),
      )
      let base = data.length() / 8
      @mesh3d.push_vertex(data, x0, 0.0, z1, 0.0, 1.0, 0.0, 0.0, 1.0)
      @mesh3d.push_vertex(data, x1, 0.0, z1, 0.0, 1.0, 0.0, 1.0, 1.0)
      @mesh3d.push_vertex(data, x1, 0.0, z0, 0.0, 1.0, 0.0, 1.0, 0.0)
      @mesh3d.push_vertex(data, x0, 0.0, z0, 0.0, 1.0, 0.0, 0.0, 0.0)
      @mesh3d.push_quad(indices, base)
    }
  }
  @mesh3d.Mesh3D::new(data, indices)
}

///|
/// A physics body, drawn as exactly the shape it collides with.
pub fn Stage::body(
  self : Stage,
  body : @physics3d.RigidBody,
  color : Int32,
  band? : Int32,
  alpha~ : Double = 1.0,
  name~ : String = "body \{body.id}",
) -> Unit {
  let turn = body.rotation
  match body.collider {
    SphereShape(offset~, radius~) =>
      self.ball(
        body.position.add(turn.rotate_vec3(offset)),
        radius,
        color,
        turn~,
        band?,
        alpha~,
        name~,
      )
    BoxShape(half_extents~, offset~) =>
      self.box(
        body.position.add(turn.rotate_vec3(offset)),
        half_extents.scale(2.0),
        color,
        turn~,
        alpha~,
        name~,
      )
    // An axis-aligned collider ignores the body's rotation.
    AABBShape(half_extents~, offset~) =>
      self.box(
        body.position.add(offset),
        half_extents.scale(2.0),
        color,
        alpha~,
        name~,
      )
  }
}

///|
/// Smallest sphere around the solids' boxes, which the sun's shadow map covers.
fn Stage::reach(self : Stage) -> (@math3d.Vec3, Double) {
  let mut low = vec(1.0e9, 1.0e9, 1.0e9)
  let mut high = low.negate()
  for item in self.items {
    if item.glow {
      continue
    }
    let bounds = item.mesh.bounds
    for x in [bounds.min_x, bounds.max_x] {
      for y in [bounds.min_y, bounds.max_y] {
        for z in [bounds.min_z, bounds.max_z] {
          let corner = item.model
            .mul_vec4(@math3d.Vec4::new(x, y, z, 1.0))
            .to_vec3()
          low = low.min(corner)
          high = high.max(corner)
        }
      }
    }
  }
  if low.x > high.x {
    return (vec(0.0, 0.0, 0.0), 1.0)
  }
  (low.lerp(high, 0.5), high.sub(low).length() / 2.0 + 0.01)
}

///|
/// World to the sun's clip space.
fn Stage::sun_matrix(self : Stage) -> @math3d.Mat4 {
  let (center, radius) = self.reach()
  @shadow3d.light_space_matrix(
    self.sun,
    center,
    radius * 2.0,
    radius,
    radius,
    radius * 3.0,
  )
}

///|
fn Stage::render(
  self : Stage,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  self.scene.publish()
  // Glass goes over what is behind it.
  let eye = self.view.camera.position
  let distance = (item : Item) => {
    let e = item.model.elements
    vec(e[12], e[13], e[14]).distance_squared(eye)
  }
  let solid = self.items.filter(item => item.alpha >= 1.0)
  let clear = self.items.filter(item => item.alpha < 1.0)
  clear.sort_by((a, b) => distance(b).compare(distance(a)))
  solid.append(clear)
  if @kit.is_headless() {
    self.preview(solid)
    []
  } else {
    self.gpu_commands(ctx, solid)
  }
}
