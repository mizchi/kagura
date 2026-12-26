///|
/// The player at a place near the coach, talking.
fn talking(x : Double, z : Double) -> Game {
  let game = Game::new()
  game.player.position = @math3d.Vec3::new(x, 0.0, z)
  game.run_for(1, ['F'])
  game
}

///|
/// Turn a page three times a second.
fn Game::listen(self : Game, tick : Int32) -> Unit {
  self.update(keys(if tick % 20 < 5 { [key_space] } else { [] }))
}

///|
test "the lesson leaves the same game, however early it is skipped" {
  // On either side of the coach, in the way, and after a fight.
  for at in [(-3.0, 1.2), (-1.5, -0.7), (-4.5, 0.5)] {
    for down in [false, true] {
      let uneven = @cutscene.uneven_skips(
        () => {
          let game = Game::new()
          if down {
            for _ in 0..<3 {
              game.rival.take_hit(@math3d.Vec3::unit_z())
            }
          }
          game.player.position = @math3d.Vec3::new(at.0, 0.0, at.1)
          game.run_for(1, ['F'])
          game
        },
        director=game => game.director,
        step=Game::listen,
        state=game => {
          Json([game.player.report(), game.rival.report()]).stringify()
        },
      )
      assert_eq(uneven, [])
    }
  }
}

///|
test "only talking starts the lesson, and it does not hit anyone" {
  let game = Game::new()
  game.run_for(1, ['F'])
  assert_false(game.director.is_playing())
  assert_true(talking(-3.0, 1.0).director.is_playing())
}

///|
test "the camera moves in small steps, except for the cut to the rival" {
  let game = talking(-3.0, 1.2)
  let camera = () => game.director.view(game.camera(1.6))
  let mut last = camera()
  let mut cuts = 0
  let mut tick = 0
  while game.director.is_playing() {
    game.listen(tick)
    tick += 1
    let next = camera()
    if next.position.distance(last.position) > 0.5 {
      cuts += 1
    }
    last = next
  }
  assert_eq(cuts, 1)
  assert_eq(last.position, game.camera(1.6).position)
}

///|
test "a key held through the lesson acts only once it was let go" {
  let game = talking(-3.0, 1.2)
  let start = game.player.position
  game.run_for(20, ['D', key_space])
  assert_eq(game.player.position, start)
  game.director.skip()
  game.run_for(20, ['D', key_space])
  // Walking goes on at once, jumping does not.
  assert_true(game.player.position.x > start.x + 1.0)
  assert_eq(game.player.position.y, 0.0)
  game.run_for(1, [])
  game.run_for(5, [key_space])
  assert_true(game.player.position.y > 0.2)
}

///|
test "a scene can let the player look, or walk along" {
  let game = Game::new()
  let start = game.player.position
  let tour : @cutscene.Cutscene[@camera3d.Camera3D] = @cutscene.Cutscene::new(
    "tour",
  )
  game.director.play(tour..allow(Look)..wait(10)..allow(Move)..wait(10))
  let all : Array[Int32] = ['W', 'E', 'F', key_space]
  game.run_for(10, all)
  assert_eq(game.player.position, start)
  assert_true(game.camera_yaw < 0.0)
  game.run_for(10, all)
  assert_true(game.player.position.z < start.z - 0.5)
  assert_eq(game.player.position.y, 0.0)
}

///|
/// One tick with the mouse button down on a place that the canvas declared.
fn Game::press(self : Game, id : String) -> Unit raise {
  guard self.words().spots().iter().find_first(spot => spot.id == id)
    is Some(spot) else {
    fail("there is no \{id} to press")
  }
  let (x, y) = (spot.x + spot.w / 2.0, spot.y + spot.h / 2.0)
  self.update(@core.new_input_snapshot_full(x, y, 0.0, 0.0, [], [0], [], []))
}

///|
test "the mouse turns the page and skips, and turns no camera meanwhile" {
  let game = talking(-3.0, 1.2)
  let yaw = game.camera_yaw
  game.run_for(90, [])
  game.press("line")
  assert_true(game.director.line() is None)
  for _ in 0..<60 {
    if game.director.is_playing() {
      game.press("skip")
    }
  }
  assert_false(game.director.is_playing())
  assert_eq(game.camera_yaw, yaw)
}

///|
test "what is said can be drawn and fits the screen" {
  let game = talking(-3.0, 1.2)
  let said : Array[String] = []
  let mut tick = 0
  while game.director.is_playing() {
    if game.director.line() is Some(line) && !said.contains(line.text) {
      said.push(line.text)
      assert_eq(@kit.missing_glyphs(line.by + line.text), "")
    }
    assert_eq(game.words().problems(), [])
    game.listen(tick)
    tick += 1
  }
  assert_eq(said.length(), 2)
  game.player.position = @math3d.Vec3::new(-3.0, 0.0, 1.2)
  assert_true(game.words().texts().contains("F: 話す"))
  assert_eq(game.words().problems(), [])
}

///|
/// Fails unless the whole head of `actor` shows between the bars, with nobody in
/// front of it.
fn Game::expect_face(self : Game, actor : Actor) -> Unit raise {
  let camera = self.director.view(self.camera(1.6))
  let top = actor.position.add(@math3d.Vec3::unit_y().scale(actor.size() * 1.8))
  for place in [actor.head(), top] {
    let at = camera
      .view_projection_matrix()
      .mul_vec4(@math3d.Vec4::new(place.x, place.y, place.z, 1.0))
    let (x, y) = (at.x / at.w, at.y / at.w)
    if at.w <= 0.0 || x.abs() > 0.7 || y < -0.5 || y > 0.8 {
      fail("\{actor.name} shows at \{x}, \{y}")
    }
  }
  self.view.root.render(self.scene())
  let seen = self.view.root
    .snapshot(camera~)
    .raycast(camera.position, actor.head().sub(camera.position))
  if !seen[0].0.has_suffix(actor.name) {
    fail("\{seen[0].0} hides \{actor.name}")
  }
}

///|
test "the lesson shows the face it is about, whoever plays the parts" {
  // Children, the usual size, and giants, as blocks.
  for player in [1.0, 1.8, 4.0] {
    for other in [1.0, 2.0, 4.0] {
      let game = Game::new()
      for actor in game.actors() {
        let height = if actor.name == "player" { player } else { other }
        actor.wear(@avatar3d.Avatar::block(height~))
      }
      game.player.position = @math3d.Vec3::new(-3.0, 0.0, 1.2)
      game.run_for(1, ['F'])
      // Both lines wait for the player to turn the page.
      game.run_for(90, [])
      game.expect_face(game.coach)
      game.run_for(1, [key_space])
      game.run_for(400, [])
      assert_true(game.director.line() is Some(_))
      game.expect_face(game.rival)
    }
  }
}
