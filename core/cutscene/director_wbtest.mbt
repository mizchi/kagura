///|
/// A view on a line, to read blends as numbers.
priv struct At {
  x : Double
}

///|
impl Blend for At with fn blend(self, other, t) {
  { x: self.x + (other.x - self.x) * t, }
}

///|
fn at(x : Double) -> (At, Double) -> At {
  (_, _) => { x, }
}

///|
/// Where the camera is when the game itself looks from 0.
fn Director::x(self : Director[At]) -> Double {
  self.view({ x: 0.0, }).x
}

///|
fn scene(id : String, back~ : Int32 = 30) -> Cutscene[At] {
  Cutscene::new(id, back~)
}

///|
fn playing(scenes : Array[Cutscene[At]]) -> Director[At] {
  let director = Director::new(skip_ticks=5, letters=1.0)
  for scene in scenes {
    director.play(scene)
  }
  director
}

///|
fn Director::run_for(self : Director[At], ticks : Int32) -> Unit {
  for _ in 0..<ticks {
    self.step()
  }
}

///|
struct World {
  log : Array[String]
  mut door : Double
  mut arrived : Bool
  director : Director[At]
}

///|
/// Every kind of step, with ends and facts that meet.
fn World::new() -> World {
  let world = { log: [], door: 0.0, arrived: false, director: playing([]), }
  let opening = scene("door", back=10)
    ..shot(at(100.0), blend=10)
    ..wait(20)
    ..during(30, t => {
      world.door = t
      if t == 1.0 {
        world.log.push("open")
      }
    })
    ..during(5, t => if t == 1.0 { world.log.push("unlocked") })
    ..cue(() => world.log.push("creak"))
    ..wait(5)
    ..fact(() => world.log.push("seen"))
    ..line("開いた", by="門番")
    ..until("the guard arrives", () => world.arrived, limit=100)
    ..line("お入り", ticks=40)
    ..fact(() => world.log.push("done"))
  world.director.play(opening)
  world
}

///|
fn World::step(self : World, tick : Int32) -> Unit {
  self.arrived = tick > 60
  self.director.step(advance=tick % 8 == 0)
}

///|
fn World::state(self : World) -> String {
  let facts = self.log.filter(what => what != "creak").join(" ")
  "\{self.door} \{facts}"
}

///|
test "a scene that was watched and one skipped at any tick end alike" {
  let world = World::new()
  let mut tick = 0
  while world.director.is_playing() {
    world.step(tick)
    tick += 1
  }
  inspect(world.state(), content="1 unlocked seen open done")
  let uneven = uneven_skips(
    () => World::new(),
    director=world => world.director,
    step=World::step,
    state=World::state,
  )
  assert_eq(uneven, [])
}

///|
test "a fact written as a cue is found" {
  let uneven = uneven_skips(
    () => {
      let gold = Ref(0)
      let gift = scene("gift", back=0)..wait(3)..cue(() => gold.val += 10)
      (gold, playing([gift]))
    },
    director=game => game.1,
    step=(game, _) => game.1.step(),
    state=game => game.0.val.to_string(),
  )
  assert_eq(uneven, [(0, "0"), (1, "0"), (2, "0"), (3, "0")])
}

///|
test "times count from the step before" {
  let ticks : Array[Int32] = []
  let now = Ref(0)
  let note = () => ticks.push(now.val)
  let timed = scene("timed", back=0)
    ..cue(note)
    ..wait(10)
    ..cue(note)
    ..wait(5)
    ..cue(note)
    ..wait(0)
    ..cue(note)
  let director = playing([timed])
  for tick in 0..<20 {
    now.val = tick
    director.step()
  }
  assert_eq(ticks, [0, 10, 15, 15])
}

///|
test "the camera leaves the game and comes back without a jump" {
  let away = scene("away", back=20)..shot(at(100.0), blend=20)..wait(30)
  let director = playing([away])
  let seen = [director.x()]
  while director.is_playing() {
    director.step()
    seen.push(director.x())
    // Drawing twice is the same as drawing once.
    assert_eq(director.x(), seen[seen.length() - 1])
  }
  assert_eq(seen.length(), 52)
  assert_true(seen.contains(100.0))
  assert_eq(seen[seen.length() - 1], 0.0)
  for i in 1..<seen.length() {
    assert_true((seen[i] - seen[i - 1]).abs() < 8.0)
  }
}

