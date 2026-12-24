///|
/// One tool the player or a rival owns. On the shelf, `x`, `y` and `turn` keep
/// their last values.
#derive(Eq, Debug)
pub(all) struct Piece {
  id : Int32
  kind : Kind
  level : Int32
  x : Int32
  y : Int32
  turn : Int32
  /// Bought in this shop and unchanged since: it can be returned at full price.
  fresh : Bool
}

///|
pub fn Piece::cells(self : Piece) -> Array[(Int32, Int32)] {
  self.kind.cells(self.turn).map(cell => (self.x + cell.0, self.y + cell.1))
}

///|
/// The number printed on the tool, before its neighbors.
pub fn Piece::value(self : Piece) -> Int32 {
  self.kind.spec().value[self.level - 1]
}

///|
/// Side by side. Corners do not count, so a helper can serve only a few.
pub fn Piece::touches(self : Piece, other : Piece) -> Bool {
  let theirs = other.cells()
  self
  .cells()
  .iter()
  .any(a => theirs.iter().any(b => (a.0 - b.0).abs() + (a.1 - b.1).abs() <= 1))
}

///|
pub(all) struct Bag {
  columns : Int32
  rows : Int32
  pieces : Array[Piece]
}

///|
/// Largest pack, and the size of every rival's.
pub let max_columns : Int32 = 5

///|
pub let max_rows : Int32 = 4

///|
pub fn Bag::at(self : Bag, x : Int32, y : Int32) -> Piece? {
  self.pieces.iter().find_first(piece => piece.cells().contains((x, y)))
}

///|
pub fn Bag::find(self : Bag, id : Int32) -> Piece? {
  self.pieces.iter().find_first(piece => piece.id == id)
}

///|
pub fn Bag::holds(self : Bag, piece : Piece) -> Bool {
  let grid = @grid2d.Grid::new(self.columns, self.rows)
  piece.cells().iter().all(cell => grid.contains(cell.0, cell.1))
}

///|
pub fn Bag::free_cells(self : Bag) -> Int32 {
  self.pieces.fold(init=self.columns * self.rows, (free, piece) => {
    free - piece.cells().length()
  })
}

///|
/// The numbers of every tool of a kind, added up.
pub fn Bag::total(self : Bag, kind : Kind) -> Int32 {
  self.pieces.fold(init=0, (sum, piece) => {
    if piece.kind == kind {
      sum + piece.value()
    } else {
      sum
    }
  })
}

///|
/// One helper working on one neighbor, by piece id.
#derive(Eq, Debug)
pub(all) struct Link {
  from : Int32
  to : Int32
  effect : Effect
  amount : Int32
}

///|
/// Weapons a flag needs beside it before it works.
pub let flag_needs : Int32 = 3

///|
pub fn Bag::weapons_beside(self : Bag, flag : Piece) -> Int32 {
  let mut weapons = 0
  for piece in self.pieces {
    if flag.kind.helps(piece.kind) is Some(_) && flag.touches(piece) {
      weapons += 1
    }
  }
  weapons
}

///|
/// Every helper at work. The strongest helper of a kind counts in full on each
/// neighbor and the others by half, so spreading them beats piling them up.
pub fn Bag::links(self : Bag) -> Array[Link] {
  let helpers = self.pieces.filter(piece => piece.kind.spec().class == Helper)
  helpers.sort_by((a, b) => {
    if a.level != b.level {
      b.level - a.level
    } else {
      a.id - b.id
    }
  })
  let links : Array[Link] = []
  for helper in helpers {
    if helper.kind == Flag && self.weapons_beside(helper) < flag_needs {
      continue
    }
    for piece in self.pieces {
      guard helper.kind.helps(piece.kind) is Some(effect) &&
        helper.touches(piece) else {
        continue
      }
      let again = links
        .iter()
        .any(link => {
          link.to == piece.id &&
          self.find(link.from).unwrap().kind == helper.kind
        })
      let value = helper.value()
      links.push({
        from: helper.id,
        to: piece.id,
        effect,
        amount: if again {
          (value + 1) / 2
        } else {
          value
        },
      })
    }
  }
  links
}

///|
/// What a tool does in this pack, with its neighbors' help. The fight and the
/// numbers on screen both come from here.
#derive(Eq, Debug)
pub(all) struct Power {
  period : Int32
  damage : Int32
  shield : Int32
  heal : Int32
  /// Lost by the enemy per second, for three seconds, whatever their shield.
  venom : Int32
  /// Damage dealt each time this guard is raised.
  thorn : Int32
  /// Ticks an enemy's tools stop.
  snare : Int32
}

///|
/// It does something to the enemy, so a brace stops it.
fn Power::harms(self : Power) -> Bool {
  self.damage > 0 || self.venom > 0 || self.thorn > 0 || self.snare > 0
}

///|
pub fn Piece::power(self : Piece, links : Array[Link]) -> Power {
  let spec = self.kind.spec()
  let value = self.value()
  fn help(effect : Effect) -> Int32 {
    links.fold(init=0, (sum, link) => {
      if link.to == self.id && link.effect == effect {
        sum + link.amount
      } else {
        sum
      }
    })
  }

  {
    period: spec.period * 100 / (100 + help(Speed)),
    damage: match self.kind {
      Dagger | Sword | Spear | Axe | Hammer => value + help(Damage)
      _ => 0
    },
    shield: if spec.class == Guard {
      value + help(Shield)
    } else {
      0
    },
    heal: if spec.class == Food {
      value
    } else {
      0
    },
    venom: if self.kind == Cauldron {
      value
    } else {
      help(Venom)
    },
    thorn: help(Thorn),
    snare: if self.kind == Chain {
      value
    } else {
      0
    },
  }
}

///|
/// Per second and times ten: what a whole pack puts out. Big attacks are left
/// out, because a brace can stop them.
pub(all) struct Rates {
  attack : Int32
  shield : Int32
  heal : Int32
}

///|
pub fn Bag::rates(self : Bag) -> Rates {
  let links = self.links()
  let mut attack = 0
  let mut shield = 0
  let mut heal = 0
  for piece in self.pieces {
    let power = piece.power(links)
    if power.period > 0 && !piece.kind.mighty() {
      attack += (power.damage + power.thorn + power.venom * venom_seconds) *
        600 /
        power.period
      shield += power.shield * 600 / power.period
      heal += power.heal * 600 / power.period
    }
  }
  { attack, shield, heal, }
}
