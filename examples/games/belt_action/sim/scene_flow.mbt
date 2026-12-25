///|
/// What the game shows and whether the shift is running.
#derive(Eq)
pub(all) enum Mode {
  Title
  Playing
  Paused
  Lost
  Cleared
}

///|
/// The name in the declaration that the game shares with Studio.
pub fn Mode::id(self : Mode) -> String {
  match self {
    Title => "title"
    Playing => "playing"
    Paused => "paused"
    Lost => "lost"
    Cleared => "cleared"
  }
}
