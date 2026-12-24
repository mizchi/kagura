///|
/// Clicks while a window is open.
fn Farm::use_window(self : Farm, frame : @kit.Frame) -> Unit {
  let world = self.world
  match self.window {
    Closed => ()
    News =>
      if frame.click == "ok" || frame.cancel {
        self.window = Closed
        @kit.play(Tick)
      }
    Evening(_) =>
      if frame.click == "next" {
        if world.status != Playing {
          self.screen.show(Over)
        } else {
          self.window = if news(world.day) is Some(_) { News } else { Closed }
          @kit.play(Start)
        }
      }
    Bedtime =>
      if frame.click == "sleep" {
        self.window = Closed
        self.fade = fade_ticks
      } else if frame.click == "stay" || frame.cancel {
        self.window = Closed
      }
    MineGate => {
      if @kit.spot_numbers(frame.click, "floor_") is [floor] {
        world.enter(floor)
        self.window = Closed
        self.jump_to_hero()
        @kit.play(Start, pitch=0.7)
      }
      if frame.click == "close" || frame.cancel {
        self.window = Closed
      }
    }
    Seeds | Tools => self.use_shop(frame)
  }
}

///|
fn Farm::use_shop(self : Farm, frame : @kit.Frame) -> Unit {
  let world = self.world
  match frame.click {
    "tab_seeds" => self.window = Seeds
    "tab_tools" => self.window = Tools
    "close" => self.close_shop()
    "sell" => {
      let earned = world.sell_basket()
      self.fx.pop(590.0, 108.0, "+\{earned}", @kit.gold, size=2.0)
      @kit.play(Coin)
    }
    "sell_copper" => {
      let earned = world.sell_copper()
      self.fx.pop(590.0, 108.0, "+\{earned}", @kit.gold)
      @kit.play(Coin)
    }
    _ => {
      if frame.cancel {
        self.close_shop()
      }
      for crop in @sim.crops {
        for count in [1, 5] {
          if frame.click == buy_id(crop, count) && world.buy_seeds(crop, count) {
            self.hand = Seed(crop)
            @kit.play(Place)
          }
        }
      }
      for ware in @sim.wares {
        if frame.click == ware_id(ware) && world.buy_ware(ware) {
          if ware == Sprinkler {
            self.hand = SprinklerInHand
          }
          @kit.play(LevelUp)
        }
      }
    }
  }
}

///|
/// The sums that rose over the counter should not rise over the valley.
fn Farm::close_shop(self : Farm) -> Unit {
  self.window = Closed
  self.fx.clear()
}

///|
/// Sound and sparks for one stroke of work.
fn Farm::show_work(self : Farm, job : @sim.Job, x : Int32, y : Int32) -> Unit {
  let (sx, sy) = board.center(x, y)
  fn swing(tile : (Int32, Int32)) {
    self.swing = Some((tile, sx, sy))
    self.swing_ticks = work_ticks
  }

  match job {
    Till => {
      swing((44, 5))
      self.fx.burst(sx, sy, 0x9b6b42, count=7)
      @kit.play(Hit, pitch=0.7)
    }
    Sow(crop) => {
      if self.world.seed_count(crop) == 0 {
        self.hand = self.sowable()
      }
      self.fx.burst(sx, sy, 0xf0dfae, count=5, speed=1.4)
      @kit.play(Tick, pitch=0.7)
    }
    Water => {
      swing((46, 3))
      self.fx.burst(sx, sy, @kit.sky, count=9, speed=1.8)
      @kit.play(Shoot, pitch=1.6)
    }
    Pick(crop) => {
      self.fx.pop(sx, sy - 10.0, "+\{crop.info().price}", @kit.gold)
      self.fx.burst(sx, sy, good_color(Produce(crop)), count=10)
      @kit.play(Coin)
    }
    Mow => {
      swing((44, 5))
      self.fx.pop(sx, sy - 10.0, "+\{@sim.Good::Grass.price()}", 0xcdf09a)
      self.fx.burst(sx, sy, 0x9fd65f, count=8)
      @kit.play(Shoot, pitch=0.8)
    }
    Place => self.show_sprinkler(@sim.around(x, y))
    TakeBack => {
      self.hand = SprinklerInHand
      self.notice.say(
        "散水機を拾いました。別のマスに置けます。",
      )
      @kit.play(Place)
    }
    Tend(eggs, _) => self.show_care(eggs)
    Break(Ore(good)) => {
      swing((43, 5))
      self.fx.pop(sx, sy - 10.0, good_name(good), good_color(good))
      self.fx.burst(sx, sy, good_color(good), count=16)
      @kit.play(Coin, pitch=0.8)
    }
    Break(_) => {
      swing((43, 5))
      self.fx.burst(sx, sy, 0xa9a39a, count=8)
      @kit.play(Hit)
    }
  }
}

///|
/// A sprinkler was placed, and these cells got their first water.
fn Farm::show_sprinkler(self : Farm, reached : Array[(Int32, Int32)]) -> Unit {
  for cell in reached {
    let (x, y) = board.center(cell.0, cell.1)
    self.fx.burst(x, y, @kit.sky, count=4, speed=1.4)
  }
  self.notice.say(
    "散水機を置きました。まわりの\{reached.length()}マスは、毎朝ひとりでに水がまかれます。",
  )
  if self.world.sprinklers == 0 {
    self.hand = self.sowable()
  }
  @kit.play(LevelUp)
}

///|
/// Eggs were taken and hens fed.
fn Farm::show_care(self : Farm, eggs : Int32) -> Unit {
  let (x, y) = board.center(9, 1)
  if eggs > 0 {
    self.fx.pop(x, y, "卵 \{eggs}個", 0xfff2d6)
    @kit.play(Coin)
  } else {
    @kit.play(Place)
  }
  let hungry = self.world.hens - self.world.fed
  if hungry > 0 {
    self.notice.say(
      "餌の野草が足りず、\{hungry}羽は食べていません。食べなかった鶏は卵を産みません。",
    )
  } else {
    self.fx.burst(x, y, 0xffd0dc, count=12)
  }
}

///|
/// A seed that can still finish, best priced first, for when what was in hand
/// has run out.
fn Farm::sowable(self : Farm) -> @sim.Hand {
  for i = @sim.crops.length() - 1; i >= 0; i = i - 1 {
    let crop = @sim.crops[i]
    if self.world.seed_count(crop) > 0 && crop.finishes(self.world.day) {
      return Seed(crop)
    }
  }
  Seed(Radish)
}
