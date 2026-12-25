///|
/// What a blow is made of, for colors and sounds.
#derive(Eq, Debug)
pub(all) enum School {
  Steel
  Fire
  Frost
  Holy
  Shadow
  Arcane
  Nature
}

///|
/// Whom one part of a spell is pointed at.
#derive(Eq, Debug)
pub(all) enum Aim {
  /// The foe being fought.
  Foe
  WeakestFoe
  StrongestFoe
  FarthestFoe
  RandomFoe
  EveryFoe
  Me
  WeakestAlly
  EveryAlly
}

///|
/// Whom it reaches from there.
#derive(Eq, Debug)
pub(all) enum Area {
  One
  /// Everyone on the same side as the aim, this many steps around it.
  Burst(Int32)
  /// Everyone in a straight line through the aim, this many steps long.
  Line(Int32)
  /// The aim and the nearest others, this many in all.
  Fan(Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum Effect {
  /// A saving throw halves it.
  Harm(Dice)
  /// No saving throw.
  Pierce(Dice)
  /// Percent of the target's full hit points, no saving throw.
  Crush(Int32)
  Mend(Dice)
  Shield(Dice)
  /// A saving throw prevents these three. Times are in ticks.
  Stun(Int32)
  Blind(Int32)
  Taunt(Int32)
  /// Percent of extra speed, and for how long.
  Haste(Int32, Int32)
  /// Nothing hurts for a while.
  Untouched(Int32)
  /// Jump beside the target.
  Leap
  /// Call this many units of a kind.
  Summon(Int32, Int32)
}

///|
#derive(Debug)
pub(all) struct Act {
  aim : Aim
  area : Area
  effects : Array[Effect]
  times : Int32
}

///|
fn act(
  aim : Aim,
  effects : Array[Effect],
  area~ : Area = One,
  times~ : Int32 = 1,
) -> Act {
  { aim, area, effects, times, }
}

///|
#derive(Debug)
pub(all) struct Spell {
  name : String
  text : String
  school : School
  acts : Array[Act]
  /// Percent of the harm done that comes back as hit points.
  drain : Int32
  /// Full focus again when it fells someone.
  again : Bool
}

///|
fn spell(
  name : String,
  school : School,
  text : String,
  acts : Array[Act],
  drain~ : Int32 = 0,
  again~ : Bool = false,
) -> Spell {
  { name, text, school, acts, drain, again, }
}
