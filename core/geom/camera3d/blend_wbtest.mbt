///|
fn looking(
  eye : (Double, Double, Double),
  target : (Double, Double, Double),
) -> Camera3D {
  Camera3D::new_perspective(
    @math3d.Vec3::new(eye.0, eye.1, eye.2),
    @math3d.Vec3::new(target.0, target.1, target.2),
    @math3d.Vec3::unit_y(),
    0.9,
    1.6,
    0.1,
    80.0,
  )
}

///|
fn Camera3D::ahead(self : Camera3D) -> @math3d.Vec3 {
  self.target.sub(self.position).normalize()
}

///|
fn assert_near(a : @math3d.Vec3, b : @math3d.Vec3) -> Unit raise {
  if a.distance(b) > 0.000001 {
    fail("\{a.x},\{a.y},\{a.z} is not \{b.x},\{b.y},\{b.z}")
  }
}

///|
test "halfway from looking along -Z to looking along -X" {
  let a = looking((0.0, 0.0, 5.0), (0.0, 0.0, 0.0))
  let b = looking((5.0, 0.0, 0.0), (0.0, 0.0, 0.0))
  let mid = a.blend(b, 0.5)
  let half = 0.5.sqrt()
  assert_near(mid.position, @math3d.Vec3::new(2.5, 0.0, 2.5))
  assert_near(mid.ahead(), @math3d.Vec3::new(-half, 0.0, -half))
  assert_true(physical_equal(a.blend(b, 0.0), a))
  assert_true(physical_equal(a.blend(b, 1.0), b))
}

///|
test "a camera that turns right around keeps to the horizon" {
  let a = looking((0.0, 2.0, 5.0), (0.0, 1.0, 0.0))
  for x in [0.0, 1.0e-12, -1.0e-12] {
    let b = looking((x, 2.0, -5.0), (0.0, 1.0, 0.0))
    for i in 0..<=20 {
      let mid = a.blend(b, i.to_double() / 20.0)
      assert_true((mid.ahead().y - a.ahead().y).abs() < 0.000001)
      assert_eq(mid.up, @math3d.Vec3::unit_y())
    }
    // Left of -Z is -X. It turns the same way, whatever the rounding says.
    assert_true(a.blend(b, 0.5).ahead().x < -0.9)
  }
}

///|
test "a camera that looks straight down has the heading of the other" {
  let down = looking((0.0, 5.0, 0.0), (0.0, 0.0, 0.0))
  let level = looking((0.0, 5.0, 0.0), (5.0, 5.0, 0.0))
  let half = 0.5.sqrt()
  let slanted = @math3d.Vec3::new(half, -half, 0.0)
  assert_near(down.blend(level, 0.5).ahead(), slanted)
  assert_near(level.blend(down, 0.5).ahead(), slanted)
}

///|
test "the lens changes with the view, but not from one kind to another" {
  let wide = looking((0.0, 0.0, 5.0), (0.0, 0.0, 0.0))
  let close = wide.framing(
    @math3d.Vec3::new(0.0, 0.0, 2.0),
    @math3d.Vec3::zero(),
    fov_y_rad=0.5,
  )
  assert_eq((close.aspect, close.near, close.far), (1.6, 0.1, 80.0))
  assert_true((wide.blend(close, 0.5).fov_y_rad - 0.7).abs() < 0.000001)
  let map = Camera3D::new_orthographic(
    @math3d.Vec3::new(0.0, 9.0, 0.0),
    @math3d.Vec3::zero(),
    @math3d.Vec3::unit_z(),
    -4.0,
    4.0,
    -3.0,
    3.0,
    0.1,
    20.0,
  )
  assert_true(physical_equal(wide.blend(map, 0.1), map))
}
