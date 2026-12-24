///|
/// One thing a player does. Coordinates are for the first of the four valleys;
/// `World::act` mirrors them.
priv enum Move {
  /// Press on the first cell, pass over the others, release on the last.
  Trace(Array[(Int32, Int32)])
  Put(Kind, Int32, Int32)
  Make(Int32, Int32, Item)
  Drive(Int32, Int32)
  Take(Int32, Int32)
}

///|
fn World::mirrored(self : World, at : (Int32, Int32)) -> (Int32, Int32) {
  (
    if self.site.flip_x {
      grid.columns - 1 - at.0
    } else {
      at.0
    },
    if self.site.flip_y {
      grid.rows - 1 - at.1
    } else {
      at.1
    },
  )
}

///|
/// Do one move the way the pointer does it. Returns why it was refused, or "".
fn World::act(self : World, deed : Move) -> String {
  match deed {
    Trace(points) => {
      let path = [self.mirrored(points[0])]
      for point in points {
        self.stretch(path, self.mirrored(point))
      }
      self.lay(path)
    }
    Put(kind, x, y) => {
      let (x, y) = self.mirrored((x, y))
      self.place(kind, x, y, self.home())
    }
    Make(x, y, item) => {
      let (x, y) = self.mirrored((x, y))
      guard self.cell(x, y) is Works(machine) else { return "no machine" }
      self.set_product(machine, item)
    }
    Drive(x, y) => {
      let (x, y) = self.mirrored((x, y))
      guard self.cell(x, y) is Works(machine) else { return "no machine" }
      self.electrify(machine)
    }
    Take(x, y) => {
      let (x, y) = self.mirrored((x, y))
      if self.remove(x, y) == 0 {
        "nothing there"
      } else {
        ""
      }
    }
  }
}

///|
/// Play a list of moves for each order, one every `pause` steps (ten seconds by
/// default, without ever stopping the clock), waiting for money when a move is
/// too expensive. Runs until the game ends.
fn World::play(
  self : World,
  plans : Array[Array[Move]],
  pause~ : Int32 = 600,
) -> Unit raise {
  // Moves left over when an order is filled are still made.
  let queue = plans.get(0).unwrap_or([]).copy()
  let mut next = 0
  let mut wait = pause
  while self.status is (Playing | Between) {
    if self.status == Between {
      self.next_order()
      if plans.get(self.order) is Some(moves) {
        queue.append(moves)
      }
    }
    if wait > 0 {
      wait -= 1
    } else if next < queue.length() {
      let problem = self.act(queue[next])
      if problem == "" {
        next += 1
        wait = pause
      } else if !problem.contains("足りません") &&
        !problem.contains("まだ使えない") {
        fail("order \{self.order + 1}, move \{next + 1}: \{problem}")
      }
    }
    self.step()
    self.events.clear()
  }
}

///|
/// Total seconds, for the measured tables.
fn World::seconds(self : World) -> Int32 {
  self.reports.fold(init=0, (sum, report) => sum + report.time) / 60
}

///|
/// One machine of each kind, and nothing after the line runs.
fn single() -> Array[Array[Move]] {
  [
    [Trace([(3, 3), (17, 3), (17, 5)])],
    [Put(Furnace, 8, 3)],
    [
      Put(Assembler, 14, 3),
      Put(Miner, 3, 8),
      Trace([(3, 8), (14, 8), (14, 3)]),
      Put(Furnace, 8, 8),
    ],
    [
      Put(Generator, 13, 10),
      Put(Miner, 11, 10),
      Trace([(11, 10), (13, 10)]),
      Put(Assembler, 16, 3),
      Trace([(14, 6), (16, 6), (16, 3)]),
    ],
    [Put(Assembler, 17, 4), Trace([(15, 3), (15, 4), (17, 4)])],
  ]
}

///|
/// The same line, with every slow place answered by a second machine or by
/// power.
fn widened() -> Array[Array[Move]] {
  let plans = single()
  plans[0].append([Put(Miner, 3, 2), Trace([(3, 2), (4, 2), (4, 3)])])
  plans[1].append([
    Trace([(6, 3), (6, 4), (10, 4), (10, 3)]),
    Put(Furnace, 8, 4),
  ])
  // A second gear bench between the two lines, fed by a fork of each.
  plans[2].append([
    Put(Assembler, 12, 5),
    Trace([(12, 3), (12, 5)]),
    Trace([(12, 8), (12, 5)]),
    Trace([(12, 5), (17, 5)]),
    Trace([(6, 8), (6, 7), (10, 7), (10, 8)]),
    Put(Furnace, 8, 7),
  ])
  // Its gears would be sold; leave the materials to the bench that feeds motors.
  plans[3].append([
    Take(12, 5),
    Put(Miner, 3, 9),
    Trace([(3, 9), (4, 9), (4, 8)]),
  ])
  plans[4].append([
    Put(Generator, 12, 9),
    Trace([(12, 10), (12, 9)]),
    Drive(14, 3),
    Drive(8, 8),
  ])
  plans
}

