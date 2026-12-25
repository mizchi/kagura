///|
/// The end of a won attempt: the light spreads over the floor before the result
/// is shown.
fn Rogue::reach_light(self : Rogue) -> @cutscene.Cutscene[@kit.Camera] {
  let look = (camera : @kit.Camera, zoom : Double) => {
    let (x, y) = self.center_of(self.world.at)
    camera.framing(x, y, zoom~).within(0.0, 0.0, 960.0, 540.0)
  }
  let scene : @cutscene.Cutscene[@kit.Camera] = @cutscene.Cutscene::new(
    "light",
    back=0,
  )
  scene
  ..shot(blend=60, (camera, _) => look(camera, 3.0))
  ..wait(80)
  ..line("地の底で、灯はまだ燃えていた。")
  ..cue(() => @kit.tone(220.0, 440.0, 1600, volume=0.05))
  ..shot(blend=120, (camera, _) => look(camera, 1.5))
  ..during(140, t => self.glow = t)
  ..wait(150)
  ..line(
    "光が広がり、来た道が見えるようになった。これで帰れる。",
  )
  ..shot(blend=40, (camera, _) => camera)
  ..wait(40)
  ..fact(() => {
    self.glow = 1.0
    self.screen.show(Over)
  })
}

///|
/// How far the light has spread from where it stands, in cells.
fn Rogue::spread(self : Rogue) -> Double {
  self.glow * 24.0
}

///|
/// `kagura play --initial-state light` begins on the last floor, one step away
/// from the light.
fn Rogue::jump(self : Rogue, start : String) -> Unit {
  match start {
    "" => ()
    "light" => {
      self.begin(@sim.World::beside_light(self.seed))
      self.screen.show(Play)
    }
    _ => println("no start named \{start}")
  }
}
