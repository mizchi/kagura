///|
/// What happened in the rules, as sound and effects.

///|
/// A streak from the shield line to the room a shell got through to.
priv struct Streak {
  from : (Double, Double)
  to : (Double, Double)
  color : Int32
}

///|
fn ShipGame::react(self : ShipGame, battle : @sim.Battle) -> Unit {
  let mut shot = false
  for event in battle.events {
    match event {
      Launched(ours, shell) => {
        // One sound for a volley.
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
      Blocked(ours) => self.show_block(ours)
      Dodged(ours, part) => {
        let (x, y) = struck_center(ours, part)
        self.fx.burst(x, 296.0, spray, count=10, speed=3.0)
        self.label(x, y - 20.0, "はずれ", @kit.dim)
      }
      Struck(ours, part, shell) => self.show_hit(ours, part, shell)
      Worn(part, hull) => {
        let (x, y) = room_center(part)
        self.fx.burst(x, y, @kit.orange, count=6)
        let text = if hull { "船体 -1" } else { "部屋が壊れた" }
        self.label(x, y - 10.0, text, @kit.bad)
        @kit.play(Hurt, pitch=1.4)
      }
      Mended(part) => self.cheer(part, "直った")
      Doused(part) => self.cheer(part, "消えた")
      Patched(part) => self.cheer(part, "ふさいだ")
      Repelled(part) => self.cheer(part, "追い払った")
      Boarded(part) => {
        self.warn(
          "\{part_name(part)}に敵が2人乗りこみました。乗員を2人以上送ってください。",
          Hurt,
        )
        self.fx.shake(6.0)
      }
      Fallen(role) =>
        self.warn(
          "\{role_name(role)}が倒れました。20秒で起き上がります。",
          Lose,
          pitch=1.4,
        )
      Aimed(_) => @kit.play(Tick, pitch=0.6)
      Desperate =>
        self.warn(
          "大船が小舟を下ろしはじめました。敵が乗りこんできます。",
          Start,
          pitch=0.7,
        )
    }
  }
  battle.events.clear()
}

///|
fn ShipGame::warn(
  self : ShipGame,
  text : String,
  sound : @kit.Sound,
  pitch~ : Double = 1.0,
) -> Unit {
  self.notice.say(text, warning=true)
  @kit.play(sound, pitch~)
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
fn ShipGame::show_block(self : ShipGame, ours : Bool) -> Unit {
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

///|
/// The room a shell of ours was aimed at, or one of theirs.
fn struck_center(ours : Bool, part : @sim.Part) -> (Double, Double) {
  if ours {
    foe_center(part)
  } else {
    room_center(part)
  }
}

///|
fn ShipGame::show_hit(
  self : ShipGame,
  ours : Bool,
  part : @sim.Part,
  shell : @sim.Shell,
) -> Unit {
  let (x, y) = struck_center(ours, part)
  let color = shell_color(shell)
  let from = match shell {
    Torpedo => (shield_line(ours).0, 306.0)
    Boat => (shield_line(ours).0, 280.0)
    _ => shield_line(ours)
  }
  self.streaks.add({ from, to: (x, y), color, })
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

///|
/// Explosions along the ship that lost.
fn ShipGame::show_wreck(self : ShipGame, battle : @sim.Battle) -> Unit {
  if battle.outcome == Escaped || self.ended % 9 != 1 || self.ended >= 80 {
    return
  }
  let left = if battle.outcome == Won { foe_x } else { ship_x }
  let along = (self.ended * 37 % 200).to_double()
  self.fx.burst(left + 20.0 + along, 170.0 + along / 2.0, @kit.orange, count=16)
  @kit.play(Hit, pitch=0.6)
}
