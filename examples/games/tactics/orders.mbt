///|
/// The player's part of a step.
fn Tactics::act(self : Tactics, frame : @kit.Frame) -> Unit {
  if frame.cancel {
    self.back_out()
    return
  }
  let cell = if frame.click == "" && self.cursor >= 0 && frame.key(Enter) {
    self.cursor
  } else {
    cell_of(frame.click)
  }
  if cell >= 0 {
    self.leaving = false
    self.click_cell(cell)
    return
  }
  match frame.click {
    "" => ()
    "end" => self.leave()
    "next_unit" => self.next_unit()
    "cancel" => self.back_out()
    "attack" =>
      if self.focus is Placed(_, _, _, Some(target)) {
        self.order(Attack(target))
      }
    "capture" => self.order(Capture)
    "wait" => self.order(Wait)
    id =>
      for kind in @sim.unit_kinds {
        if id == build_id(kind) {
          self.build(kind)
        }
      }
  }
}

///|
/// End the turn, asking once more while somebody could still move.
fn Tactics::leave(self : Tactics) -> Unit {
  if self.focus is Placed(_, _, _, _) {
    self.notice.refuse(undecided)
    return
  }
  let left = self.ready().length()
  if left > 0 && !self.leaving {
    self.leaving = true
    self.notice.say(
      "まだ動ける部隊が\{left}体います。このまま終わるなら、もう一度「ターン終了」を押してください。",
    )
    @kit.play(Tick)
    return
  }
  self.leaving = false
  self.notice.clear()
  self.focus = Nothing
  self.log.clear()
  self.world.end_turn()
  @kit.play(Place)
}

///|
/// The player's units that have not acted.
fn Tactics::ready(self : Tactics) -> Array[@sim.Troop] {
  self.world.army(Blue).filter(unit => !unit.done)
}

///|
fn Tactics::next_unit(self : Tactics) -> Unit {
  if self.focus is Placed(_, _, _, _) {
    self.notice.refuse(undecided)
    return
  }
  let ready = self.ready()
  guard ready.length() > 0 else { return }
  let next = match self.focus {
    Picked(unit, _) =>
      ready.search_by(other => other.id == unit.id).map_or(0, i => i + 1)
    _ => 0
  }
  self.pick(ready[next % ready.length()])
}

///|
fn Tactics::pick(self : Tactics, unit : @sim.Troop) -> Unit {
  self.focus = Picked(unit, self.world.reach(unit))
  self.leaving = false
  @kit.play(Tick)
}

///|
/// Undo the tried move, or drop whatever is selected.
fn Tactics::back_out(self : Tactics) -> Unit {
  self.leaving = false
  match self.focus {
    Placed(unit, reach, _, _) => {
      self.reel.put_back(unit)
      self.focus = Picked(unit, reach)
    }
    _ => self.focus = Nothing
  }
}

///|
/// Try standing on `cell`: the unit walks there on screen only.
fn Tactics::place(
  self : Tactics,
  unit : @sim.Troop,
  reach : @sim.Reach,
  cell : Int32,
  target : @sim.Troop?,
) -> Unit {
  self.reel.put_back(unit)
  if cell != unit.cell {
    self.reel.try_walk(unit, reach.path(cell))
  }
  let target = match target {
    None => self.world.targets(unit, cell).get(0)
    given => given
  }
  self.focus = Placed(unit, reach, cell, target)
  @kit.play(Place)
}

///|
fn Tactics::click_cell(self : Tactics, cell : Int32) -> Unit {
  let there = self.world.unit_at(cell)
  match (self.focus, there) {
    (Placed(unit, reach, at, target), Some(foe)) if foe.side == Red =>
      self.choose_target(unit, reach, at, target, foe)
    (Placed(unit, reach, at, target), _) =>
      if cell == at {
        self.settle_here(unit, at, target)
      } else if reach.can_stop(cell) {
        self.place(unit, reach, cell, None)
      } else {
        self.notice.refuse(undecided)
      }
    (Picked(unit, reach), Some(foe)) if foe.side == Red =>
      self.go_for(unit, reach, foe)
    (Picked(unit, _), Some(other)) if other.id != unit.id && !other.done =>
      self.pick(other)
    (Picked(unit, reach), _) =>
      if reach.can_stop(cell) {
        self.place(unit, reach, cell, None)
      } else {
        self.notice.refuse(
          "そこへは動けません。水色のマスを選ぶか、「取り消す」を押してください。",
        )
      }
    _ => self.look_at(cell, there)
  }
}

