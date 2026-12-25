///|
fn near(a : (Double, Double), b : (Double, Double)) -> Bool {
  (a.0 - b.0).abs() < 1.0e-6 && (a.1 - b.1).abs() < 1.0e-6
}

///|
/// Where every corner of every triangle is, in pixels.
fn Canvas::corners(self : Canvas) -> Array[(Double, Double)] {
  let corners = []
  for batch in self.batches {
    for i in 0..<(batch.vertices.length() / 4) {
      corners.push(
        (
          (batch.vertices[i * 4] + 1.0) / 2.0 * self.width,
          (1.0 - batch.vertices[i * 4 + 1]) / 2.0 * self.height,
        ),
      )
    }
  }
  corners
}

///|
/// One of everything that has a place on a map.
fn draw_map(canvas : Canvas) -> Unit {
  let sheet = Sheet::new("map.png", 64, 64)
  sheet.arrival = Arrived
  canvas.rect(300.0, 200.0, 40.0, 30.0, 0x112233)
  canvas.frame(300.0, 200.0, 40.0, 30.0, 0x445566)
  canvas.bar(300.0, 240.0, 40.0, 6.0, 0.5, 0x778899)
  canvas.line(300.0, 200.0, 350.0, 260.0, 0x223344)
  canvas.arrow(350.0, 200.0, 300.0, 260.0, 0x334455)
  canvas.star(400.0, 220.0, 16.0, 0x99aabb)
  canvas.tile((3, 4), 420.0, 200.0, 0xaabbcc)
  canvas.pixels(["kw", "wk"], 460.0, 200.0)
  canvas.image(sheet, (0.0, 0.0, 32.0, 32.0), 480.0, 200.0, 32.0, 32.0)
  canvas.image(
    sheet,
    (0.0, 0.0, 32.0, 32.0),
    520.0,
    200.0,
    32.0,
    32.0,
    turn=0.5,
  )
  canvas.picture(7100, 560.0, 200.0, 32.0, 32.0)
  canvas.text(300.0, 280.0, "城門", align=Center)
  canvas.panel(340.0, 280.0, 60.0, 40.0)
  canvas.button("gate", 420.0, 280.0, 80.0, 30.0, "開ける")
  canvas.shifted(4.0, -6.0, () => canvas.rect(520.0, 290.0, 9.0, 9.0, 0x0))
}

///|
test "everything on the map is where the camera shows it" {
  let plain = Canvas::new()
  draw_map(plain)
  for
    camera in [
      Camera::new(),
      Camera::new(x=420.0, y=250.0),
      Camera::new(x=420.0, y=250.0, zoom=2.0),
      Camera::new(x=410.5, y=251.25, zoom=1.7),
      Camera::new(x=300.0, y=100.0, zoom=0.5),
    ] {
    let canvas = Canvas::new()
    canvas.through(camera, () => draw_map(canvas))
    let expected = plain.corners().map(at => camera.screen(at.0, at.1))
    let corners = canvas.corners()
    assert_eq(corners.length(), expected.length())
    for i, corner in corners {
      assert_true(near(corner, expected[i]))
    }
    // Afterwards the canvas draws as before.
    let from = corners.length()
    canvas.rect(10.0, 20.0, 5.0, 5.0, 0x0)
    assert_true(near(canvas.corners()[from], (10.0, 20.0)))
  }
}

///|
test "a large circle is as round as one drawn large" {
  let (seen, drawn) = (Canvas::new(), Canvas::new())
  seen.through(Camera::new(zoom=3.0), () => {
    seen.circle(480.0, 270.0, 20.0, 0x0)
    seen.ring(480.0, 270.0, 20.0, 0x1, width=2.0)
  })
  drawn.circle(480.0, 270.0, 60.0, 0x0)
  drawn.ring(480.0, 270.0, 60.0, 0x1, width=6.0)
  let (seen, drawn) = (seen.corners(), drawn.corners())
  assert_eq(seen.length(), drawn.length())
  for i, corner in seen {
    assert_true(near(corner, drawn[i]))
  }
}