///|
test "a shot can travel, and can begin before the last one has arrived" {
  let travel = scene("travel")
    ..shot((game, t) => { x: game.x + 10.0 * t, }, over=10)
    ..wait(5)
    ..shot(at(105.0), blend=10)
    ..wait(100)
  let director = playing([travel])
  director.run_for(6)
  assert_eq(director.x(), 5.0)
  director.run_for(5)
  // Halfway between the first shot, which has gone on, and the second.
  assert_eq(director.x(), 57.5)
  director.run_for(5)
  assert_eq(director.x(), 105.0)
}

///|
test "between two scenes the game's own view does not flash" {
  for skips in [false, true] {
    let first = scene("a")..shot(at(50.0))..wait(30)
    let second = scene("b")..shot(at(80.0))..wait(30)
    let director = playing([first, second])
    let ids : Array[String] = []
    for tick in 0..<45 {
      director.step(skip=skips && tick >= 10 && tick < 15)
      let id = director.now.map_or("-", scene => scene.id)
      if ids.last() != Some(id) {
        ids.push(id)
      }
      assert_true(director.x() >= 50.0)
    }
    assert_eq(ids, ["a", "b"])
  }
}

///|
test "a scene that waits for something that never comes goes on" {
  let lost = scene("lost")..until("the boat", () => false, limit=5)
  let director = playing([lost])
  director.run_for(5)
  assert_true(director.is_playing())
  assert_eq(director.overdue(), [])
  director.run_for(1)
  assert_false(director.is_playing())
  assert_eq(director.overdue(), ["lost: the boat"])
}

///|
test "a press shows the rest of a line, and the next one turns the page" {
  let talk = scene("talk")..line("0123456789", by="A")..line("👍🏽b")
  let director = playing([talk])
  // The key that began the scene is still down.
  for _ in 0..<4 {
    director.step(advance=true)
  }
  let shown = () => {
    let line = director.line().unwrap()
    (line.by, line.visible())
  }
  assert_eq(shown(), ("A", "012"))
  director.step()
  director.step(advance=true)
  assert_eq(shown(), ("A", "0123456789"))
  director.step(advance=true)
  assert_eq(shown(), ("A", "0123456789"))
  director.step()
  director.step(advance=true)
  assert_eq(shown(), ("", ""))
  director.run_for(1)
  assert_eq(shown(), ("", "👍"))
  assert_eq(director.line().unwrap().text, "👍🏽b")
}

///|
test "skip has to be held, and begins with the scene" {
  let long = scene("long")..wait(100)
  let director = playing([long])
  for _ in 0..<20 {
    director.step(skip=true)
  }
  assert_eq(director.skipping(), 0.0)
  director.step()
  for _ in 0..<4 {
    director.step(skip=true)
  }
  assert_eq(director.skipping(), 0.8)
  director.step()
  assert_eq(director.skipping(), 0.0)
  for _ in 0..<5 {
    assert_true(director.is_playing())
    director.step(skip=true)
  }
  assert_false(director.is_playing())
}

///|
test "control is given in steps and returns when the camera has" {
  let walk = scene("walk", back=10)
    ..shot(at(9.0))
    ..wait(5)
    ..allow(Move)
    ..wait(5)
  let director = playing([walk])
  let seen : Array[(String, Int32)] = []
  for tick in 0..<30 {
    let name = director.control().name()
    if seen.last().map(last => last.0) != Some(name) {
      seen.push((name, tick))
    }
    director.step()
  }
  // The camera is back after 21 steps, and the next input is the game's.
  assert_eq(seen, [("locked", 0), ("move", 6), ("free", 22)])
}

///|
test "a scene can start another one, or end itself" {
  let director = playing([])
  let log : Array[String] = []
  let next = scene("next")..cue(() => log.push("next"))..wait(3)
  let first = scene("first")
    ..fact(() => director.play(next))
    ..during(10, t => if t == 1.0 { log.push("end") })
    ..wait(2)
    ..cue(() => director.skip())
    ..cue(() => log.push("never"))
    ..fact(() => log.push("fact"))
  director.play(first)
  director.run_for(3)
  assert_eq(log, ["end", "fact"].rev())
  director.run_for(10)
  assert_eq(log, ["fact", "end", "next"])
  assert_false(director.is_playing())
}

