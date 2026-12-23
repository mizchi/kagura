///|
/// Why the next part of the lighthouse cannot be built, or "".
pub fn World::floor_problem(self : World) -> String {
  if self.done() {
    "灯台は完成しています。"
  } else if self.needs_dawn() {
    "レンズは夜明けの光で磨きます。先に夜明けを迎えてください。"
  } else if self.dust < floors[self.floor] {
    "星くずが足りません。"
  } else {
    ""
  }
}

///|
/// The next part is the lens, and no dawn has come yet.
pub fn World::needs_dawn(self : World) -> Bool {
  self.floor == lens_floor - 1 && self.night == 1
}

///|
pub fn World::build_floor(self : World) -> Bool {
  if self.floor_problem() != "" {
    return false
  }
  self.dust -= floors[self.floor]
  self.floor += 1
  self.events.push(Built(self.floor))
  true
}

///|
/// The workshop needs to be told how it is run.
pub fn World::must_choose_style(self : World) -> Bool {
  self.floor >= 2 && self.style is None && !self.done()
}

///|
pub fn World::must_choose_lens(self : World) -> Bool {
  self.floor >= lens_floor && self.lens is None && !self.done()
}

///|
pub fn World::choose_style(self : World, style : Style) -> Unit {
  if self.must_choose_style() {
    self.style = Some(style)
  }
}

///|
pub fn World::choose_lens(self : World, lens : Lens) -> Unit {
  if self.must_choose_lens() {
    self.lens = Some(lens)
  }
}

///|
pub fn World::has_ship(self : World) -> Bool {
  self.floor >= 3
}

///|
/// Percent chance of a voyage begun now.
pub fn World::chance(self : World, port : Port) -> Int32 {
  let harbor = if self.lens == Some(Harbor) { harbor_bonus } else { 0 }
  (port.course().chance + self.charts * chart_bonus + harbor).min(best_chance)
}

///|
/// Points of chance the harbor adds.
pub let harbor_bonus : Int32 = 20

///|
pub fn World::voyage_ticks(self : World, port : Port) -> Int32 {
  port.course().seconds * 60 / (if self.lens == Some(Harbor) { 2 } else { 1 })
}

///|
/// Stardust a success would bring if it came home now.
pub fn World::voyage_dust(self : World, port : Port) -> Double {
  let haul = port.course().haul
  if haul == 0 {
    0.0
  } else {
    self.lump(haul.to_double())
  }
}

///|
pub fn World::salvage_dust(self : World) -> Double {
  self.lump(salvage.to_double())
}

///|
pub fn World::sail(self : World, port : Port) -> Bool {
  if !self.has_ship() || self.voyage is Some(_) || self.done() {
    return false
  }
  let total = self.voyage_ticks(port)
  self.voyage = Some({ port, left: total, total, })
  true
}

///|
fn World::step_ship(self : World) -> Unit {
  guard self.voyage is Some(voyage) else {
    if self.has_ship() {
      self.ship_idle += 1
    }
    return
  }
  voyage.left -= 1
  if voyage.left > 0 {
    return
  }
  self.voyage = None
  let haul = if self.rng.below(100) < self.chance(voyage.port) {
    let stones = voyage.port.course().stones
    { success: true, stones, dust: self.voyage_dust(voyage.port), }
  } else {
    // A failure always leaves something: a chart for good, and a little dust.
    self.charts += 1
    { success: false, stones: 0, dust: self.salvage_dust(), }
  }
  self.stones += haul.stones
  self.gather(haul.dust)
  self.events.push(Returned(voyage, haul))
}

///|
pub fn World::can_dawn(self : World) -> Bool {
  self.floor >= 4 && !self.done()
}

///|
/// Star seeds a dawn would add now. Only a new best night adds any, so cutting
/// nights short gains nothing.
pub fn World::new_seeds(self : World) -> Int32 {
  (seeds_for(self.gathered) - self.seeds).max(0)
}

///|
/// Begin the night again. The lighthouse, seeds, moonstones and charts stay;
/// stardust, machines and tools go.
pub fn World::dawn(self : World) -> Bool {
  let gained = self.new_seeds()
  if !self.can_dawn() || gained == 0 {
    return false
  }
  self.seeds += gained
  self.best = self.best.max(self.gathered)
  self.night += 1
  self.last_net_share = self.netted / self.gathered
  self.netted = 0.0
  self.dust = 0.0
  self.gathered = 0.0
  self.night_ticks = 0
  self.owned.fill(0)
  for trips in self.trips {
    trips.clear()
  }
  self.style = None
  self.lens = None
  self.chain = 0
  self.rush = 0
  self.hand_rate = 0.0
  self.last_pace.clear()
  self.last_pace.append(self.pace)
  self.pace.clear()
  self.events.push(Dawned(gained))
  true
}
