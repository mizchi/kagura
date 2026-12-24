///|
pub struct Sailor {
  role : Role
  mut hp : Double
  /// The room they are in, or are leaving.
  mut room : Part
  /// Rooms still to walk through.
  route : Array[Part]
  mut walked : Int32
  /// Ticks until they get back up, once they have fallen.
  mut down : Int32
}

///|
/// The fallen come back on their own, so a ship is never left without hands.
let down_ticks : Int32 = 1200

///|
fn Sailor::new(role : Role, room : Part) -> Sailor {
  { role, hp: 100.0, room, route: [], walked: 0, down: 0, }
}

///|
pub fn Sailor::up(self : Sailor) -> Bool {
  self.hp > 0.0
}

///|
/// Where they were sent.
pub fn Sailor::bound_for(self : Sailor) -> Part {
  self.route.last().unwrap_or(self.room)
}

///|
pub fn Sailor::at(self : Sailor, part : Part) -> Bool {
  self.up() && self.route.length() == 0 && self.room == part
}

///|
fn Role::repair(self : Role) -> Double {
  if self == Fitter {
    1.5
  } else {
    1.0
  }
}

///|
fn Role::strength(self : Role) -> Double {
  if self == Deckhand {
    1.6
  } else {
    1.0
  }
}

///|
/// Rooms with a door or a ladder between them.
///
/// ```text
///            Shield  - Guns
///              |         |
/// Engine - Workshop - Sickbay
/// ```
pub fn Part::doors(self : Part) -> Array[Part] {
  match self {
    Guns => [Shield, Sickbay]
    Shield => [Guns, Workshop]
    Engine => [Workshop]
    Workshop => [Engine, Shield, Sickbay]
    Sickbay => [Workshop, Guns]
    Magazine => []
  }
}

///|
/// Shortest way from one room to another, without the start.
fn route(from : Part, to : Part) -> Array[Part] {
  let paths : Array[Array[Part]] = [[from]]
  let seen = [from]
  let mut next = 0
  while next < paths.length() {
    let path = paths[next]
    next += 1
    let here = path[path.length() - 1]
    if here == to {
      return path[1:].to_owned()
    }
    for door in here.doors() {
      if !seen.contains(door) {
        seen.push(door)
        paths.push([..path, door])
      }
    }
  }
  []
}

///|
/// Send someone to a room. They finish the step they are taking first.
pub fn Sailor::send(self : Sailor, to : Part) -> Unit {
  if !self.up() {
    return
  }
  let started = self.walked > 0 && self.route.length() > 0
  let step = if started { self.route[0] } else { self.room }
  self.route.clear()
  if started {
    self.route.push(step)
  }
  self.route.append(route(step, to))
}