///|
test "the bars come in, stay between scenes and leave with the camera" {
  let first = scene("a")..shot(at(1.0))..wait(40)
  let second = scene("b")..wait(40)
  let director = playing([first, second])
  director.run_for(20)
  assert_eq(director.bars(), 1.0)
  for _ in 0..<60 {
    director.step()
    assert_eq(director.bars(), 1.0)
  }
  while director.is_playing() {
    director.step()
  }
  assert_eq(director.bars(), 0.0)
}

///|
test "the report says what plays" {
  let talk = scene("talk")
    ..wait(1)
    ..line("こんにちは")
    ..until("noon", () => false, limit=1)
  let director = playing([talk])
  director.run_for(2)
  json_inspect(director.report(), content={
    "playing": true,
    "control": "locked",
    "id": "talk",
    "step": 1,
    "steps": 3,
    "shot": 0,
    "line": "こんにちは",
    "waits": true,
  })
  director.skip()
  json_inspect(director.report(), content={
    "playing": false,
    "control": "free",
  })
}

///|
/// Play a scene, turn its pages at once, and list the moments for the storyboard:
/// the tick, the shot, where the camera is, and what is said.
fn storyboard(scene : Cutscene[At]) -> Array[String] {
  let director = playing([scene])
  let panels : Array[String] = []
  let mut last = (-1.0, -1)
  for tick = 1; director.is_playing(); tick = tick + 1 {
    let still = director.moment() is Still
    director.step(advance=still && tick % 2 == 0)
    guard director.report() is { "still": true, "shot": Number(shot, ..), .. } else {
      continue
    }
    let line = director.line().map_or("", line => line.text)
    // A shot without a line may stay still over several waits.
    let key = (shot, if line == "" { 0 } else { director.at })
    if key != last {
      last = key
      panels.push("\{tick} \{shot} \{director.x()} \{line}")
    }
  }
  panels
}

///|
test "every line, and every shot without one, has a moment for the storyboard" {
  let door = scene("door")
    ..cue(() => ())
    // Nobody speaks: once the camera has arrived.
    ..shot(at(10.0), blend=10)
    ..wait(15)
    ..wait(15)
    // The line waits until the door is open.
    ..shot(at(20.0))
    ..during(20, _ => ())
    ..line("abc")
    ..line("de")
    // It moves on before the camera is there: in the last tick.
    ..shot(at(30.0), blend=10)
    ..wait(5)
    ..shot((_, t) => { x: 40.0 + t, }, over=8)
    ..wait(20)
  debug_inspect(
    storyboard(door),
    content=(
      #|["11 1 10 ", "51 2 20 abc", "54 2 20 de", "60 3 23.52 ", "69 4 41 "]
    ),
  )
}

///|
test "a camera that is covered at once does not hold up the storyboard" {
  let door = scene("door")
    ..shot((_, t) => { x: t, }, over=120)
    ..wait(1)
    ..shot(at(20.0))
    ..line("ok")
  debug_inspect(
    storyboard(door),
    content=(
      #|["1 1 0 ", "2 2 20 ok"]
    ),
  )
}

///|
test "a shot with an until may end before all is still" {
  let director = playing([
    scene("door")
    ..shot(at(1.0), blend=3)
    ..during(8, _ => ())
    ..until("open", limit=99, () => false),
  ])
  let seen : Array[String] = []
  for _ in 0..<12 {
    director.step()
    seen.push(
      match director.report() {
        { "still": true, .. } => "still"
        { "may_end": true, .. } => "may end"
        _ => "moving"
      },
    )
  }
  debug_inspect(
    seen,
    content=(
      #|[
      #|  "moving",
      #|  "moving",
      #|  "moving",
      #|  "may end",
      #|  "may end",
      #|  "may end",
      #|  "may end",
      #|  "may end",
      #|  "still",
      #|  "still",
      #|  "still",
      #|  "still",
      #|]
    ),
  )
}

///|
test "a 3D camera is something to look through" {
  let camera = (x : Double) => {
    @camera3d.Camera3D::new_perspective(
      @math3d.Vec3::new(x, 0.0, 5.0),
      @math3d.Vec3::new(x, 0.0, 0.0),
      @math3d.Vec3::unit_y(),
      0.9,
      1.6,
      0.1,
      80.0,
    )
  }
  let director : Director[@camera3d.Camera3D] = Director::new()
  let pan : Cutscene[@camera3d.Camera3D] = Cutscene::new("pan")
    ..shot((_, _) => camera(4.0), blend=10)
    ..wait(20)
  director.play(pan)
  for _ in 0..<6 {
    director.step()
  }
  assert_eq(director.view(camera(0.0)).position.x, 2.0)
}

