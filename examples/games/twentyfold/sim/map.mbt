///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Place {
  Fight
  Elite
  Treasure
  Camp
  Event
  Merchant
  Boss
}

///|
pub fn Place::name(self : Place) -> String {
  match self {
    Fight => "戦い"
    Elite => "強敵"
    Treasure => "宝の部屋"
    Camp => "焚き火"
    Event => "出来事"
    Merchant => "行商"
    Boss => "階の主"
  }
}

///|
pub fn Place::text(self : Place) -> String {
  match self {
    Fight => "勝つと金と、報酬をひとつ"
    Elite => "手ごわいが、勝つと遺物を選べる"
    Treasure => "戦わずに宝をひとつ選べる"
    Camp => "休む・鍛える・語らうのどれか"
    Event => "d20の判定で吉にも凶にも転ぶ"
    Merchant => "ルーンや魔法の品を買える"
    Boss => "勝つまで先へ進めない"
  }
}

///|
/// One stop on the map of a floor.
#derive(Debug, ToJson, FromJson)
pub struct Node {
  place : Place
  /// Steps from the entrance, and which of the lanes.
  row : Int32
  lane : Int32
  /// Nodes it leads to.
  next : Array[Int32]
}

///|
/// Rows of one floor. The last holds the boss.
pub let depth : Int32 = 8

///|
pub let lanes : Int32 = 4

///|
pub let floors : Int32 = 3

///|
pub let floor_names : Array[String] = [
  "茸の坑道", "沈んだ墓所", "竜の炉",
]

///|
/// Draw the map of a floor: a few walks from the entrance to the boss that may
/// meet and part, but never cross.
fn chart(rng : @random.Rng, floor : Int32) -> Array[Node] {
  let last = depth - 1
  // For each row, the lanes reached from each lane of it.
  let ways : Array[Array[Array[Int32]]] = Array::makei(last, _ => {
    Array::makei(lanes, _ => [])
  })
  let used = Array::makei(last, _ => Array::make(lanes, false))
  let first = rng.below(lanes)
  for walk in 0..<4 {
    let mut lane = if walk == 0 {
      first
    } else if walk == 1 {
      (first + 2) % lanes
    } else {
      rng.below(lanes)
    }
    for row in 0..<(last - 1) {
      used[row][lane] = true
      let open = [lane - 1, lane, lane + 1].filter(to => {
        to >= 0 &&
        to < lanes &&
        !(to == lane + 1 && ways[row][lane + 1].contains(lane)) &&
        !(to == lane - 1 && ways[row][lane - 1].contains(lane))
      })
      let to = rng.pick(open)
      if !ways[row][lane].contains(to) {
        ways[row][lane].push(to)
      }
      lane = to
    }
    used[last - 1][lane] = true
  }
  let index = Array::makei(last, _ => Array::make(lanes, -1))
  let mut count = 0
  for row in 0..<last {
    for lane in 0..<lanes {
      if used[row][lane] {
        index[row][lane] = count
        count += 1
      }
    }
  }
  let nodes : Array[Node] = []
  // What the parents of a node already lead to, so a fork is a real choice.
  let beside = Array::makei(count, _ => ([] : Array[Place]))
  for row in 0..<last {
    let mut treasure = false
    for lane in 0..<lanes {
      if index[row][lane] < 0 {
        continue
      }
      let here = index[row][lane]
      let mut place = place_for(rng, floor, row)
      for _ in 0..<3 {
        if place != Fight && beside[here].contains(place) {
          place = place_for(rng, floor, row)
        }
      }
      if row == 3 && !treasure {
        place = Treasure
      }
      treasure = treasure || place == Treasure
      let next = if row == last - 1 {
        [count]
      } else {
        ways[row][lane].sort()
        ways[row][lane].map(to => index[row + 1][to])
      }
      if row > 0 {
        for above, onward in ways[row - 1] {
          if onward.contains(lane) {
            for sibling in onward {
              if index[row][sibling] > here {
                beside[index[row][sibling]].push(place)
              }
            }
            ignore(above)
          }
        }
      }
      nodes.push({ place, row, lane, next, })
    }
  }
  nodes.push({ place: Boss, row: last, lane: 1, next: [], })
  nodes
}

///|
fn place_for(rng : @random.Rng, floor : Int32, row : Int32) -> Place {
  let kinds : Array[Place] = [Fight, Elite, Event, Merchant, Treasure]
  let weights = match row {
    0 => return Fight
    6 => return Camp
    3 => [0, 0, 20, 40, 40]
    1 => [70, 0, 30, 0, 0]
    2 => [50, if floor > 0 { 15 } else { 0 }, 30, 10, 0]
    _ => [40, 32, 28, 0, 0]
  }
  kinds[rng.weighted(weights)]
}
