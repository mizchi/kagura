///|
/// Where a spot puts a unit, or None for anything that is not a place.
fn read_place(id : String) -> @sim.Place? {
  if read_cell(id) is Some((column, row)) {
    Some(Board(column, row))
  } else if @kit.spot_numbers(id, "bench_") is [slot] {
    Some(Bench(slot))
  } else {
    None
  }
}

///|
/// Center of a place on screen.
fn place_center(place : @sim.Place) -> (Double, Double) {
  match place {
    Board(column, row) => board.center(column, row)
    Bench(slot) => bench.center(slot, 0)
  }
}

///|
fn Autochess::held_unit(self : Autochess) -> @sim.Recruit? {
  self.campaign.unit(self.held)
}

///|
fn Autochess::put_down(self : Autochess) -> Unit {
  self.held = -1
  self.grab = ""
  self.pin = Nothing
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
    self.put_down()
  }
  if frame.pressed {
    self.grab = frame.click
    self.grab_x = frame.x
    self.grab_y = frame.y
    self.fresh = false
    self.dragging = false
  }
  self.press(frame.click)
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
/// The pointer went down on a spot, or its key was pressed.
fn Autochess::press(self : Autochess, id : String) -> Unit {
  match id {
    "" => ()
    "reroll" =>
      if self.campaign.reroll() {
        @kit.play(Tick)
      } else {
        self.notice.refuse(
          "引き直しには\{@sim.reroll_cost}金が必要です。",
        )
      }
    "slot" => self.grow()
    "advance" => self.take_advance()
    "sell" => self.sell_held()
    "fight" => {
      self.put_down()
      self.notice.clear()
      self.fx.clear()
      self.campaign.fight()
      @kit.play(Start)
    }
    _ =>
      if @kit.spot_numbers(id, "shop_") is [index] {
        self.buy(index)
      } else if self.held < 0 {
        self.pick(id)
      }
  }
}

///|
/// Take part of the next income now.
fn Autochess::take_advance(self : Autochess) -> Unit {
  let problem = self.campaign.advance_problem()
  if problem != "" {
    self.notice.refuse(problem + "。")
  } else if self.campaign.advance() {
    self.pop_gold(@sim.advance_gold)
    self.notice.say(
      "\{@sim.advance_gold}金を前借りしました。次の収入から同じ額を引きます。",
    )
    @kit.play(Coin)
  }
}

///|
/// Index of the enemy that starts on a cell.
fn Autochess::foe_at(self : Autochess, column : Int32, row : Int32) -> Int32? {
  self.campaign.enemy().posts.search_by(post => {
    post.column == column && post.row == row
  })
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
  } else if place is Board(column, row) &&
    self.foe_at(column, row) is Some(index) {
    self.pin = Foe(index)
    @kit.play(Tick)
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
  if place is Board(_, _) {
    let (x, y) = place_center(place)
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
    let (x, y) = place_center(unit.place)
    self.fx.burst(x, y, @kit.gold, count=30, speed=4.0)
    self.fx.pop(x, y - 24.0, "★\{unit.stars}", @kit.gold, size=2.0)
    self.notice.say(
      "\{kind_name(unit.kind)}が3体そろい、★\{unit.stars}になりました。体力も攻撃も上がります。",
    )
    @kit.play(LevelUp)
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
  self.pop_gold(unit.refund())
  self.campaign.sell(unit)
  self.held = -1
  @kit.play(Coin)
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
