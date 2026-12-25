///|
/// The general comes through the pass. The battle stands still while the player
/// gets to know him, and sees where he must not arrive.
fn TowerDefense::meet_general(
  self : TowerDefense,
  general : @sim.Enemy,
) -> @cutscene.Cutscene[@kit.Camera] {
  let look = (camera : @kit.Camera, place : (Double, Double), zoom : Double) => {
    let (x, y) = board.point(place)
    // The bars of the scene hide the few pixels below the board.
    camera
    .framing(x, y, zoom~)
    .within(board.x, board.y, board.width(), board.height() + 34.0)
  }
  let scene : @cutscene.Cutscene[@kit.Camera] = @cutscene.Cutscene::new(
    "general",
  )
  scene
  ..cue(() => @kit.tone(130.0, 90.0, 700, wave="sawtooth", volume=0.05))
  ..shot(blend=40, (camera, _) => look(camera, general.position(), 3.0))
  ..wait(50)
  ..cue(() => {
    self.fx.shake(8.0)
    @kit.play(Hit, pitch=0.4)
  })
  ..line(
    "大将だ！ ほかの敵とは体の大きさが違うぞ。",
    by="見張り",
  )
  ..shot(blend=60, (camera, _) => {
    look(camera, @sim.road_point(@sim.road_length), 2.0)
  })
  ..wait(40)
  ..line(
    "城に入られたら、耐久が\{general.kind.stats().harm}減る。大将をクリックして、全部の塔で狙え！",
    by="見張り",
  )
  ..fact(() => self.met = true)
}

///|
/// The general, once he has come out far enough to be seen.
fn TowerDefense::arriving(self : TowerDefense) -> @sim.Enemy? {
  self.world.enemies
  .iter()
  .find_first(enemy => enemy.kind == Ogre && enemy.walked > 2.0)
}

///|
/// `kagura play --initial-state general` begins in the last wave, shortly before
/// he comes.
fn TowerDefense::jump(self : TowerDefense, start : String) -> Unit {
  match start {
    "" => ()
    "general" => {
      self.restart()
      self.world = @sim.World::before(@sim.waves.length())
      for
        plan in (
          [
            (Bow, 10, 2),
            (Cannon, 4, 2),
            (Frost, 5, 3),
            (Cannon, 10, 3),
            (Bow, 4, 5),
            (Cannon, 4, 6),
            (Frost, 9, 6),
            (Bow, 12, 6),
          ] : Array[(@sim.TowerKind, Int32, Int32)]) {
        self.world.build(plan.0, plan.1, plan.2) |> ignore
        if self.world.tower_at(plan.1, plan.2) is Some(tower) {
          self.world.upgrade(tower) |> ignore
          self.world.upgrade(tower) |> ignore
        }
      }
      self.world.call_wave() |> ignore
    }
    _ => println("no start named \{start}")
  }
}
