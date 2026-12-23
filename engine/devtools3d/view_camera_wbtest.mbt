///|
fn near(a : @math3d.Vec3, b : @math3d.Vec3) -> Bool {
  a.sub(b).length() < 1.0e-6
}

///|
fn v(x : Double, y : Double, z : Double) -> @math3d.Vec3 {
  @math3d.Vec3::new(x, y, z)
}

///|
fn player() -> @camera3d.Camera3D {
  @camera3d.Camera3D::new_perspective(
    v(3.0, 4.0, 5.0),
    v(1.0, 1.0, -2.0),
    @math3d.Vec3::unit_y(),
    1.0,
    1.5,
    0.1,
    100.0,
  )
}

///|
test "attached view returns the player's camera untouched" {
  let view = ViewCamera::new()
  assert_false(view.detach())
  let camera = view.resolve(player())
  assert_eq(camera.position.x, 3.0)
  assert_eq(camera.far, 100.0)
}

///|
test "detaching starts at the player's viewpoint and then stays put" {
  let view = ViewCamera::new()
  ignore(view.resolve(player()))
  assert_true(view.detach())
  let camera = view.resolve(player())
  assert_true(near(camera.position, v(3.0, 4.0, 5.0)))
  assert_true(near(camera.target, v(1.0, 1.0, -2.0)))
  let moved = @camera3d.Camera3D::new_perspective(
    v(50.0, 0.0, 0.0),
    v(0.0, 0.0, 0.0),
    @math3d.Vec3::unit_y(),
    1.0,
    2.0,
    0.1,
    100.0,
  )
  let camera = view.resolve(moved)
  assert_true(near(camera.position, v(3.0, 4.0, 5.0)))
  assert_eq(camera.aspect, 2.0)
  view.attach()
  assert_eq(view.resolve(moved).position.x, 50.0)
}

///|
test "fly keeps height and moves along the view" {
  let view = ViewCamera::new()
  // Looks along -Z, slightly down.
  ignore(
    view.resolve(
      @camera3d.Camera3D::new_perspective(
        v(0.0, 2.0, 4.0),
        v(0.0, 0.0, 0.0),
        @math3d.Vec3::unit_y(),
        1.0,
        1.0,
        0.1,
        100.0,
      ),
    ),
  )
  assert_true(view.detach())
  view.fly(1.0, 0.5, 3.0)
  let camera = view.resolve(player())
  assert_true(near(camera.position, v(1.0, 2.5, 1.0)))
}

///|
test "focus fits the ball in both view directions" {
  let view = ViewCamera::new()
  ignore(view.resolve(player()))
  assert_true(view.focus(v(10.0, 0.0, 0.0), 2.0))
  let camera = view.resolve(player())
  assert_true(near(camera.target, v(10.0, 0.0, 0.0)))
  let distance = camera.position.sub(camera.target).length()
  assert_true(distance * @math.sin(0.5) > 2.0)
  assert_false(view.focus(v(@double.not_a_number, 0.0, 0.0), 1.0))
}

///|
test "orthographic player camera gets a usable perspective observer" {
  let view = ViewCamera::new()
  ignore(
    view.resolve(
      @camera3d.Camera3D::new_orthographic(
        v(0.0, 10.0, 10.0),
        v(0.0, 0.0, 0.0),
        @math3d.Vec3::unit_y(),
        -8.0,
        8.0,
        -4.0,
        4.0,
        -10.0,
        50.0,
      ),
    ),
  )
  assert_true(view.detach())
  let free = view.free.unwrap()
  assert_eq(free.aspect, 2.0)
  assert_true(free.near > 0.0)
  assert_true(free.fov_y_rad > 0.0)
}

///|
test "dolly never crosses the target" {
  let view = ViewCamera::new()
  ignore(view.resolve(player()))
  assert_true(view.detach())
  for _ in 0..<100 {
    view.dolly(0.5)
  }
  assert_eq(view.free.unwrap().distance, min_distance)
}
