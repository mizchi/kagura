///|
/// Everything the player does before a battle: hiring, placing and equipping.
fn Twentyfold::step_prepare(self : Twentyfold, frame : @kit.Frame) -> Unit {
  guard self.run is Some(run) else { return }
  if frame.cancel {
    self.put_down()
    self.pin = Nobody
  }
  if frame.pressed {
    self.grab = frame.click
    self.grab_x = frame.x
    self.grab_y = frame.y
    self.fresh = false
    self.dragging = false
  }
  self.press(run, frame.click)
  if self.screen.current() != Prepare {
    return
  }
  if self.grab != "" &&
    (frame.x - self.grab_x).abs() + (frame.y - self.grab_y).abs() > 8.0 {
    self.dragging = true
  }
  if frame.released && self.grab != "" {
    self.release(run, frame.drop)
    self.grab = ""
    self.dragging = false
  }
}

///|
/// The run changed in a way worth keeping.
fn Twentyfold::settle(self : Twentyfold, run : @sim.Run) -> Unit {
  self.celebrate(run)
  @kit.save(run_key, run.save())
}

///|
/// The pointer went down on a spot, or its key was pressed.
fn Twentyfold::press(self : Twentyfold, run : @sim.Run, id : String) -> Unit {
  match id {
    "" => ()
    "turn_bag" => {
      let pages = (run.bag.length() + bag_page - 1) / bag_page
      self.bag_shown = if self.bag_shown + 1 < pages {
        self.bag_shown + 1
      } else {
        0
      }
      @kit.play(Tick)
    }
    "reroll" =>
      if run.reroll() {
        @kit.play(Tick)
        self.settle(run)
      } else {
        self.notice.refuse(
          "引き直しには\{@sim.reroll_price}金が必要です。",
        )
      }
    "learn" =>
      if run.learn() {
        @kit.play(Place)
        self.settle(run)
      } else {
        self.notice.refuse(
          "稽古には\{@sim.lesson_price}金が必要です。",
        )
      }
    "hold" => {
      run.hold()
      @kit.play(Tick)
      self.settle(run)
    }
    "sell" => if self.held is Hero(id) { self.sell(run, id) }
    "fight" => self.begin(run)
    _ =>
      if @kit.spot_numbers(id, "shop_") is [slot] {
        self.hire(run, slot)
      } else if @kit.spot_numbers(id, "worn_") is [slot] &&
        self.pin is Hero(hero) {
        if run.unequip(hero, slot) {
          @kit.play(Tick)
          self.settle(run)
        }
      } else if self.held is Nothing {
        self.pick(run, id)
      }
  }
}

///|
fn Twentyfold::hire(self : Twentyfold, run : @sim.Run, slot : Int32) -> Unit {
  let kind = if slot < run.shop.length() { run.shop[slot] } else { -1 }
  if kind < 0 {
    return
  }
  let name = @sim.roster[kind].name
  if run.buy(slot) {
    @kit.play(Coin)
    self.settle(run)
  } else if run.gold < @sim.roster[kind].tier {
    self.notice.refuse(
      "\{name}を雇うには\{@sim.roster[kind].tier}金が必要です。",
    )
  } else {
    self.notice.refuse(
      "控えがいっぱいです。だれかを売るか、盤に出してください。",
    )
  }
}

///|
fn Twentyfold::sell(self : Twentyfold, run : @sim.Run, id : Int32) -> Unit {
  guard run.hero(id) is Some(hero) else { return }
  let price = @sim.worth(hero.kind, hero.stars)
  if run.sell(id) {
    self.put_down()
    self.pin = Nobody
    self.notice.say(
      "\{@sim.roster[hero.kind].name}と別れ、\{price}金を受け取りました。",
    )
    @kit.play(Coin)
    self.settle(run)
  }
}

///|
/// The hero on a spot of the board or the bench.
fn hero_at(run : @sim.Run, id : String) -> @sim.Hero? {
  if @kit.spot_numbers(id, "cell_") is [cell] {
    run.on_cell(cell)
  } else if @kit.spot_numbers(id, "seat_") is [seat] {
    run.on_seat(seat)
  } else {
    None
  }
}

///|
/// Index of the foe that waits on a cell.
fn foe_at(run : @sim.Run, cell : Int32) -> Int32? {
  guard run.stage is Prepare(foes) else { return None }
  foes.posts.search_by(post => post.cell == cell)
}

///|
/// Pick up what lies on a spot, or read about it.
fn Twentyfold::pick(self : Twentyfold, run : @sim.Run, id : String) -> Unit {
  if hero_at(run, id) is Some(hero) {
    self.held = Hero(hero.id)
    self.pin = Hero(hero.id)
    self.fresh = true
    self.notice.clear()
    @kit.play(Tick)
  } else if @kit.spot_numbers(id, "bag_") is [index] && index < run.bag.length() {
    self.held = Loot(index)
    self.fresh = true
    self.notice.clear()
    @kit.play(Tick)
  } else if @kit.spot_numbers(id, "cell_") is [cell] {
    self.pin = match foe_at(run, cell) {
      Some(index) => Foe(index)
      None => Nobody
    }
  }
}

