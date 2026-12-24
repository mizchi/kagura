///|
/// One clicked cell waiting its turn.
priv struct Errand {
  x : Int32
  y : Int32
  hand : @sim.Hand
  /// It was queued for this job; if the job is gone by then, skip the walk.
  job : @sim.Job?
}

///|
fn Farm::click_board(self : Farm, x : Double, y : Double) -> Unit {
  let (cx, cy) = board.cell_at(x, y)
  self.click_cell(cx, cy)
}

///|
/// Queue the clicked cell's job, or walk there when it has none.
fn Farm::click_cell(self : Farm, x : Int32, y : Int32) -> Unit {
  let world = self.world
  if self.homing {
    self.stop()
  }
  match world.task_at(x, y, self.hand) {
    Some(task) =>
      if task.problem != "" {
        self.refuse(task.problem)
      } else {
        // A walk with no work at its end gives way to the new order.
        self.errands.retain(errand => errand.job is Some(_))
        if world.floor > 0 {
          self.errands.clear()
        } else {
          self.brush = Some(task.job)
        }
        self.enqueue(x, y, Some(task.job))
        @kit.play(Tick)
      }
    None => {
      if world.floor == 0 && world.plot(x, y).crop is Some(crop) {
        self.notice.say(plant_status(world, crop, x, y))
        return
      }
      if self.closed_door(x, y) is Some(reason) {
        self.refuse(reason)
        return
      }
      if world.floor > 0 || @sim.ground(x, y).door() is None {
        self.errands.clear()
      }
      self.enqueue(x, y, None)
    }
  }
}

///|
/// Why a building has nothing to offer yet.
fn Farm::closed_door(self : Farm, x : Int32, y : Int32) -> String? {
  let world = self.world
  if world.floor > 0 {
    return None
  }
  match @sim.ground(x, y) {
    Shop if !world.shop_open() =>
      Some(
        "店は明日から開きます。今日は畑に種をまきましょう。",
      )
    MineMouth if world.day < @sim.mine_opens =>
      Some(
        "入口が岩でふさがっています。\{@sim.mine_opens}日目に入れるようになります。",
      )
    Coop | Pen if !world.coop =>
      Some(
        if world.day < @sim.Ware::Coop.info().opens {
          "古い空き小屋です。\{@sim.Ware::Coop.info().opens}日目から鶏を飼えます。"
        } else {
          "空き小屋です。店の「道具と家畜」で直すと、鶏を飼えます。"
        },
      )
    _ => None
  }
}

///|
fn Farm::enqueue(self : Farm, x : Int32, y : Int32, job : @sim.Job?) -> Unit {
  if !self.errands.iter().any(errand => errand.x == x && errand.y == y) {
    self.errands.push({ x, y, hand: self.hand, job, })
  }
}

///|
/// A drag repeats its first job on every cell it crosses.
fn Farm::paint(self : Farm, x : Double, y : Double) -> Unit {
  let (cx, cy) = board.cell_at(x, y)
  guard self.brush is Some(brush) &&
    self.world.task_at(cx, cy, self.hand) is Some(task) &&
    task.problem == "" else {
    return
  }
  let same = match (brush, task.job) {
    (Pick(_), Pick(_)) => true
    (a, b) => a == b
  }
  if !same {
    return
  }
  if task.job is Sow(crop) {
    let planned = self.errands
      .iter()
      .filter(errand => errand.job is Some(Sow(_)))
      .count()
    if planned >= self.world.seed_count(crop) {
      return
    }
  }
  self.enqueue(cx, cy, Some(task.job))
}

///|
/// Let the hero do the next small thing, at a speed the eye can follow.
fn Farm::pace(self : Farm) -> Unit {
  if self.wait > 0 {
    self.wait -= 1
    return
  }
  let world = self.world
  if world.night() {
    self.stop()
    self.fade = fade_ticks
    @kit.play(Hurt, pitch=0.7)
    return
  }
  if self.homing {
    self.go_home()
    return
  }
  while self.errands.length() > 0 {
    let next = self.errands[0]
    if next.job is Some(_) && world.task_at(next.x, next.y, next.hand) is None {
      self.errands.remove(0) |> ignore
      continue
    }
    self.follow(next)
    break
  }
}

///|
fn Farm::follow(self : Farm, next : Errand) -> Unit {
  let world = self.world
  match world.advance(next.x, next.y, next.hand) {
    Walked => self.wait = walk_ticks
    Worked(job) => {
      self.wait = work_ticks
      // In the mine the hero may only have cleared a rock on the way.
      let at = if world.floor > 0 { self.faced() } else { (next.x, next.y) }
      if at == (next.x, next.y) {
        self.errands.remove(0) |> ignore
      }
      self.show_work(job, at.0, at.1)
    }
    Arrived => self.errands.remove(0) |> ignore
    AtDoor(place) => {
      self.stop()
      self.open_door(place)
    }
    Climbed(floor) => {
      self.stop()
      self.jump_to_hero()
      @kit.play(Place)
      if floor > 0 {
        self.notice.say(
          "地下\{floor}階に下りました。岩は1つ砕くのに体力 \{world.break_cost(floor)} です。",
        )
      }
    }
    Refused(reason) => self.refuse(reason)
  }
}

///|
/// Top left cell of the house.
let house : (Int32, Int32) = (2, 1)

///|
/// Head for bed: out of the mine, across the valley, through the door.
fn Farm::go_home(self : Farm) -> Unit {
  let world = self.world
  let (x, y) = if world.floor > 0 { @sim.cave_exit } else { house }
  match world.advance(x, y, self.hand) {
    Walked => self.wait = walk_ticks
    Climbed(_) => self.jump_to_hero()
    AtDoor(_) => {
      self.stop()
      self.go_to_bed(sure=true)
    }
    _ => self.stop()
  }
}
