///|
/// Every string a state shows must be drawable; a missing glyph is a blank.
fn check_text(game : TowerDefense) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(game, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
}

///|
fn TowerDefense::click(self : TowerDefense, id : String) -> Unit {
  @kit.Game::step(self, @kit.Frame::clicking(id))
}

///|
fn TowerDefense::click_cell(
  self : TowerDefense,
  column : Int32,
  row : Int32,
) -> Unit {
  let (x, y) = to_screen((column.to_double() + 0.5, row.to_double() + 0.5))
  @kit.Game::step(self, { ..@kit.Frame::clicking("board"), x, y, })
}

///|
test "from the title to the first wave with the mouse alone" {
  let game = TowerDefense::new()
  check_text(game)
  game.click("start")
  check_text(game)
  // The bow is already in hand.
  game.click_cell(10, 2)
  game.click_cell(4, 2)
  assert_eq(game.world.towers.length(), 2)
  game.click("call")
  assert_eq(game.world.wave, 1)
  check_text(game)
}

///|
test "a tower is upgraded and sold from its panel" {
  let game = TowerDefense::new()
  game.click("start")
  game.click_cell(10, 2)
  game.click_cell(10, 2)
  check_text(game)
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
  inspect(game.notice, content="道の上には建てられません")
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
    if game.screen == Over {
      break
    }
  }
  assert_true(game.screen == Over)
  check_text(game)
  assert_true(game.review()[1].contains("第1波"))
  game.click("retry")
  assert_eq(game.world.wave, 0)
}

///|
test "every advice line fits the hint bar" {
  for wave in 1..<=@sim.waves.length() {
    assert_true(
      @kit.wrap("次は第\{wave}波。" + advice(wave), 690.0).length() <= 2,
    )
    inspect(@kit.missing_glyphs(advice(wave)), content="")
  }
}