///|
test "a place on the map and the point on the screen belong together" {
  let camera = Camera::new(x=1200.0, y=700.0, zoom=2.0)
  assert_eq(camera.screen(1200.0, 700.0), (480.0, 270.0))
  assert_eq(camera.screen(1210.0, 695.0), (500.0, 260.0))
  assert_eq(camera.place(500.0, 260.0), (1210.0, 695.0))
  let camera = Camera::new(x=333.3, y=77.7, zoom=1.3)
  let (x, y) = camera.screen(12.0, 34.0)
  assert_true(near(camera.place(x, y), (12.0, 34.0)))
  // Another size of the screen.
  let camera = Camera::new(x=50.0, y=60.0, width=640.0, height=360.0)
  assert_eq(camera.screen(50.0, 60.0), (320.0, 180.0))
}

///|
test "letters stay on whole pixels at a whole zoom" {
  let camera = Camera::new(x=100.3, y=80.8, zoom=2.0)
  let (x, y) = camera.screen(10.0, 10.0)
  assert_eq((x, y), (x.round(), y.round()))
}

///|
test "within keeps the outside of the map out of sight" {
  let map = (camera : Camera) => camera.within(0.0, 0.0, 2000.0, 1000.0)
  let at = (camera : Camera) => (camera.x, camera.y)
  assert_eq(at(map(Camera::new(x=0.0, y=0.0))), (480.0, 270.0))
  assert_eq(at(map(Camera::new(x=1990.0, y=990.0))), (1520.0, 730.0))
  assert_eq(at(map(Camera::new(x=900.0, y=500.0))), (900.0, 500.0))
  // Closer up it may go nearer to the edge.
  assert_eq(at(map(Camera::new(x=0.0, y=0.0, zoom=2.0))), (240.0, 135.0))
  // Further away than the map is large.
  assert_eq(at(map(Camera::new(x=0.0, y=0.0, zoom=0.4))), (1000.0, 500.0))
}

///|
test "between two cameras it grows evenly and never looks outside" {
  let map = (camera : Camera) => camera.within(0.0, 0.0, 2000.0, 1000.0)
  let far = map(Camera::new(x=0.0, y=1000.0))
  let close = map(far.framing(0.0, 400.0, zoom=4.0))
  let at = (t : Double) => @cutscene.Blend::blend(far, close, t)
  let same = (a : Camera, b : Camera) => {
    near((a.x, a.y), (b.x, b.y)) && (a.zoom - b.zoom).abs() < 1.0e-9
  }
  assert_true(same(at(0.0), far))
  assert_true(same(at(1.0), close))
  assert_true((at(0.5).zoom - 2.0).abs() < 1.0e-9)
  for i in 0..<21 {
    let t = i.to_double() / 20.0
    let camera = at(t)
    assert_true(same(camera, map(camera)))
    // What both show at the left edge of the screen stays there.
    assert_true(near((camera.screen(0.0, 0.0).0, 0.0), (0.0, 0.0)))
    // The way back passes the same places.
    assert_true(same(camera, @cutscene.Blend::blend(close, far, 1.0 - t)))
  }
  // Without a zoom it is a straight, even way.
  let aside = far.framing(880.0, 730.0)
  assert_true(
    same(@cutscene.Blend::blend(far, aside, 0.25), far.framing(580.0, 730.0)),
  )
}

///|
/// A map twice as wide as the screen, with a chest near its right end.
priv struct Explorer {
  mut camera : Camera
  cutscenes : Cutscenes[Camera]
  log : Array[String]
}

///|
fn Explorer::new(camera : Camera) -> Explorer {
  { camera, cutscenes: Cutscenes::new(), log: [], }
}

///|
impl Game for Explorer with fn step(self, frame) {
  let frame = self.cutscenes.step(frame)
  if frame.click != "" {
    let (x, y) = self.camera.place(frame.x, frame.y)
    self.log.push("\{frame.click} \{x.round()},\{y.round()}")
  }
}

///|
impl Game for Explorer with fn draw(self, canvas) {
  canvas.through(self.cutscenes.view(self.camera), () => {
    canvas.area("chest", 1700.0, 300.0, 40.0, 40.0) |> ignore
    canvas.text(1720.0, 280.0, "宝箱", align=Center)
    canvas.button("door", 940.0, 100.0, 120.0, 40.0, "とびら")
  })
  canvas.button("menu", 10.0, 10.0, 80.0, 30.0, "メニュー")
  self.cutscenes.draw(canvas)
}