///|
/// The pointer came up. On the spot it went down on this is a click: the thing
/// stays in hand after the first and is put there after the second. Elsewhere
/// it is a drag.
fn Twentyfold::release(
  self : Twentyfold,
  run : @sim.Run,
  drop : String,
) -> Unit {
  if self.held is Nothing || (self.fresh && !self.dragging) {
    return
  }
  let dragged = self.dragging && self.fresh
  if drop == self.grab && dragged {
    return
  }
  let done = match self.held {
    Nothing => true
    Hero(id) => self.place(run, id, drop)
    Loot(index) => self.hand_over(run, index, drop)
  }
  if done || dragged {
    self.put_down()
  }
}

///|
/// Put the hero in hand on a spot. False when it stays in hand.
fn Twentyfold::place(
  self : Twentyfold,
  run : @sim.Run,
  id : Int32,
  drop : String,
) -> Bool {
  if drop == "sell" {
    self.sell(run, id)
    return true
  }
  if @kit.spot_numbers(drop, "cell_") is [cell] {
    if @sim.place_of(cell).0 >= @sim.half {
      self.notice.refuse(
        "英雄を置けるのは、盤の左半分だけです。",
      )
      return false
    }
    if run.hero(id) is Some(hero) && hero.cell == cell {
      return true
    }
    if run.station(id, cell) {
      @kit.play(Place)
      self.settle(run)
      return true
    }
    self.notice.refuse(
      "盤に出せるのは\{run.limit()}人までです。だれかと入れ替えるか、稽古で隊の格を上げます。",
    )
    return false
  }
  if @kit.spot_numbers(drop, "seat_") is [seat] {
    if run.seat(id, seat) {
      @kit.play(Place)
      self.settle(run)
    }
    return true
  }
  drop == ""
}

///|
/// Give what was taken from the bag to the hero on a spot. False when it stays
/// in hand.
fn Twentyfold::hand_over(
  self : Twentyfold,
  run : @sim.Run,
  index : Int32,
  drop : String,
) -> Bool {
  guard hero_at(run, drop) is Some(hero) else {
    return !drop.has_prefix("cell_") && !drop.has_prefix("seat_")
  }
  if run.equip(hero.id, index) {
    self.pin = Hero(hero.id)
    @kit.play(Place)
    self.settle(run)
    return true
  }
  self.notice.refuse(
    "\{@sim.roster[hero.kind].name}はもう\{@sim.attunement}つ持っています。",
  )
  false
}

///|
fn Twentyfold::begin(self : Twentyfold, run : @sim.Run) -> Unit {
  guard run.begin() is Some(battle) else {
    self.notice.refuse(
      "戦える英雄がいません。酒場で雇いましょう。",
    )
    return
  }
  self.put_down()
  self.pin = Nobody
  self.notice.clear()
  self.fx.clear()
  self.streaks.clear()
  self.log.clear()
  self.battle = Some(battle)
  self.ended = 0
  self.since = 0
  self.screen.show(Fight)
  @kit.play(Start)
}

///|
/// The one thing worth telling the player before a battle.
fn Twentyfold::hint(self : Twentyfold, run : @sim.Run) -> String {
  match self.held {
    Hero(_) =>
      return "置くマスか控えの席を選びます。酒場の札の上に放すと売れます。"
    Loot(_) => return "渡す英雄を選びます。"
    Nothing => ()
  }
  let fielded = run.fielded().length()
  let waiting = run.party.length() - fielded
  let room = run.limit() - fielded
  if room > 0 && waiting > 0 {
    return "盤にあと\{room}人出せます。控えの英雄を左半分のマスに置きます。"
  }
  for slot, kind in run.shop {
    if kind >= 0 && run.copies(kind, 1) == 2 && run.can_buy(slot) {
      return "\{@sim.roster[kind].name}をもう1人雇うと3人そろい、★2になります。"
    }
  }
  if room > 0 &&
    run.shop.iter().any(kind => kind >= 0 && @sim.roster[kind].tier <= run.gold) {
    return "盤にあと\{room}人出せます。下の酒場で英雄を雇います。"
  }
  if !run.bag.is_empty() &&
    run.fielded().iter().any(hero => hero.items.length() < @sim.attunement) {
    return "荷物のルーンや品を英雄に渡せます。クリックしてから英雄を選びます。"
  }
  if run.stage is Prepare(foes) {
    "\{foes.name}: \{foes.words}"
  } else {
    ""
  }
}
