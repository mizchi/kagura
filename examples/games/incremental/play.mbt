///|
let good_keys : String = "1234567"

///|
/// The player's part of a step.
fn Workshop::act(self : Workshop, frame : @kit.Frame) -> Unit {
  self.throw_net(frame)
  if frame.cancel {
    self.window = Menu
  }
  self.shop(frame)
  if pushed(frame, "floor") || frame.key(Char('T')) {
    self.build()
  }
  match frame.click {
    "voyage" => {
      self.window = Voyages
      @kit.play(Tick)
    }
    "dawn" => {
      self.window = Dawn
      @kit.play(Tick)
    }
    "menu" => {
      self.window = Menu
      @kit.play(Tick)
    }
    _ => ()
  }
  if frame.pressed && frame.click == "" && frame.hover == "dawn" {
    self.refuse(
      "いまの夜は、いちばん集めた夜にまだ届いていません。届くまで種は増えません。",
    )
  }
}

///|
/// A press buys one; a button or key held down keeps buying what can be paid.
fn Workshop::shop(self : Workshop, frame : @kit.Frame) -> Unit {
  for i, good in @sim.goods {
    let id = buy_id(good)
    let key = @kit.Key::Char(good_keys[i].unsafe_to_char())
    let holding = frame.down && frame.hover == id
    let repeating = holding && self.held > 22 && self.held % 7 == 0
    if pushed(frame, id) || frame.key(key) {
      self.buy(good)
    } else if (repeating || frame.repeat(key)) &&
      self.world.buy_problem(good) == "" {
      self.buy(good)
    }
  }
  self.held = if frame.down { self.held + 1 } else { 0 }
}

///|
/// A press on a button, also on one that is refused, so the reason can be told.
fn pushed(frame : @kit.Frame, id : String) -> Bool {
  frame.click == id || (frame.pressed && frame.hover == id)
}

///|
/// Pressing or holding on the sky throws the net. A press just before it is
/// wound back is remembered.
fn Workshop::throw_net(self : Workshop, frame : @kit.Frame) -> Unit {
  let world = self.world
  let over = frame.hover == "sky"
  let wants = over && (frame.down || frame.pressed || frame.is_held(Space))
  if wants {
    if world.winding == 0 || (frame.pressed && world.winding < 14) {
      self.asked = Some((frame.x - scene_x, frame.y - scene_y))
    }
  } else if frame.key(Space) && !over {
    self.refuse(
      "空の上にカーソルを置いてから Space を押します。",
    )
  }
  if world.winding == 0 && self.asked is Some((x, y)) {
    self.asked = None
    world.throw_net(x, y) |> ignore
  }
}

///|
fn Workshop::buy(self : Workshop, good : @sim.Good) -> Unit {
  let world = self.world
  if !self.known.contains(good) {
    return
  }
  let problem = world.buy_problem(good)
  if problem != "" {
    self.refuse(problem + self.shortage(good))
    return
  }
  world.buy(good) |> ignore
  let count = world.count(good)
  if good.is_machine() && count % @sim.milestone == 0 {
    self.notice.say(
      "\{good_name(good)}が\{count}\{counter(good)}になり、働きが2倍になりました。",
      ticks=200,
    )
    @kit.play(LevelUp)
  } else {
    @kit.play(Place, pitch=1.0 + (count % @sim.milestone).to_double() * 0.08)
  }
}

///|
/// How long the missing stardust takes, for a refusal.
fn Workshop::shortage(self : Workshop, good : @sim.Good) -> String {
  let world = self.world
  if world.count(good) >= good.limit() {
    ""
  } else {
    "あと \{amount(world.cost(good) - world.dust)} です。"
  }
}

///|
fn Workshop::build(self : Workshop) -> Unit {
  let problem = self.world.floor_problem()
  if problem != "" {
    self.refuse(problem)
  } else {
    self.world.build_floor() |> ignore
    self.keep()
  }
}
