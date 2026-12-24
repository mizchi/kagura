///|
/// Where a spot puts a unit, or None for anything that is not a place.
fn read_place(id : String) -> @sim.Place? {
  if read_cell(id) is Some((column, row)) {
    Some(Board(column, row))
  } else if read_index(id, "bench_") is Some(index) {
    Some(Bench(index))
  } else {
    None
  }
}

///|
fn Autochess::held_unit(self : Autochess) -> @sim.Recruit? {
  self.campaign.units.iter().find_first(unit => unit.id == self.held)
}

///|
fn Autochess::prepare(self : Autochess, frame : @kit.Frame) -> Unit {
  if self.news is Some(_) {
    if frame.click == "news" || frame.cancel {
      self.news = None
      @kit.play(Tick)
    }
    return
  }
  if frame.cancel {
    self.held = -1
    self.grab = ""
    self.pin = Nothing
  }
  let campaign = self.campaign
  if frame.pressed {
    self.grab = frame.click
    self.grab_x = frame.x
    self.grab_y = frame.y
    self.fresh = false
    self.dragging = false
  }
  match frame.click {
    "" => ()
    "reroll" =>
      if campaign.reroll() {
        @kit.play(Tick)
      } else {
        self.notice.refuse(
          "引き直しには\{@sim.reroll_cost}金が必要です。",
        )
      }
    "slot" => self.grow()
    "advance" => {
      let problem = campaign.advance_problem()
      if problem != "" {
        self.notice.refuse(problem + "。")
      } else if campaign.advance() {
        self.fx.pop(212.0, 32.0, "+\{@sim.advance_gold}金", @kit.gold)
        self.notice.say(
          "\{@sim.advance_gold}金を前借りしました。次の収入から同じ額を引きます。",
        )
        @kit.play(Coin)
      }
    }
    "sell" => self.sell_held()
    "fight" => {
      self.held = -1
      self.grab = ""
      self.pin = Nothing
      self.notice.clear()
      self.fx.clear()
      campaign.fight()
      @kit.play(Start)
    }
    id =>
      if read_index(id, "shop_") is Some(index) {
        self.buy(index)
      } else if self.held < 0 {
        self.pick(id)
      }
  }
  if self.grab != "" &&
    (frame.x - self.grab_x).abs() + (frame.y - self.grab_y).abs() > 8.0 {
    self.dragging = true
  }
  if frame.released && self.grab != "" {
    self.release(frame.drop)
    self.grab = ""
    self.dragging = false
  }
}

///|
/// Pick up the unit on a spot, or read about the enemy there.
fn Autochess::pick(self : Autochess, id : String) -> Unit {
  guard read_place(id) is Some(place) else { return }
  self.pin = Nothing
  if self.campaign.at(place) is Some(unit) {
    self.held = unit.id
    self.fresh = true
    self.notice.clear()
    @kit.play(Tick)
  } else if place is Board(column, row) && column >= @sim.half {
    for i, post in self.campaign.enemy().posts {
      if post.column == column && post.row == row {
        self.pin = Foe(i)
        @kit.play(Tick)
      }
    }
  }
}

///|
/// The pointer came up. On the spot it went down on this is a click: put the
/// held unit there. Elsewhere it is a drag of whatever was pressed.
fn Autochess::release(self : Autochess, drop : String) -> Unit {
  let from = self.grab
  if from.has_prefix("shop_") {
    // Bought on the press; released over a cell, it goes straight there.
    if drop != from && self.held >= 0 {
      self.put(drop)
    }
    return
  }
  guard read_place(from) is Some(place) else { return }
  if drop != from {
    if self.campaign.at(place) is Some(unit) {
      self.held = unit.id
      self.put(drop)
      self.held = -1
    }
    return
  }
  if self.fresh {
    return
  }
  if self.held_unit() is Some(unit) {
    if unit.place == place {
      self.held = -1
      @kit.play(Tick)
    } else {
      self.put(drop)
    }
  }
}

