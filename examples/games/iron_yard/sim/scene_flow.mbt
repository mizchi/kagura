///|
/// Where the mission stands.
#derive(Eq)
pub(all) enum Phase {
  Ready
  Playing
  Paused
  Lost
  Won
}

///|
/// The name in the declaration that the game shares with Studio.
pub fn Phase::id(self : Phase) -> String {
  match self {
    Ready => "ready"
    Playing => "playing"
    Paused => "paused"
    Lost => "lost"
    Won => "won"
  }
}
