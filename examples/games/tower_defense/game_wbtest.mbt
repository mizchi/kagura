///|
fn TowerDefense::click(self : TowerDefense, id : String) -> Unit {
  @testing.click(self, id)
}

///|
fn TowerDefense::click_cell(
  self : TowerDefense,
  column : Int32,
  row : Int32,
) -> Unit {
  let (x, y) = board.center(column, row)
  @testing.click(self, "board", x~, y~)
}

///|
test "from the title to the first wave with the mouse alone" {
  let game = TowerDefense::new()
  @testing.look(game) |> ignore
  game.click("start")
  @testing.look(game) |> ignore
  // The bow is already in hand.
  game.click_cell(10, 2)
  game.click_cell(4, 2)
  assert_eq(game.world.towers.length(), 2)
  game.click("call")
  assert_eq(game.world.wave, 1)
  @testing.look(game) |> ignore
}

///|
test "a tower is upgraded and sold from its panel" {
  let game = TowerDefense::new()
  game.click("start")
  game.click_cell(10, 2)
  game.click_cell(10, 2)
  @testing.look(game) |> ignore
  game.click("upgrade")
  assert_eq(game.world.towers[0].level, 2)
  game.click("sell")
  assert_eq(game.world.towers.length(), 0)
  assert_true(game.tool is Nothing)
}

///|
test "refusals say why" {
  let game = TowerDefense::new()
  game.click("start")
  game.click_cell(5, 1)
  inspect(game.notice.text(), content="道の上には建てられません")
}

///|
test "losing explains the worst wave and can be retried" {
  let game = TowerDefense::new()
  game.click("start")
  for _ in 0..<6000 {
    if !game.world.fighting() {
      game.click("call")
    }
    game.click("")
    if game.screen.current() == Over {
      break
    }
  }
  assert_true(game.screen.current() == Over)
  @testing.look(game) |> ignore
  assert_true(game.review()[1].contains("第1波"))
  game.click("retry")
  assert_eq(game.world.wave, 0)
}

///|
test "every advice line fits the hint bar" {
  for wave in 1..<=@sim.waves.length() {
    @testing.fits("次は第\{wave}波。" + advice(wave), 690.0)
    inspect(@kit.missing_glyphs(advice(wave)), content="")
  }
}
