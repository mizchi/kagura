///|
/// The scene a game is in, held as the game's own type and changed only along
/// the edges its definition declares.
///
/// Use it when a scene change needs no loading. `Flow` is for changes that are
/// requested, prepared and then committed or cancelled.
struct SceneState[S] {
  definition : Definition
  name : (S) -> String
  mut scene : S
}

///|
/// `name` gives the ID of a scene in `definition`.
pub fn[S] SceneState::new(
  definition : Definition,
  scene : S,
  name : (S) -> String,
) -> SceneState[S] {
  { definition, name, scene, }
}

///|
pub fn[S] SceneState::current(self : SceneState[S]) -> S {
  self.scene
}

///|
/// The ID of the current scene, for saves and snapshots.
pub fn[S] SceneState::id(self : SceneState[S]) -> String {
  (self.name)(self.scene)
}

///|
/// Change the scene, or raise and stay when the definition has no such edge.
/// Staying in a scene needs no edge.
pub fn[S] SceneState::change(self : SceneState[S], scene : S) -> Unit raise {
  let (from, to) = (self.id(), (self.name)(scene))
  if from != to {
    self.definition.require_transition(from, to)
  }
  self.scene = scene
}

///|
/// Change the scene. An undeclared change is a bug in the game, so it aborts.
pub fn[S] SceneState::show(self : SceneState[S], scene : S) -> Unit {
  self.change(scene) catch {
    error => abort(error.to_string())
  }
}

///|
/// Put the game in a scene without following an edge, as loading a save, a
/// preview or a test fixture does. Play itself goes through `show`.
pub fn[S] SceneState::restore(self : SceneState[S], scene : S) -> Unit {
  self.scene = scene
}