///|
/// Another shape: every miner has its own furnace beside it, two gear benches
/// have separate jobs, and one generator is enough.
fn paired() -> Array[Array[Move]] {
  [
    [Trace([(3, 3), (17, 3), (17, 5)])],
    [
      Put(Furnace, 4, 3),
      Put(Miner, 3, 2),
      Put(Furnace, 4, 2),
      Trace([(3, 2), (4, 2)]),
      Trace([(4, 2), (5, 2), (5, 3)]),
    ],
    [
      Put(Assembler, 14, 3),
      Put(Miner, 3, 8),
      Put(Furnace, 4, 8),
      Trace([(3, 8), (4, 8)]),
      Trace([(4, 8), (14, 8), (14, 3)]),
      Put(Miner, 3, 9),
      Put(Furnace, 4, 9),
      Trace([(3, 9), (4, 9)]),
      Trace([(4, 9), (5, 9), (5, 8)]),
      Put(Assembler, 13, 5),
      Trace([(12, 3), (12, 5), (13, 5)]),
      Trace([(14, 5), (13, 5)]),
      Trace([(13, 5), (13, 6), (17, 6)]),
    ],
    [
      Put(Miner, 11, 10),
      Put(Generator, 12, 10),
      Trace([(11, 10), (12, 10)]),
      Put(Assembler, 15, 3),
      Trace([(14, 4), (15, 4), (15, 3)]),
      Put(Miner, 3, 10),
      Put(Furnace, 4, 10),
      Trace([(3, 10), (4, 10)]),
      Trace([(4, 10), (5, 10), (5, 9)]),
    ],
    [Take(17, 3), Put(Assembler, 16, 6), Trace([(16, 3), (16, 6)])],
  ]
}

///|
/// Items per minute that reached the depot at the end of the last order.
fn World::final_pace(self : World) -> Int32 {
  self.forecast().pace.round().to_int()
}

///|
test "two different factories fill every order in time, in every valley" {
  for seed in 0..<4 {
    for entry in [("widened", widened(), 14), ("paired", paired(), 15)] {
      let world = World::new(seed)
      world.play(entry.1)
      assert_eq((entry.0, world.status, world.trust), (entry.0, Won, 3))
      assert_true(world.final_pace() >= entry.2)
      // Between ten and fifteen minutes, without the fast button.
      assert_true(world.seconds() >= 600 && world.seconds() <= 900)
    }
  }
}

///|
test "a line that is never widened still finishes, late" {
  for seed in 0..<4 {
    let world = World::new(seed)
    world.play(single())
    assert_eq((world.status, world.trust), (Won, 1))
    assert_true(world.final_pace() <= 8)
    // Its slowest place in the last order is the gear bench it kept single.
    assert_eq(world.reports[4].worst(), Some(Slow(Gear)))
  }
}

///|
test "careless play loses" {
  let ore_only = [single()[0]]
  // Furnaces everywhere, and nothing that uses the plates.
  let furnaces : Array[Array[Move]] = [
    single()[0],
    [Put(Furnace, 8, 3), Put(Furnace, 10, 3), Put(Furnace, 12, 3)],
    [Put(Furnace, 6, 3), Put(Furnace, 14, 3)],
  ]
  // Everything but the coal.
  let dark = single()
  dark[3] = [
    Put(Assembler, 16, 3),
    Trace([(14, 6), (16, 6), (16, 3)]),
    Drive(8, 3),
    Drive(8, 8),
  ]
  for
    entry in [
      ("nothing", [], 1),
      ("ore only", ore_only, 2),
      ("furnaces only", furnaces, 3),
      ("no coal", dark, 4),
    ] {
    for seed in 0..<4 {
      let world = World::new(seed)
      world.play(entry.1)
      assert_eq(
        (entry.0, world.status, world.order + 1),
        (entry.0, Lost, entry.2),
      )
    }
  }
}
