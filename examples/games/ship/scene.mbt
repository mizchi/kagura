///|
/// The last enemy steams in and bars the harbor. Its lesson comes after that.
fn ShipGame::meet_flagship(self : ShipGame) -> @cutscene.Cutscene[@kit.Camera] {
  let look = (camera : @kit.Camera, x : Double) => {
    camera.framing(x, 212.0, zoom=2.0).within(0.0, 0.0, 960.0, 540.0)
  }
  self.away = 1.0
  let scene : @cutscene.Cutscene[@kit.Camera] = @cutscene.Cutscene::new(
    "flagship",
    back=0,
  )
  scene
  ..shot(blend=40, (camera, _) => look(camera, ship_x + room_w * 1.5))
  ..wait(50)
  ..line(
    "この先が港だ。もうすぐ着くぞ。",
    by=role_name(Deckhand),
  )
  ..shot(blend=60, (camera, _) => look(camera, foe_x + room_w))
  ..during(150, t => self.away = (1.0 - t) * (1.0 - t))
  ..wait(110)
  ..cue(() => @kit.tone(98.0, 92.0, 1100, wave="sawtooth", volume=0.06))
  ..wait(40)
  ..line(
    "\{foe_name(Flagship)}だ。港の入口をふさいでいる。",
    by=role_name(Deckhand),
  )
  ..line(
    "ここからは逃げられない。あれを沈めれば、港に着く。",
    by=role_name(Gunner),
  )
  // Back to the whole battle first: the lesson covers the middle of it.
  ..shot(blend=40, (camera, _) => camera)
  ..wait(40)
  ..fact(() => self.screen.show(Teach))
}

///|
/// Draw what belongs to the enemy where it is now: nowhere until it comes in from
/// the right.
fn ShipGame::at_foe(
  self : ShipGame,
  canvas : @kit.Canvas,
  draw : () -> Unit,
) -> Unit {
  if self.away < 1.0 {
    canvas.shifted((self.away * 420.0).round(), 0.0, draw)
  }
}

///|
/// `kagura play --initial-state harbor` begins on the chart, with the harbor as
/// the next section.
fn ShipGame::jump(self : ShipGame, start : String) -> Unit {
  match start {
    "" => ()
    "harbor" => {
      self.voyage = @sim.Voyage::before_harbor(self.seed)
      self.screen.show(Play)
      self.open_chart()
    }
    _ => println("no start named \{start}")
  }
}
