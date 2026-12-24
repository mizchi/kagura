///|
fn style_code(style : Style?) -> Double {
  match style {
    None => 0.0
    Some(Hands) => 1.0
    Some(Gears) => 2.0
  }
}

///|
fn lens_code(lens : Lens?) -> Double {
  match lens {
    None => 0.0
    Some(Meteors) => 1.0
    Some(Harbor) => 2.0
  }
}

///|
/// The night so far as text. Stars and trips start over when it is read back.
pub fn World::save(self : World) -> String {
  let owned = self.owned.map(count => count.to_double())
  let voyage = match self.voyage {
    None => []
    Some({ port, left, total, }) =>
      [port.index().to_double(), left.to_double(), total.to_double()]
  }
  let value : Json = {
    "version": 1,
    "dust": self.dust,
    "gathered": self.gathered,
    "netted": self.netted,
    "best": self.best,
    "share": self.last_net_share,
    "owned": ToJson::to_json(owned),
    "voyage": ToJson::to_json(voyage),
    "pace": ToJson::to_json(self.pace.map(at => at.round())),
    "last_pace": ToJson::to_json(self.last_pace.map(at => at.round())),
    "counts": ToJson::to_json([
      self.floor.to_double(),
      style_code(self.style),
      lens_code(self.lens),
      self.stones.to_double(),
      self.charts.to_double(),
      self.night.to_double(),
      self.ticks.to_double(),
      self.night_ticks.to_double(),
      self.throws.to_double(),
      self.caught.to_double(),
      self.misses.to_double(),
      self.ship_idle.to_double(),
      self.unspent.to_double(),
    ]),
  }
  value.stringify()
}

///|
/// A list of plain numbers, none negative or absurd.
fn numbers(value : Json) -> Array[Double]? {
  guard value is Array(items) && items.length() < 1000 else { return None }
  let list : Array[Double] = []
  for item in items {
    guard item is Number(number, ..) && number >= 0.0 && number < 1.0e15 else {
      return None
    }
    list.push(number)
  }
  Some(list)
}

///|
/// Read a saved night. Anything damaged, or that no play could have reached,
/// gives None and the game starts fresh.
pub fn World::load(text : String, seed : Int32) -> World? {
  let value = @json.parse(text) catch { _ => return None }
  guard value
    is {
      "version": Number(1.0, ..),
      "dust": dust,
      "gathered": gathered,
      "netted": netted,
      "best": best,
      "share": share,
      "owned": owned,
      "voyage": voyage,
      "pace": pace,
      "last_pace": last_pace,
      "counts": counts,
      ..
    } &&
    numbers([dust, gathered, netted, best, share])
    is Some([dust, gathered, netted, best, share]) &&
    numbers(owned) is Some(owned) &&
    numbers(voyage) is Some(voyage) &&
    numbers(pace) is Some(pace) &&
    numbers(last_pace) is Some(last_pace) &&
    numbers(counts) is Some(counts) &&
    counts.map(count => count.to_int())
    is [
      floor,
      style,
      lens,
      stones,
      charts,
      night,
      ticks,
      night_ticks,
      throws,
      caught,
      misses,
      ship_idle,
      unspent,
    ] else {
    return None
  }
  guard floor < floors.length() &&
    night >= 1 &&
    (floor < lens_floor || night >= 2) &&
    owned.length() == goods.length() else {
    return None
  }
  let world = World::new(seed)
  for good in goods {
    let count = owned[good.index()].to_int()
    guard count <= good.limit().min(200) else { return None }
    world.owned[good.index()] = count
  }
  world.dust = dust.min(gathered)
  world.gathered = gathered
  world.netted = netted.min(gathered)
  world.best = best
  world.seeds = seeds_for(best)
  world.last_net_share = share.min(1.0)
  world.floor = floor
  world.style = match style {
    1 => Some(Hands)
    2 => Some(Gears)
    _ => None
  }
  world.lens = match lens {
    1 => Some(Meteors)
    2 => Some(Harbor)
    _ => None
  }
  world.stones = stones
  world.charts = charts
  world.night = night
  world.ticks = ticks
  world.night_ticks = night_ticks
  world.throws = throws
  world.caught = caught
  world.misses = misses
  world.ship_idle = ship_idle
  world.unspent = unspent
  match voyage {
    [] => ()
    [port, left, total] => {
      guard port < 3.0 && left >= 1.0 && left <= total && world.has_ship() else {
        return None
      }
      world.voyage = Some({
        port: ports[port.to_int()],
        left: left.to_int(),
        total: total.to_int(),
      })
    }
    _ => return None
  }
  world.pace.append(pace)
  world.last_pace.append(last_pace)
  world.fill_crew()
  Some(world)
}

///|
pub fn World::snapshot(self : World) -> String {
  let owned : Json = ToJson::to_json(self.owned)
  let voyage : Json = match self.voyage {
    None => Json::null()
    Some(voyage) => { "port": voyage.port.index(), "left": voyage.left }
  }
  let value : Json = {
    "dust": self.dust.floor(),
    "gathered": self.gathered.floor(),
    "machineRate": self.machine_rate(),
    "handRate": self.hand_rate,
    "owned": owned,
    "floor": self.floor,
    "night": self.night,
    "seeds": self.seeds,
    "newSeeds": self.new_seeds(),
    "stones": self.stones,
    "charts": self.charts,
    "style": style_code(self.style),
    "lens": lens_code(self.lens),
    "voyage": voyage,
    "chain": self.chain,
    "stars": self.stars.length(),
    "seconds": self.ticks / 60,
  }
  value.stringify()
}