///|
/// Put the held unit on a spot.
fn Autochess::put(self : Autochess, id : String) -> Unit {
  guard self.held_unit() is Some(unit) else { return }
  if id == "sell" {
    self.sell_held()
    return
  }
  guard read_place(id) is Some(place) else { return }
  if unit.place == place {
    return
  }
  let problem = self.campaign.move_problem(unit, place)
  if problem != "" {
    self.notice.refuse(problem + "。")
    return
  }
  self.campaign.move_unit(unit, place) |> ignore
  self.held = -1
  @kit.play(Place)
  if place is Board(column, row) {
    let (x, y) = to_screen((column.to_double(), row.to_double()))
    self.fx.burst(x, y + 12.0, kind_color(unit.kind), count=6)
  }
}

///|
fn Autochess::buy(self : Autochess, index : Int32) -> Unit {
  let campaign = self.campaign
  let problem = campaign.buy_problem(index)
  if problem != "" {
    self.notice.refuse(problem + "。")
    return
  }
  self.pin = Nothing
  guard campaign.buy(index) is Some(unit) else { return }
  @kit.play(Place)
  if unit.stars > 1 {
    let (x, y) = match unit.place {
      Board(column, row) => to_screen((column.to_double(), row.to_double()))
      Bench(slot) => bench_center(slot)
    }
    self.fx.burst(x, y, @kit.gold, count=30, speed=4.0)
    self.fx.pop(x, y - 24.0, "★\{unit.stars}", @kit.gold, size=2.0)
    self.notice.say(
      "\{kind_name(unit.kind)}が3体そろい、★\{unit.stars}になりました。体力も攻撃も上がります。",
    )
    @kit.play(LevelUp)
    self.held = -1
  }
  // With room on the board the new unit is ready to be placed.
  self.held = if unit.place is Bench(_) &&
    campaign.fielded().length() < campaign.slots {
    unit.id
  } else {
    -1
  }
}

///|
fn Autochess::grow(self : Autochess) -> Unit {
  let campaign = self.campaign
  guard campaign.slot_cost() is Some(cost) else { return }
  if campaign.add_slot() {
    let waiting = campaign.units.length() > campaign.fielded().length()
    self.notice.say(
      "並べられる兵が\{campaign.slots}体になりました。" +
      (if waiting {
        "控えの兵を盤に置きます。"
      } else {
        "店で兵を買い足します。"
      }),
    )
    @kit.play(LevelUp)
  } else {
    self.notice.refuse("枠を増やすには\{cost}金が必要です。")
  }
}

///|
fn Autochess::sell_held(self : Autochess) -> Unit {
  guard self.held_unit() is Some(unit) else { return }
  self.fx.pop(212.0, 32.0, "+\{unit.refund()}金", @kit.gold)
  self.campaign.sell(unit)
  self.held = -1
  @kit.play(Coin)
}

///|
fn bench_center(slot : Int32) -> (Double, Double) {
  (bench_x + (slot.to_double() + 0.5) * bench_cell, bench_y + bench_cell / 2.0)
}

///|
/// Bond counts if the held unit went to the spot under the pointer, or None
/// when the pointer is not over a place it can go.
fn Autochess::bonds_after(self : Autochess) -> Array[Int32]? {
  guard self.held_unit() is Some(unit) &&
    read_place(self.hover) is Some(place) &&
    unit.place != place &&
    self.campaign.move_problem(unit, place) == "" else {
    return None
  }
  let other = self.campaign.at(place)
  let kinds : Array[@sim.Kind] = []
  for piece in self.campaign.units {
    let then = if piece.id == unit.id {
      place
    } else if other is Some(other) && other.id == piece.id {
      unit.place
    } else {
      piece.place
    }
    if then is Board(_, _) {
      kinds.push(piece.kind)
    }
  }
  Some(@sim.count_bonds(kinds))
}