///|
test "what is on the map is pressed where it appears" {
  let runner = Runner::new(
    Explorer::new(Camera::new(x=480.0, y=270.0)),
    960,
    540,
  )
  let press = (line : String) => {
    runner.game.log.clear()
    let answer = runner.obey(line)
    (answer, runner.game.log.copy())
  }
  // Out of sight: not a word of it, and no press on it.
  assert_false(runner.current().texts().contains("宝箱"))
  assert_true(press("click chest").0 != "")
  // The door is cut off by the edge. The part in sight answers.
  assert_eq(press("click door"), ("", ["door 950,120"]))
  assert_eq(runner.current().problems(), [])
  runner.game.camera = Camera::new(x=1720.0, y=320.0, zoom=3.0)
  assert_eq(runner.obey("wait 1"), "")
  assert_true(runner.current().texts().contains("宝箱"))
  assert_eq(press("click chest"), ("", ["chest 1720,320"]))
  assert_eq(press("click 535,325"), ("", ["chest 1738,338"]))
  assert_eq(press("click 545,325"), ("", []))
  // What is drawn outside of the map stays.
  assert_eq(press("click menu").1.length(), 1)
}

///|
test "a scene takes the camera over the map and gives it back" {
  let runner = Runner::new(
    Explorer::new(Camera::new(x=480.0, y=270.0)),
    960,
    540,
  )
  let scene : @cutscene.Cutscene[Camera] = @cutscene.Cutscene::new("chest")
  runner.game.cutscenes.play(
    scene
    ..shot(blend=10, (camera, _) => camera.framing(1720.0, 320.0, zoom=2.0))
    ..wait(20)
    ..line("あの箱だ。"),
  )
  let sees = (text : String) => runner.current().texts().contains(text)
  assert_false(sees("宝箱"))
  assert_eq(runner.obey("wait 40"), "")
  assert_true(sees("宝箱") && sees("あの箱だ。"))
  // The chest is on the screen but belongs to the scene now.
  assert_eq(runner.current().spots().map(spot => spot.id), ["line", "skip"])
  assert_eq(runner.current().problems(), [])
  assert_eq(runner.obey("key space"), "")
  assert_eq(runner.obey("wait 60"), "")
  assert_false(runner.game.cutscenes.is_playing() || sees("宝箱"))
  // The game itself never moved its camera.
  assert_eq((runner.game.camera.x, runner.game.camera.zoom), (480.0, 1.0))
}

///|
test "a dialog opened on the map covers the whole screen" {
  let canvas = Canvas::new()
  canvas.through(Camera::new(x=1720.0, y=320.0, zoom=3.0), () => canvas.modal())
  let corners = canvas.corners()
  assert_true(near(corners[0], (0.0, 0.0)) && near(corners[2], (960.0, 540.0)))
}

///|
test "a box on the map hides the words under it at any zoom" {
  let canvas = Canvas::new()
  canvas.through(Camera::new(x=1700.0, y=300.0, zoom=3.0), () => {
    canvas.text(1700.0, 300.0, "地図", color=0xffffff)
    canvas.rect(1695.0, 295.0, 60.0, 30.0, 0x203040)
    canvas.text(1700.0, 300.0, "地名", color=0xffffff)
  })
  assert_eq(canvas.problems(), [])
}

///|
test "a game on one screen is told of text that leaves it, but not in a shot" {
  let problems = (camera : Camera) => {
    let canvas = Canvas::new()
    canvas.through(camera, () => canvas.text(940.0, 20.0, "残り時間"))
    canvas.problems()
  }
  let camera = Camera::new()
  assert_eq(problems(camera), ["text leaves the screen: 残り時間"])
  assert_eq(problems(camera.within(0.0, 0.0, 960.0, 540.0)).length(), 1)
  let shot = camera.framing(900.0, 30.0, zoom=2.0)
  assert_eq(problems(shot), [])
  assert_eq(problems(@cutscene.Blend::blend(camera, shot, 0.1)), [])
  // A map that happens to be at its beginning is still a map.
  assert_eq(problems(Camera::new(x=480.0, y=270.0)), [])
}
