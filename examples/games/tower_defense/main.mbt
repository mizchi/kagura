///|
fn main {
  let game = TowerDefense::new()
  game.jump(@kit.host_start())
  @kit.run(game, title="峠の砦")
}
