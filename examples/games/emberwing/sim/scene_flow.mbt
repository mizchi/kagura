///|
/// What the game shows and whether the flight is running.
#derive(Eq)
pub(all) enum Mode {
  Title
  Playing
  Paused
  Lost
  Won
}

///|
/// The name in the declaration that the game shares with Studio.
pub fn Mode::id(self : Mode) -> String {
  match self {
    Title => "title"
    Playing => "playing"
    Paused => "paused"
    Lost => "lost"
    Won => "won"
  }
}
