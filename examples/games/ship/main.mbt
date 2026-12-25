///|
fn main {
  let game = ShipGame::new(@kit.host_seed())
  game.jump(@kit.host_start())
  @kit.run(game, title="遠い港まで")
}