///|
test "the press that turns the last page is not for the game" {
  // Without a shot there is no way back to wait for.
  let director = playing([scene("talk")..line("ok", ticks=2)..line("bye")])
  director.run_for(3)
  assert_true(director.line() is Some({ text: "bye", waits: true, .. }))
  director.run_for(4)
  director.step(advance=true)
  assert_false(director.is_playing())
  assert_eq(director.control(), Locked)
  // A report does not depend on how the scene ended.
  json_inspect(director.report(), content={
    "playing": false,
    "control": "free",
  })
  director.step(advance=true)
  assert_eq(director.control(), Free)
}

///|
test "a game is told when a scene begins, and when it is skipped before its facts" {
  let told : Array[String] = []
  let director : Director[Unit] = Director::new(
    skip_ticks=2,
    begins=() => told.push("begins"),
    skipped=() => told.push("skipped"),
  )
  let next = (name : String) => {
    director.play(
      Cutscene::new("scene")
      ..cue(() => told.push("\{name} cue"))
      ..wait(5)
      ..fact(() => told.push("\{name} fact")),
    )
  }
  let since = () => {
    let list = told.copy()
    told.clear()
    list
  }
  next("a")
  for _ in 0..<10 {
    director.step()
  }
  assert_eq(since(), ["begins", "a cue", "a fact"])
  // One that waits begins in the step in which the other is skipped.
  next("b")
  next("c")
  for held in [false, true, true] {
    director.step(skip=held)
  }
  assert_eq(since(), ["begins", "b cue", "skipped", "b fact", "begins", "c cue"])
  // By the game itself. After that there is no scene to leave.
  director.skip()
  director.skip()
  assert_eq(since(), ["skipped", "c fact"])
}

///|
/// A director that writes down what is said, and knows these recordings.
fn dubbed(
  voices : Map[String, Voice],
  skip_ticks~ : Int32 = 5,
) -> (Director[At], Array[String]) {
  let heard : Array[String] = []
  let director : Director[At] = Director::new(
    skip_ticks~,
    letters=1.0,
    voices=name => voices.get(name),
    says=name => heard.push(name),
  )
  (director, heard)
}

///|
test "a timed line stays for as long as its recording takes" {
  let ticks = (voices : Map[String, Voice]) => {
    let (director, heard) = dubbed(voices)
    director.play(scene("s")..line("one two", ticks=20, voice="a")..wait(5))
    let mut ticks = 0
    while director.is_playing() {
      director.step()
      ticks += 1
    }
    (ticks, heard)
  }
  debug_inspect(ticks(Map([])), content="(26, [\"a\", \"\"])")
  let voice = (ticks : Int32) => {
    Map([("a", ({ ticks, stand_in: false, } : Voice))])
  }
  // It ends by itself, so nothing cuts it off.
  debug_inspect(ticks(voice(90)), content="(96, [\"a\"])")
  debug_inspect(ticks(voice(10)), content="(16, [\"a\"])")
  // The words need seven ticks to appear.
  debug_inspect(ticks(voice(2)), content="(14, [\"a\"])")
}

///|
test "all the words of a timed line are seen, however short its voice" {
  for letters in [0.3, 0.5, 0.7, 1.0, 3.0] {
    for length in 1..<120 {
      let director : Director[At] = Director::new(letters~, voices=_ => {
        Some({ ticks: 1, stand_in: false, })
      })
      director.play(
        scene("s")..line("a".repeat(length), ticks=1, voice="a")..wait(1),
      )
      let mut shown = 0
      while director.is_playing() {
        director.step()
        if director.line() is Some(line) {
          shown = line.visible().length()
        }
      }
      assert_eq((letters, shown), (letters, length))
    }
  }
}

///|
test "a line does not end before its voice does, also where the game runs too fast" {
  let mut left = 0
  let heard : Array[String] = []
  let director : Director[At] = Director::new(
    voices=_ => Some({ ticks: 3, stand_in: false, }),
    says=name => {
      heard.push(name)
      left = 12
    },
    speaks=() => left > 0,
  )
  let run = (advance : Bool) => {
    director.step(advance~)
    left -= 1
  }
  director.play(scene("s")..line("a", ticks=3, voice="a")..wait(5))
  let mut ticks = 0
  while director.line() is Some(_) || ticks == 0 {
    run(false)
    ticks += 1
  }
  // It has come to its end, so nothing stops it.
  assert_eq((ticks, heard), (13, ["a"]))
  while director.is_playing() {
    run(false)
  }
  // The player does not have to wait for it.
  director.play(scene("s")..line("a", voice="b")..wait(5))
  for _ in 0..<6 {
    run(false)
  }
  run(true)
  assert_true(director.line() is None)
  assert_eq(heard, ["a", "b", ""])
}

