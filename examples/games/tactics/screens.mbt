///|
/// Its name in `flow/definition.mbt`.
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Play => "play"
    Briefing => "briefing"
    Over => "over"
  }
}

///|
/// Change the screen, but only the way the declared flow allows.
fn Tactics::show(self : Tactics, screen : Screen) -> Unit {
  @flow.check(self.screen.id(), screen.id()) catch {
    error => abort(error.to_string())
  }
  self.screen = screen
}
