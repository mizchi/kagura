///|
/// What happened during the last actions, for sound, effects and the log. The
/// view drains it; the rules never read it.
#derive(Debug)
pub(all) enum Event {
  /// The player hit an enemy at this cell; the flag says it died.
  Struck(MonsterKind, Int32, Int32, Bool)
  /// An enemy hit the player.
  Wounded(MonsterKind, Int32)
  /// An arrow flew from here to the player.
  Shot(Int32)
  Aimed(Int32)
  Raised(MonsterKind, Int32)
  /// A heavy swing at this cell; the flag says it hit the player.
  Slammed(Int32, Bool)
  Noticed(MonsterKind, Int32)
  /// The guardian starts to run.
  Enraged(Int32)
  Poisoned
  Found(Item)
  Armored
  Drank(Effect)
  Healed(Int32)
  Burned(Int32)
  Jumped(Int32, Int32)
  Leveled(Int32)
  /// A fact was added to the notes.
  LearnedTrait(MonsterKind)
  LearnedEffect(Effect)
  /// Arrived on a floor; the flag says for the first time.
  Arrived(Int32, Bool)
  Followed(MonsterKind)
  TorchOut
  Chilled
}

///|
#derive(Eq, Debug)
pub(all) enum Status {
  Playing
  Won
  Lost
}

///|
/// What took the last hit point.
#derive(Eq, Debug)
pub(all) enum Cause {
  Nobody
  Killed(MonsterKind)
  Cold
}
