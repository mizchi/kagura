///|
/// The battle screen's input, and the sound and effects of what happens in it.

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
  if battle.outcome != Escaped && self.ended % 9 == 1 && self.ended < 80 {
    let left = if battle.outcome == Won { foe_x } else { ship_x }
    let phase = (self.ended * 37 % 200).to_double()
    self.fx.burst(
      left + 20.0 + phase,
      170.0 + phase / 2.0,
      @kit.orange,
      count=16,
    )
    @kit.play(Hit, pitch=0.6)
  }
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
fn ShipGame::act_battle(
  self : ShipGame,
  battle : @sim.Battle,
  frame : @kit.Frame,
) -> Unit {
  let ship = battle.ship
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
      for sailor in ship.crew {
        sailor.send(role_post(sailor.role))
      }
      self.hand = -1
      @kit.play(Tick)
    }
    "flee" => {
      let problem = battle.escape_problem()
      if problem != "" {
        self.notice.refuse(problem)
      } else {
        battle.flee() |> ignore
      }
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
  for i in 0..<ship.guns.length() {
    if id == gun_id(i) {
      let problem = battle.fire_problem(i)
      if problem != "" {
        self.notice.refuse(problem)
      } else {
        self.fire(battle, [i])
      }
      return
    }
  }
  for i, sailor in ship.crew {
    if id == sailor_id(i) {
      if !sailor.up() {
        self.notice.refuse(
          "\{role_name(sailor.role)}は倒れています。あと\{seconds(sailor.down)}で起き上がります。",
        )
      } else {
        self.hand = if self.hand == i { -1 } else { i }
        @kit.play(Tick)
      }
      return
    }
  }
  for room in battle.foe.rooms {
    if id == foe_id(room.part) {
      battle.aim(room.part) |> ignore
      @kit.play(Tick, pitch=0.8)
      return
    }
  }
  for part in @sim.powered {
    if id == plus_id(part) {
      let problem = ship.power_problem(part)
      if problem != "" {
        self.notice.refuse(problem)
      } else {
        ship.add_power(part) |> ignore
        @kit.play(Tick, pitch=1.3)
      }
      return
    }
    if id == minus_id(part) {
      if ship.remove_power(part) {
        @kit.play(Tick, pitch=0.7)
      }
      return
    }
  }
  for part in @sim.our_parts {
    if id == room_id(part) {
      self.click_room(battle, part)
      return
    }
  }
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
  if self.hand >= 0 && self.hand < crew.length() {
    crew[self.hand].send(part)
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

///|
/// Turn what happened in the rules into sound and effects.
fn ShipGame::react(self : ShipGame, battle : @sim.Battle) -> Unit {
  let mut shot = false
  for event in battle.events {
    match event {
      Launched(ours, shell) => {
        if !shot {
          shot = true
          @kit.play(
            if shell == Wave {
              Place
            } else {
              Shoot
            },
            pitch=if ours { 0.7 } else { 0.5 },
          )
        }
        let (x, y) = muzzle(ours)
        self.fx.burst(x, y, shell_color(shell), count=5, speed=1.6)
      }
      Blocked(ours) => {
        let (x, y) = shield_line(ours)
        let side = if ours { 1 } else { 0 }
        self.fx.burst(x, y, @kit.sky, count=12, speed=2.6)
        // One label for a volley, or the words pile up.
        if self.ripples[side] == 0 {
          self.fx.pop(x, y - 34.0, "盾で止めた", @kit.sky)
        }
        self.ripples[side] = 16
        @kit.play(Place, pitch=1.6)
      }
      Dodged(ours, part) => {
        let (x, y) = if ours { foe_center(part) } else { room_center(part) }
        self.fx.burst(x, 296.0, 0xbfe6ff, count=10, speed=3.0)
        self.label(x, y - 20.0, "はずれ", @kit.dim)
      }
      Struck(ours, part, shell) => self.show_hit(ours, part, shell)
      Worn(part, hull) => {
        let (x, y) = room_center(part)
        self.fx.burst(x, y, @kit.orange, count=6)
        self.label(
          x,
          y - 10.0,
          if hull {
            "船体 -1"
          } else {
            "部屋が壊れた"
          },
          @kit.bad,
        )
        @kit.play(Hurt, pitch=1.4)
      }
      Mended(part) => self.cheer(part, "直った")
      Doused(part) => self.cheer(part, "消えた")
      Patched(part) => self.cheer(part, "ふさいだ")
      Boarded(part) => {
        self.notice.say(
          "\{part_name(part)}に敵が2人乗りこみました。乗員を2人以上送ってください。",
          warning=true,
        )
        self.fx.shake(6.0)
        @kit.play(Hurt)
      }
      Repelled(part) => self.cheer(part, "追い払った")
      Fallen(role) => {
        self.notice.say(
          "\{role_name(role)}が倒れました。20秒で起き上がります。",
          warning=true,
        )
        @kit.play(Lose, pitch=1.4)
      }
      Aimed(_) => @kit.play(Tick, pitch=0.6)
      Desperate => {
        self.notice.say(
          "大船が小舟を下ろしはじめました。敵が乗りこんできます。",
          warning=true,
        )
        @kit.play(Start, pitch=0.7)
      }
    }
  }
  battle.events.clear()
}

///|
/// Shells of a volley land close together, so each label starts below the last
/// one, which is already rising.
fn ShipGame::label(
  self : ShipGame,
  x : Double,
  y : Double,
  text : String,
  color : Int32,
) -> Unit {
  let slot = (self.labels % 3).to_double()
  self.fx.pop(x, y + slot * 18.0, text, color)
  self.labels += 1
  self.label_ticks = 24
}

///|
fn ShipGame::cheer(self : ShipGame, part : @sim.Part, text : String) -> Unit {
  let (x, y) = room_center(part)
  self.label(x, y - 10.0, text, @kit.good)
  @kit.play(Coin, pitch=0.8)
}

///|
fn ShipGame::show_hit(
  self : ShipGame,
  ours : Bool,
  part : @sim.Part,
  shell : @sim.Shell,
) -> Unit {
  let (x, y) = if ours { foe_center(part) } else { room_center(part) }
  let color = shell_color(shell)
  let from = match shell {
    Torpedo => (shield_line(ours).0, 306.0)
    Boat => (shield_line(ours).0, 280.0)
    _ => shield_line(ours)
  }
  self.streaks.push({ from, to: (x, y), color, age: 0, })
  if shell == Wave {
    self.ripples[1] = 24
    self.fx.burst(from.0, from.1, @kit.sky, count=24, speed=4.0)
    self.fx.pop(from.0, from.1 - 34.0, "盾をはがした", @kit.sky)
    @kit.play(Hit, pitch=1.6)
    return
  }
  if shell == Boat {
    return
  }
  let damage = shell.damage() + (if ours && part == Magazine { 1 } else { 0 })
  self.fx.burst(x, y, color, count=14, speed=3.4)
  self.fx.burst(x, y, 0x8a6a4a, count=6)
  self.label(
    x,
    y - 16.0,
    "船体 -\{damage}",
    if ours {
      @kit.gold
    } else {
      @kit.bad
    },
  )
  self.fx.shake(if ours { 4.0 } else { 9.0 })
  @kit.play(if ours { Hit } else { Hurt })
}
