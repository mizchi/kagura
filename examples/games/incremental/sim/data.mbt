///|
/// Everything sold for stardust, apart from the lighthouse.
#derive(Eq, Debug)
pub(all) enum Good {
  /// Walks out, picks up a fallen star, and brings it back.
  Helper
  Balloon
  Skiff
  Mill
  /// Each star taken by hand is worth more.
  Cloth
  /// A wider net.
  Net
  /// More stars in the sky, and more blue ones.
  Flute
}

///|
/// In the order they are listed on the counter, and stored.
pub let goods : Array[Good] = [Helper, Balloon, Skiff, Mill, Cloth, Net, Flute]

///|
pub fn Good::index(self : Good) -> Int32 {
  match self {
    Helper => 0
    Balloon => 1
    Skiff => 2
    Mill => 3
    Cloth => 4
    Net => 5
    Flute => 6
  }
}

///|
pub fn Good::is_machine(self : Good) -> Bool {
  self.index() < 4
}

///|
priv struct Price {
  first : Double
  growth : Double
}

///|
fn Good::price(self : Good) -> Price {
  match self {
    Helper => { first: 10.0, growth: 1.32, }
    Balloon => { first: 200.0, growth: 1.32, }
    Skiff => { first: 4000.0, growth: 1.32, }
    Mill => { first: 80000.0, growth: 1.32, }
    Cloth => { first: 25.0, growth: 2.1, }
    Net => { first: 60.0, growth: 3.2, }
    Flute => { first: 250.0, growth: 3.4, }
  }
}

///|
/// Most that can be bought; machines and cloth have no limit.
pub fn Good::limit(self : Good) -> Int32 {
  match self {
    Net | Flute => 8
    _ => 100000
  }
}

///|
/// Stardust per second from one machine before any multiplier.
fn Good::output(self : Good) -> Double {
  match self {
    Helper => 0.6
    Balloon => 5.0
    Skiff => 55.0
    Mill => 800.0
    _ => 0.0
  }
}

///|
/// Seconds between two deliveries of one machine.
pub fn Good::period(self : Good) -> Double {
  match self {
    Helper => 4.0
    Balloon => 6.0
    Skiff => 7.0
    Mill => 3.0
    _ => 1.0
  }
}

///|
/// Machines of one kind the scene shows. The rest ride along: each delivery
/// carries an equal share of the whole kind.
pub fn Good::crew(self : Good) -> Int32 {
  match self {
    Helper => 6
    Balloon => 5
    Skiff => 4
    Mill => 1
    _ => 0
  }
}

///|
/// A kind doubles every this many machines.
pub let milestone : Int32 = 5

///|
/// How the workshop is run. Chosen once a night.
#derive(Eq, Debug)
pub(all) enum Style {
  /// The net pays more and rewinds faster.
  Hands
  /// Machines pay more, and a good catch speeds them up.
  Gears
}

///|
/// What the lighthouse lens is used for. Chosen once a night.
#derive(Eq, Debug)
pub(all) enum Lens {
  /// Golden meteors to chase.
  Meteors
  /// Faster and safer voyages.
  Harbor
}

///|
/// Prices of the seven parts of the lighthouse. They stay built for good.
pub let floors : Array[Double] = [
  200.0, 3000.0, 25000.0, 200000.0, 4000000.0, 50000000.0, 500000000.0,
]

///|
/// The lens can only be cut by the light of a dawn.
pub let lens_floor : Int32 = 5

///|
/// Where the ship can go.
#derive(Eq, Debug)
pub(all) enum Port {
  Cloud
  Moon
  Comet
}

///|
pub let ports : Array[Port] = [Cloud, Moon, Comet]

///|
pub fn Port::index(self : Port) -> Int32 {
  match self {
    Cloud => 0
    Moon => 1
    Comet => 2
  }
}

///|
pub(all) struct Course {
  seconds : Int32
  /// Percent, before charts.
  chance : Int32
  /// Moonstones brought home.
  stones : Int32
  /// Stardust brought home, in seconds of income.
  haul : Int32
}

///|
pub fn Port::course(self : Port) -> Course {
  match self {
    Cloud => { seconds: 15, chance: 90, stones: 0, haul: 22, }
    Moon => { seconds: 25, chance: 55, stones: 1, haul: 0, }
    Comet => { seconds: 40, chance: 25, stones: 3, haul: 0, }
  }
}

///|
/// What a failed voyage still brings home, in seconds of income.
pub let salvage : Int32 = 5

///|
/// Points of chance added by each failure, for good.
pub let chart_bonus : Int32 = 8

///|
pub let best_chance : Int32 = 95

///|
/// Everything earns this much more per moonstone.
pub let stone_bonus : Double = 0.2

///|
/// Everything earns this much more per star seed.
pub let seed_bonus : Double = 0.1

///|
/// Star seeds a night of this much stardust is worth.
pub fn seeds_for(gathered : Double) -> Int32 {
  @math.pow(gathered / 1000.0, 0.4).to_int()
}

///|
/// Stardust a night must reach to be worth `seeds`.
pub fn seeds_need(seeds : Int32) -> Double {
  // One extra grain, so rounding cannot fall short of the seed.
  (@math.pow(seeds.to_double(), 2.5) * 1000.0).ceil() + 1.0
}
