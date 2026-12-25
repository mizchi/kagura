///|
/// The name in the declaration that the game shares with Studio.
pub fn GameMode::id(self : GameMode) -> String {
  match self {
    Title => "title"
    CharacterSelect => "character_select"
    Playing => "playing"
    GameOver => "gameover"
  }
}
