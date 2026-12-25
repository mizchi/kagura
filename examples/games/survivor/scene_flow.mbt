///|
#derive(Eq)
priv enum Screen {
  Title
  Playing
  LevelUp
  GameOver
}

///|
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Playing => "playing"
    LevelUp => "levelup"
    GameOver => "gameover"
  }
}
