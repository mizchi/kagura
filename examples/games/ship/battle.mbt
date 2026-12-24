///|
/// The orders of a battle, and how it ends.

///|
fn ShipGame::step_battle(self : ShipGame, frame : @kit.Frame) -> Unit {
  guard self.voyage.battle is Some(battle) else { return }
  if battle.outcome == Fighting {
    self.act_battle(battle, frame)
    if !self.stopped() {
      for _ in 0..<(if self.fast { 2 } else { 1 }) {
        battle.step()
      }
    }
    self.react(battle)
    return
  }
  self.ended += 1
  self.react(battle)
  if self.ended == 1 {
    self.announce(battle)
  }
  self.show_wreck(battle)
  if self.ended > 100 {
    self.voyage.settle()
    self.notice.clear()
    self.fx.clear()
    if self.voyage.stage == Chart {
      self.open_chart()
    }
  }
}

///|
fn ShipGame::announce(self : ShipGame, battle : @sim.Battle) -> Unit {
  match battle.outcome {
    Won => {
      self.notice.say(foe_name(battle.foe.kind) + "に勝ちました。")
      @kit.play(Win)
      self.fx.shake(14.0)
    }
    Escaped => {
      self.notice.say(
        "逃げ切りました。品はありませんが、次の区画へ進めます。",
      )
      @kit.play(LevelUp)
    }
    _ => {
      self.notice.say("船体が尽きました。", warning=true)
      @kit.play(Lose)
      self.fx.shake(18.0)
    }
  }
}

///|
fn ShipGame::act_battle(
  self : ShipGame,
  battle : @sim.Battle,
  frame : @kit.Frame,
) -> Unit {
  if frame.cancel {
    self.hand = -1
  }
  match frame.click {
    "" => ()
    "pause" =>
      if battle.target is None {
        self.notice.say("敵の部屋を選ぶと、時間が動きます。")
      } else {
        self.paused = !self.paused
        @kit.play(Tick)
      }
    "speed" => self.fast = !self.fast
    "fire" => self.fire(battle, battle.ready_guns())
    "posts" => {
      for sailor in battle.ship.crew {
        sailor.send(role_post(sailor.role))
      }
      self.hand = -1
      @kit.play(Tick)
    }
    "flee" =>
      if self.allows(battle.escape_problem()) {
        battle.flee() |> ignore
      }
    id => self.click_part(battle, id)
  }
}

///|
fn ShipGame::click_part(
  self : ShipGame,
  battle : @sim.Battle,
  id : String,
) -> Unit {
  let ship = battle.ship
  if @kit.spot_numbers(id, "gun_") is [number] {
    if self.allows(battle.fire_problem(number - 1)) {
      self.fire(battle, [number - 1])
    }
  } else if @kit.spot_numbers(id, "sailor_") is [number] {
    self.click_sailor(ship, number - 1)
  } else if part_of(id, foe_id) is Some(part) {
    if battle.aim(part) {
      @kit.play(Tick, pitch=0.8)
    }
  } else if part_of(id, plus_id) is Some(part) {
    if self.allows(ship.power_problem(part)) {
      ship.add_power(part) |> ignore
      @kit.play(Tick, pitch=1.3)
    }
  } else if part_of(id, minus_id) is Some(part) {
    if ship.remove_power(part) {
      @kit.play(Tick, pitch=0.7)
    }
  } else if part_of(id, room_id) is Some(part) {
    self.click_room(battle, part)
  }
}

///|
fn ShipGame::click_sailor(
  self : ShipGame,
  ship : @sim.Ship,
  index : Int32,
) -> Unit {
  let sailor = ship.crew[index]
  if !sailor.up() {
    self.notice.refuse(
      "\{role_name(sailor.role)}は倒れています。あと\{seconds(sailor.down)}で起き上がります。",
    )
    return
  }
  self.hand = if self.hand == index { -1 } else { index }
  @kit.play(Tick)
}

///|
/// With someone in hand, send them here; otherwise pick up whoever is here.
fn ShipGame::click_room(
  self : ShipGame,
  battle : @sim.Battle,
  part : @sim.Part,
) -> Unit {
  if !self.knows_crew() {
    return
  }
  let crew = battle.ship.crew
  if crew.get(self.hand) is Some(sailor) {
    sailor.send(part)
    self.hand = -1
    @kit.play(Place)
    return
  }
  for i, sailor in crew {
    if sailor.at(part) {
      self.hand = i
      @kit.play(Tick)
      return
    }
  }
  self.notice.refuse("先に、送る乗員をクリックします。")
}

///|
fn ShipGame::fire(
  self : ShipGame,
  battle : @sim.Battle,
  guns : Array[Int32],
) -> Unit {
  if battle.target is None {
    self.notice.refuse(
      "先に、敵の船の部屋をクリックして狙いを決めます。",
    )
    return
  }
  if battle.fire(guns) == 0 {
    self.notice.refuse(
      if battle.full_volley().0.length() > 0 {
        "まだ装填の途中です。"
      } else if battle.ship.room(Guns).damage > 0 {
        "砲室が壊れています。直るまで撃てません。"
      } else {
        "砲に動力が入っていません。"
      },
    )
    return
  }
  // An order to fire is also an order to go on.
  self.paused = false
}

///|
fn gun_id(index : Int32) -> String {
  "gun_\{index + 1}"
}

///|
fn sailor_id(index : Int32) -> String {
  "sailor_\{index + 1}"
}

///|
fn part_key(part : @sim.Part) -> String {
  match part {
    Guns => "guns"
    Shield => "shield"
    Engine => "engine"
    Workshop => "workshop"
    Sickbay => "sickbay"
    Magazine => "magazine"
  }
}

///|
/// The room whose id of this sort was clicked, as in `part_of(id, foe_id)`.
fn part_of(id : String, name : (@sim.Part) -> String) -> @sim.Part? {
  [..@sim.our_parts, @sim.Part::Magazine]
  .iter()
  .find_first(part => name(part) == id)
}

///|
fn room_id(part : @sim.Part) -> String {
  "room_" + part_key(part)
}

///|
fn foe_id(part : @sim.Part) -> String {
  "foe_" + part_key(part)
}

///|
fn plus_id(part : @sim.Part) -> String {
  "plus_" + part_key(part)
}

///|
fn minus_id(part : @sim.Part) -> String {
  "minus_" + part_key(part)
}
