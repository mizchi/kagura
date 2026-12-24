///|
fn keys(pressed : Array[Int32]) -> @core.InputSnapshot {
  @core.new_input_snapshot(0.0, 0.0, 0.0, 0.0, pressed)
}

///|
fn Game::run_for(self : Game, ticks : Int32, pressed : Array[Int32]) -> Unit {
  for _ in 0..<ticks {
    self.update(keys(pressed))
  }
}

///|
test "W moves away from the camera, and Shift slows it down" {
  let game = Game::new()
  game.run_for(30, ['W'])
  let run = 3.0 - game.player.position.z
  assert_true((run * 2.0 - run_speed).abs() < 0.01)
  let slow = Game::new()
  slow.run_for(60, ['W', key_shift])
  assert_true((3.0 - slow.player.position.z - walk_speed).abs() < 0.01)
}

///|
test "a jump goes up and lands again" {
  let game = Game::new()
  game.run_for(10, [key_space])
  assert_false(game.player.grounded)
  assert_true(game.player.position.y > 0.5)
  game.run_for(60, [])
  assert_true(game.player.grounded)
  assert_eq(game.player.position.y, 0.0)
}

///|
test "a block stops a walk, and a jump gets on top of it" {
  let block = blocks[0]
  let game = Game::new()
  game.player.position = @math3d.Vec3::new(block.x - 2.0, 0.0, block.z)
  game.run_for(60, ['D'])
  assert_true(game.player.position.x < block.x - block.width / 2.0 + 0.1)
  assert_eq(game.player.position.y, 0.0)
  game.run_for(1, ['D', key_space])
  game.run_for(20, ['D'])
  game.run_for(30, [])
  assert_eq(game.player.position.y, block.top)
}

///|
test "nobody walks through someone else" {
  let game = Game::new()
  game.run_for(180, ['W'])
  assert_true(
    game.player.position.z >= game.rival.position.z + body_width - 0.01,
  )
}

///|
test "the arena has an edge" {
  let game = Game::new()
  game.run_for(600, ['A'])
  assert_eq(game.player.position.x, -arena)
}

///|
test "someone who went down gets up again" {
  let game = Game::new()
  for _ in 0..<3 {
    game.rival.take_hit(@math3d.Vec3::unit_z())
  }
  assert_eq(game.rival.health, 0)
  game.run_for(200, [])
  assert_eq(game.rival.health, 0)
  game.run_for(60, [])
  assert_eq(game.rival.health, 3)
}
