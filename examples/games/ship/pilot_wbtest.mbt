///|
/// Plays through the screen: it may only press what is drawn, so a voyage it
/// finishes is one a mouse can finish.
priv struct Pilot {
  game : ShipGame
  /// Aims, sends the crew and shares power; else only fires at the magazine.
  careful : Bool
  /// Hints seen on the way.
  hints : Array[String]
}

///|
/// Every string a state shows must be drawable, and the hint must fit its bar.
fn check_text(game : ShipGame) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(game, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  let hint = game.hint().0
  assert_true(@kit.wrap(hint, 908.0).length() <= 2)
}

///|
fn ShipGame::shows(self : ShipGame, id : String) -> Bool {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(self, canvas)
  canvas.spots().iter().any(spot => spot.id == id)
}

///|
fn ShipGame::click(self : ShipGame, id : String) -> Unit raise {
  if !self.shows(id) {
    fail("nothing to press called \{id}: \{@kit.Game::snapshot(self)}")
  }
  @kit.Game::step(self, @kit.Frame::clicking(id))
}

///|
fn ShipGame::wait(self : ShipGame, ticks : Int32) -> Unit {
  for _ in 0..<ticks {
    @kit.Game::step(self, @kit.Frame::idle())
  }
}

///|
fn Pilot::new(seed : Int32, careful~ : Bool) -> Pilot {
  { game: ShipGame::new(seed), careful, hints: [], }
}

///|
fn Pilot::target(self : Pilot, battle : @sim.Battle) -> @sim.Part {
  let foe = battle.foe
  fn working(part : @sim.Part) -> Int32 {
    match foe.room(part) {
      Some(room) => room.working()
      None => 0
    }
  }

  if !self.careful || foe.hull <= 4 {
    Magazine
  } else if working(Engine) > 0 && foe.dodge() >= 30 {
    Engine
  } else if working(Guns) > 1 {
    Guns
  } else if working(Shield) > 1 {
    Shield
  } else {
    Magazine
  }
}

///|
/// Send one free hand to the first room that needs one.
fn Pilot::send_hand(self : Pilot, battle : @sim.Battle) -> Unit raise {
  let ship = battle.ship
  for room in ship.rooms {
    let boarded = battle.raiders.iter().any(r => r.room == room.part)
    if room.calm() && !boarded {
      continue
    }
    let sent = ship.crew
      .iter()
      .filter(sailor => sailor.up() && sailor.bound_for() == room.part)
      .count()
    if sent >= (if boarded { 2 } else { 1 }) {
      continue
    }
    for i, sailor in ship.crew {
      let at = sailor.bound_for()
      let busy = !ship.room(at).calm() ||
        battle.raiders.iter().any(raider => raider.room == at)
      if sailor.up() && !busy {
        self.game.click(sailor_id(i))
        self.game.click(room_id(room.part))
        return
      }
    }
  }
  let calm = battle.raiders.length() == 0 &&
    ship.rooms.iter().all(room => room.calm())
  if calm &&
    ship.crew
    .iter()
    .any(sailor => sailor.up() && sailor.bound_for() != role_post(sailor.role)) {
    self.game.click("posts")
  }
}

///|
fn Pilot::fight(self : Pilot, battle : @sim.Battle) -> Unit raise {
  let target = self.target(battle)
  if battle.target != Some(target) {
    self.game.click(foe_id(target))
  }
  if self.careful && self.game.knows_crew() {
    self.send_hand(battle)
  }
  if self.careful && self.game.knows_power() {
    for part in @sim.powered {
      if battle.ship.power_problem(part) == "" {
        self.game.click(plus_id(part))
      }
    }
  }
  let ready = battle.ready_guns()
  if ready.length() > 0 &&
    (
      !self.careful ||
      battle.full_volley().1 == 0 ||
      battle.forecast(ready).blocked == 0
    ) {
    self.game.click("fire")
  }
  if self.careful && battle.ship.hull <= 7 && battle.escape_problem() == "" {
    self.game.click("flee")
  }
}

///|
/// One look at the screen, and what to do about it.
fn Pilot::act(self : Pilot) -> Unit raise {
  let game = self.game
  let voyage = game.voyage
  match game.screen.current() {
    Title => game.click("start")
    Teach => game.click("ready")
    Over => ()
    Play =>
      match voyage.stage {
        Fight =>
          if voyage.battle is Some(battle) && battle.outcome == Fighting {
            self.fight(battle)
          }
        Chart => {
          let ways = voyage.ways()
          let hurt = voyage.ship.hull < 18
          let wanted = ways
            .iter()
            .find_first(row => {
              match voyage.map[voyage.column + 1][row].kind {
                Inlet => hurt
                Market => hurt || voyage.coins >= 40
                Bounty(_) => !hurt && self.careful
                Rescue | Wreck => !hurt
                _ => false
              }
            })
          let row = wanted.unwrap_or(ways[0])
          game.click(way_id(row))
          game.click("sail")
        }
        Choose => {
          let page = voyage.page.unwrap()
          let last = page.deals.length() - 1
          let hurt = voyage.ship.hull < 22
          let wanted = Array::makei(page.deals.length(), i => i)
            .iter()
            .find_first(i => {
              let deal = page.deals[i]
              voyage.deal_problem(deal) == "" &&
              deal.chances
              .iter()
              .all(chance => {
                chance.gains
                .iter()
                .any(gain => {
                  match gain {
                    Hull(n) => n > 0 && hurt
                    Weapon(_) | Hand | Reactor => true
                    _ => false
                  }
                })
              })
            })
          let pick = wanted.unwrap_or(
            if voyage.deal_problem(page.deals[0]) == "" {
              0
            } else {
              last
            },
          )
          game.click(deal_id(pick))
        }
        News => game.click("depart")
        Trade => {
          let hurt = voyage.ship.hull < 24
          for i, ware in voyage.wares {
            let wanted = if ware == Planks { hurt } else { true }
            if wanted && voyage.buy_problem(ware) == "" {
              game.click(ware_id(i))
              return
            }
          }
          game.click("depart")
        }
        Arrived | Sunk => ()
      }
  }
}

///|
/// Play until the result card, looking at every screen on the way.
fn Pilot::play(self : Pilot) -> Unit raise {
  for look in 0..<4000 {
    if self.game.screen.current() is Over {
      return
    }
    if look % 3 == 0 {
      check_text(self.game)
    }
    self.hints.push(self.game.hint().0)
    self.act()
    self.game.wait(40)
  }
  fail("the voyage does not end: \{@kit.Game::snapshot(self.game)}")
}
