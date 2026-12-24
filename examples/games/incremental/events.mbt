///|
/// Turn what happened in the rules into sound, effects and news.
fn Workshop::react(self : Workshop) -> Unit {
  let world = self.world
  for event in world.events {
    match event {
      Caught(x, y, found) => self.show_catch(x, y, found)
      Missed(x, y, chain) => {
        self.cast(x, y, @kit.dim)
        @kit.play(Shoot, pitch=0.6)
        if chain > 0 {
          self.fx.pop(
            scene_x + x,
            scene_y + y,
            "空振り 連続が切れた",
            @kit.bad,
          )
        }
      }
      Delivered(good, _, gain) => {
        let (x, y) = delivery_point(good)
        self.fx.pop(
          scene_x + x,
          scene_y + y,
          "+\{amount(gain)}",
          good_color(good),
        )
      }
      MeteorCame => @kit.play(Shoot, pitch=1.9)
      Bought(good) => {
        let (x, y) = delivery_point(good)
        self.fx.burst(scene_x + x, scene_y + y, good_color(good), count=10)
      }
      Built(floor) => self.show_built(floor)
      Returned(voyage, haul) => self.show_return(voyage, haul)
      Dawned(seeds) => self.show_dawn(seeds)
    }
  }
  world.events.clear()
  self.greet_goods()
}

///|
fn Workshop::show_built(self : Workshop, floor : Int32) -> Unit {
  let y = scene_y + tower_top(floor)
  self.fx.burst(scene_x + tower_x, y, @kit.gold, count=40, speed=4.0)
  let done = "\{floor_name(floor)}が完成"
  self.fx.pop(430.0, y - 10.0, done, @kit.gold, size=2.0)
  self.fx.shake(5.0)
  self.notice.say(floor_news(floor))
  if self.world.done() {
    @kit.play(Win)
    self.finish()
  } else {
    @kit.play(LevelUp)
  }
}

///|
fn Workshop::show_return(
  self : Workshop,
  voyage : @sim.Voyage,
  haul : @sim.Haul,
) -> Unit {
  self.notice.say(voyage_news(self.world, voyage, haul), ticks=360)
  let (x, y) = (scene_x + pier_x, scene_y + pier_y)
  if haul.success {
    self.fx.burst(x, y, @kit.violet, count=26, speed=3.6)
    self.fx.pop(x - 30.0, y - 30.0, "遠征成功", @kit.good, size=2.0)
    @kit.play(LevelUp)
  } else {
    self.fx.pop(x - 30.0, y - 30.0, "海図 +1", @kit.sky, size=2.0)
    @kit.play(Hit, pitch=0.7)
  }
}

///|
fn Workshop::show_dawn(self : Workshop, seeds : Int32) -> Unit {
  self.dawn_light = 110
  self.clear_counter()
  self.fx.pop(316.0, 210.0, "夜明け", @kit.gold, size=3.0)
  self.fx.pop(316.0, 262.0, "星の種 +\{seeds}", @kit.good, size=2.0)
  self.notice.say(
    "\{self.world.night}回目の夜です。種のおかげで、全部の稼ぎが\{tenths(self.world.blessing())}倍から始まります。",
    ticks=420,
  )
  @kit.play(Win)
}

///|
/// Forget everything on its way, and take the counter as already introduced.
fn Workshop::clear_counter(self : Workshop) -> Unit {
  self.flying.clear()
  self.casts.clear()
  self.known.clear()
  for good in @sim.goods {
    if self.world.unlocked(good) {
      self.known.push(good)
    }
  }
}

///|
/// Tell what a new thing on the counter is for, one at a time.
fn Workshop::greet_goods(self : Workshop) -> Unit {
  for good in @sim.goods {
    if self.world.unlocked(good) && !self.known.contains(good) {
      self.known.push(good)
      // The part of the lighthouse that brought it says so already.
      if good != Balloon {
        self.notice.say(good_news(good))
      }
      return
    }
  }
}

///|
fn Workshop::cast(
  self : Workshop,
  x : Double,
  y : Double,
  color : Int32,
) -> Unit {
  self.casts.add({ x, y, radius: self.world.net_radius(), color, })
}

///|
fn Workshop::show_catch(
  self : Workshop,
  x : Double,
  y : Double,
  found : @sim.Catch,
) -> Unit {
  let world = self.world
  let good = found.count >= @sim.chain_catch
  self.cast(x, y, if good { @kit.gold } else { @kit.ink })
  let (px, py) = (scene_x + x, scene_y + y)
  for i in 0..<found.count.min(12) {
    let angle = i.to_double() * 2.4
    let far = 10.0 + (i * 7 % 30).to_double()
    self.flying.add({
      x: px + @math.cos(angle) * far,
      y: py + @math.sin(angle) * far,
      color: if found.meteors > 0 {
        @kit.gold
      } else {
        star_white
      },
    })
  }
  self.fx.pop(
    px,
    py - 8.0,
    "+\{amount(found.gain)}",
    if good {
      @kit.gold
    } else {
      @kit.ink
    },
    size=if good { 2.0 } else { 1.0 },
  )
  if world.chain == 2 && !self.told_chain {
    self.told_chain = true
    self.notice.say(
      "\{@sim.chain_catch}個以上まとめて取り続けると「連続」が伸び、値打ちが上がります。空振りすると切れます。",
      ticks=400,
    )
  }
  if found.meteors > 0 {
    self.met_meteor = true
    self.fx.burst(px, py, @kit.gold, count=24, speed=4.0)
    @kit.play(LevelUp, pitch=1.2)
  } else {
    @kit.play(
      Coin,
      pitch=0.8 +
        found.count.min(8).to_double() * 0.05 +
        world.chain.to_double() * 0.04,
    )
  }
}
