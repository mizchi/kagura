///|
let looking_down : View = View::new(vec(0.0, 8.0, 8.0), vec(0.0, 0.0, 0.0))

///|
test "the point under the pointer is where it was drawn" {
  for at in [vec(0.0, 0.0, 0.0), vec(3.0, 0.0, -2.0), vec(-1.5, 2.0, 1.0)] {
    guard! looking_down.screen(at) is Some((x, y))
    guard! looking_down.ground(x, y, height=at.y) is Some(found)
    assert_true(found.sub(at).length() < 1.0e-6)
  }
  // The middle of the picture shows the target, right is +X, up is away.
  assert_eq(looking_down.screen(vec(0.0, 0.0, 0.0)), Some((480.0, 270.0)))
  guard! looking_down.screen(vec(1.0, 0.0, -1.0)) is Some((x, y))
  assert_true(x > 480.0 && y < 270.0)
}

///|
test "what is behind the camera has no place, and the sky no ground" {
  let level = View::new(vec(0.0, 1.0, 0.0), vec(0.0, 1.0, -5.0))
  assert_eq(level.screen(vec(0.0, 1.0, 3.0)), None)
  assert_true(level.ground(480.0, 100.0) is None)
  assert_true(level.ground(480.0, 400.0) is Some(_))
  // Straight down works too: up on the screen is -Z.
  let above = View::new(vec(0.0, 9.0, 0.0), vec(0.0, 0.0, 0.0))
  guard! above.screen(vec(0.0, 0.0, -1.0)) is Some((_, y))
  assert_true(y < 270.0)
}

///|
/// The CPU's picture at the place where `at` appears.
fn color_at(stage : Stage, at : @math3d.Vec3) -> (Int32, Int32, Int32) {
  guard! stage.view.screen(at) is Some((x, y))
  let pixels = stage.paint(stage.items)
  let i = (y.to_int() * stage.view.width.to_int() + x.to_int()) * 4
  (pixels[i], pixels[i + 1], pixels[i + 2])
}

///|
fn small_stage() -> Stage {
  let view = View::new(
    vec(0.0, 8.0, 8.0),
    vec(0.0, 0.0, 0.0),
    width=192.0,
    height=108.0,
  )
  // Light falls straight down.
  Stage::new(@kit.Canvas::new(), view, sky=0x102030, sun=vec(0.0, -1.0, 0.0))
}

///|
test "the nearer solid hides the farther one, whatever the order" {
  let at = vec(0.0, 1.0, 0.0)
  for near_first in [true, false] {
    let stage = small_stage()
    let near = () => stage.box(vec(0.0, 0.5, 0.0), vec(1.0, 1.0, 1.0), 0xff0000)
    let far = () => {
      stage.box(vec(0.0, -2.0, -2.0), vec(8.0, 1.0, 8.0), 0x00ff00)
    }
    if near_first {
      near()
      far()
    } else {
      far()
      near()
    }
    let (red, green, _) = color_at(stage, at)
    assert_true(red > 100 && green == 0)
  }
}

///|
test "a solid shades the floor under it, and glow ignores light" {
  let stage = small_stage()
  stage.floor(vec(0.0, 0.0, 0.0), 8.0, 8.0, 0xffffff, other=0xffffff)
  let (lit, _, _) = color_at(stage, vec(1.0, 0.0, 0.0))
  stage.box(vec(1.0, 3.0, 0.0), vec(1.0, 0.2, 1.0), 0xff0000)
  let (shaded, _, _) = color_at(stage, vec(1.0, 0.0, 0.0))
  assert_true(shaded * 3 < lit * 2)
  stage.ball(vec(-2.0, 0.5, 0.0), 0.5, 0x804020, glow=true)
  assert_eq(color_at(stage, vec(-2.0, 0.5, 0.0)), (0x80, 0x40, 0x20))
  // Nothing drawn: the sky.
  assert_eq(stage.paint(stage.items).iter().take(3).to_array(), [16, 32, 48])
}

///|
test "a body is drawn where and as the physics has it" {
  let stage = small_stage()
  let body = @physics3d.RigidBody::new_dynamic(
    7,
    vec(2.0, 1.0, 0.0),
    1.0,
    BoxShape(half_extents=vec(1.0, 0.5, 0.5), offset=vec(0.0, 0.0, 0.0)),
  )
  stage.body({ ..body, rotation: turn(yaw=@math.PI / 2.0), }, 0xffffff)
  let corner = stage.items[0].model.mul_vec4(
    @math3d.Vec4::new(0.5, 0.5, 0.5, 1.0),
  )
  // Half a turn left: the long side now runs along Z.
  assert_true((corner.x - 2.5).abs() < 1.0e-9)
  assert_true((corner.y - 1.5).abs() < 1.0e-9)
  assert_true((corner.z.abs() - 1.0).abs() < 1.0e-9)
}