///|
/// An enemy was clicked with an order open: aim at it, or strike the one
/// already aimed at.
fn Tactics::choose_target(
  self : Tactics,
  unit : @sim.Troop,
  reach : @sim.Reach,
  at : Int32,
  target : @sim.Troop?,
  foe : @sim.Troop,
) -> Unit {
  if !self.world.can_strike(unit, at, foe) {
    self.notice.refuse(
      "ここからは、その敵に届きません。「取り消す」で動きなおせます。",
    )
  } else if target is Some(chosen) && chosen.id == foe.id {
    self.order(Attack(foe))
  } else {
    self.focus = Placed(unit, reach, at, Some(foe))
    @kit.play(Tick)
  }
}

///|
/// The tried destination was clicked again: wait there when nothing else can be
/// done.
fn Tactics::settle_here(
  self : Tactics,
  unit : @sim.Troop,
  at : Int32,
  target : @sim.Troop?,
) -> Unit {
  if target is None && !self.world.can_capture(unit, at) {
    self.order(Wait)
  } else {
    self.notice.say(
      "右の「攻撃」「占領」「待機」から、行動を選んでください。",
    )
  }
}

///|
/// An enemy was clicked with a unit in hand: walk up to it, or show how far it
/// can strike when it is out of reach.
fn Tactics::go_for(
  self : Tactics,
  unit : @sim.Troop,
  reach : @sim.Reach,
  foe : @sim.Troop,
) -> Unit {
  if self.approach(unit, reach, foe) is Some(from) {
    self.place(unit, reach, from, Some(foe))
    return
  }
  self.focus = Foe(foe)
  self.notice.say(
    if unit.kind == Cannon {
      "この砲からは届きません。砲が撃てるのは、2〜3マス先だけです。"
    } else {
      "その敵には、この番では届きません。代わりに、敵の届く範囲を赤で出しました。"
    },
  )
  @kit.play(Deny)
}

///|
fn Tactics::look_at(self : Tactics, cell : Int32, there : @sim.Troop?) -> Unit {
  let world = self.world
  match there {
    Some(unit) if unit.side == Red => {
      self.focus = Foe(unit)
      @kit.play(Tick)
    }
    Some(unit) if !unit.done => self.pick(unit)
    Some(_) => {
      self.focus = Ground(cell)
      self.notice.refuse(
        "この部隊は行動ずみです。次の番に、また動けます。",
      )
    }
    None => {
      self.focus = if world.terrain[cell] == Factory &&
        world.owners[cell] == Some(@sim.Side::Blue) &&
        world.stage.market.length() > 0 {
        Shop(cell)
      } else {
        Ground(cell)
      }
      @kit.play(Tick)
    }
  }
}

///|
/// Best cell to strike this enemy from: most cover, then the shortest walk.
fn Tactics::approach(
  self : Tactics,
  unit : @sim.Troop,
  reach : @sim.Reach,
  target : @sim.Troop,
) -> Int32? {
  let world = self.world
  let mut best : Int32? = None
  let mut top = -1000
  for cell in reach.cells {
    if world.can_strike(unit, cell, target) {
      let score = world.cover(cell) * 20 - reach.walk.cost[cell]
      if score > top {
        top = score
        best = Some(cell)
      }
    }
  }
  best
}

///|
fn Tactics::order(self : Tactics, order : @sim.Order) -> Unit {
  guard self.focus is Placed(unit, _, cell, _) else { return }
  if self.world.act(unit, cell, order) {
    self.focus = Nothing
    self.notice.clear()
    if order is Wait {
      @kit.play(Tick)
    }
  } else {
    self.notice.refuse("ここでは、その行動はできません。")
  }
}

///|
fn Tactics::build(self : Tactics, kind : @sim.UnitKind) -> Unit {
  guard self.focus is Shop(cell) else { return }
  let problem = self.world.build_problem(kind, cell)
  if problem != "" {
    self.notice.refuse(problem)
  } else if self.world.build(kind, cell) {
    self.focus = Nothing
    self.notice.say(
      "\{unit_name(kind)}を作りました。動けるのは次の番からです。",
    )
  }
}
