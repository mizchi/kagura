///|
fn main {
  let game = Rogue::new()
  game.jump(@kit.host_start())
  @kit.run(game, title="地の底の灯")
}