///|
test "facing turns the front along a direction" {
  for
    direction in [
      vec(1.0, 0.0, 0.0),
      vec(0.0, 0.0, 2.0),
      vec(-1.0, 1.0, 0.5),
      vec(0.0, -3.0, 0.0),
    ] {
    let front = facing(direction).rotate_vec3(vec(0.0, 0.0, -1.0))
    assert_true(front.sub(direction.normalize()).length() < 1.0e-6)
  }
}

///|
test "a night dims everything but glow, and a beam widens to its end" {
  let night = Stage::new(
    @kit.Canvas::new(),
    small_stage().view,
    sun=vec(0.0, -1.0, 0.0),
    light=0.25,
  )
  let day = small_stage()
  for stage in [day, night] {
    stage.box(vec(0.0, 0.5, 0.0), vec(1.0, 1.0, 1.0), 0xffffff)
    stage.ball(vec(2.0, 0.5, 0.0), 0.5, 0xffffff, glow=true)
  }
  let top = vec(0.0, 1.0, 0.0)
  assert_true(color_at(night, top).0 * 3 < color_at(day, top).0)
  assert_eq(color_at(night, vec(2.0, 0.5, 0.0)).0, 255)
  let stage = small_stage()
  stage.line(
    vec(-3.0, 0.0, 0.0),
    vec(3.0, 0.0, 0.0),
    0xffffff,
    width=0.2,
    end=3.0,
  )
  let white = (255, 255, 255)
  assert_eq(color_at(stage, vec(2.5, 0.0, 1.0)), white)
  assert_eq(color_at(stage, vec(2.5, 0.0, -1.0)), white)
  assert_false(color_at(stage, vec(-2.5, 0.0, 1.0)) == white)
  assert_eq(color_at(stage, vec(-2.5, 0.0, 0.0)), white)
}

///|
test "a group moves and turns its parts as one" {
  let stage = small_stage()
  let front = vec(0.0, 0.0, -2.0)
  // Turned to +X, the part in front lies at +X of the group.
  stage.group(vec(1.0, 0.0, 1.0), turn=facing(vec(1.0, 0.0, 0.0)), () => {
    stage.box(front, vec(1.0, 1.0, 1.0), 0xff0000)
    stage.group(front, turn=facing(vec(1.0, 0.0, 0.0)), () => {
      stage.box(front, vec(1.0, 1.0, 1.0), 0x00ff00)
    })
  })
  stage.box(front, vec(1.0, 1.0, 1.0), 0x0000ff)
  let places = stage.items.map(item => {
    item.model.mul_vec4(@math3d.Vec4::new(0.0, 0.0, 0.0, 1.0)).to_vec3()
  })
  for i, at in [vec(3.0, 0.0, 1.0), vec(3.0, 0.0, 3.0), front] {
    assert_true(places[i].sub(at).length() < 1.0e-9)
  }
}

///|
test "a cutscene takes the camera from one view to another and back" {
  let game = View::new(vec(0.0, 9.0, 0.0), vec(0.0, 0.0, 0.0), width=640.0)
  let near = game.framing(vec(4.0, 1.0, 2.0), vec(0.0, 1.0, 0.0), fov=30.0)
  assert_eq((near.width, near.height), (640.0, 540.0))
  assert_true(
    (near.framing(vec(1.0, 1.0, 1.0), vec(0.0, 0.0, 0.0)).camera.fov_y_rad -
    near.camera.fov_y_rad).abs() <
    1.0e-12,
  )
  let scene : @cutscene.Cutscene[View] = @cutscene.Cutscene::new("scene")
  let cutscenes : @kit.Cutscenes[View] = @kit.Cutscenes::new()
  cutscenes.play(scene..shot(blend=20, (_, _) => near)..wait(30))
  let mut last = game
  let mut steps = 0
  while cutscenes.is_playing() {
    cutscenes.step(@kit.Frame::idle()) |> ignore
    let view = cutscenes.view(game)
    // Small steps, and what it looks at is always in the picture.
    assert_true(view.camera.position.distance(last.camera.position) < 1.0)
    guard! view.screen(vec(0.0, 0.5, 0.0)) is Some((x, y))
    assert_true(x > 0.0 && x < 640.0 && y > 0.0 && y < 540.0)
    last = view
    steps += 1
    if steps == 30 {
      assert_eq(view.camera.position, near.camera.position)
    }
  }
  assert_eq(last.camera.position, game.camera.position)
}