///|
test "a voice that goes on leaves time for a better picture of its line" {
  let mut left = 0
  let director : Director[At] = Director::new(
    letters=1.0,
    voices=_ => Some({ ticks: 3, stand_in: false, }),
    says=_ => left = 14,
    speaks=() => left > 0,
  )
  director.play(
    scene("s")..shot(over=10, (at, _) => at)..line("a", ticks=3, voice="a"),
  )
  let moments : Array[String] = []
  while director.is_playing() || moments.is_empty() {
    director.step()
    left -= 1
    moments.push(
      match director.moment() {
        Still => "still"
        MayEnd => "may end"
        Moving => "-"
      },
    )
  }
  // The camera has arrived in the first `still`.
  assert_eq(moments.search("may end"), Some(2))
  assert_eq(moments.search("still"), Some(10))
}

///|
test "turning the page or skipping stops the voice" {
  let voices : Map[String, Voice] = Map([("a", { ticks: 50, stand_in: false, })])
  let (director, heard) = dubbed(voices)
  director.play(scene("s")..line("one", voice="a")..line("two", voice="a"))
  director.run_for(10)
  assert_eq(heard, ["a"])
  director.step(advance=true)
  assert_eq(heard, ["a", "", "a"])
  // Read after it was heard to its end.
  director.run_for(60)
  assert_eq(heard, ["a", "", "a"])
  director.step(advance=true)
  assert_eq(heard, ["a", "", "a"])
  director.play(scene("s")..line("one", voice="a")..line("two", voice="a"))
  director.run_for(3)
  director.skip()
  assert_eq(heard, ["a", "", "a", "a", ""])
}

///|
test "a scene with recordings ends alike when it is skipped" {
  let voices : Map[String, Voice] = Map([("a", { ticks: 40, stand_in: true, })])
  let uneven = uneven_skips(
    () => {
      let log : Array[String] = []
      let (director, _) = dubbed(voices)
      director.play(
        scene("s")
        ..during(30, t => if t == 1.0 { log.push("during") })
        ..line("one", ticks=10, voice="a")
        ..fact(() => log.push("after a"))
        ..during(20, t => if t == 1.0 { log.push("again") })
        ..line("two", ticks=10, voice="b")
        ..fact(() => log.push("after b")),
      )
      (director, log)
    },
    director=game => game.0,
    step=(game, _) => game.0.step(),
    state=game => game.1.join(", "),
  )
  assert_eq(uneven, [])
}

///|
test "what is not finished is listed, and told with its line" {
  let (director, _) = dubbed(
    Map([
      ("a", { ticks: 9, stand_in: false, }),
      ("b", { ticks: 9, stand_in: true, }),
    ]),
  )
  let scene = scene("s")
    ..line("one", voice="a")
    ..line("two", voice="b", draft=true)
    ..line("three", voice="c")
    ..line("three", voice="c")
    ..line("four")
  assert_eq(director.stand_ins(scene), ["s: two", "voice b", "voice c"])
  director.play(scene)
  let told = () => {
    guard director.report() is Object(report) else { return "" }
    let pick = (key : String) => report.get(key).unwrap_or(null).stringify()
    "\{pick("line")} \{pick("stand_ins")} \{pick("speaking")}"
  }
  let lines = []
  for _ in 0..<5 {
    director.run_for(8)
    lines.push(told())
    director.run_for(4)
    lines.push(told())
    director.step(advance=true)
    director.step()
  }
  debug_inspect(
    lines,
    content=(
      #|[
      #|  "\"one\" null true",
      #|  "\"one\" null null",
      #|  "\"two\" [\"line\",\"voice b\"] null",
      #|  "\"two\" [\"line\",\"voice b\"] null",
      #|  "\"three\" [\"voice c\"] null",
      #|  "\"three\" [\"voice c\"] null",
      #|  "\"three\" [\"voice c\"] null",
      #|  "\"three\" [\"voice c\"] null",
      #|  "\"four\" null null",
      #|  "\"four\" null null",
      #|]
    ),
  )
}
