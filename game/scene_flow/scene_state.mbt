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
pub fn[S] SceneState::change(self : SceneState[S], scene : S) -> Unit raise {
  self.definition.require_transition(self.id(), (self.name)(scene))
  self.scene = scene
}

///|
/// Change the scene. An undeclared change is a bug in the game, so it aborts.
pub fn[S] SceneState::show(self : SceneState[S], scene : S) -> Unit {
  self.change(scene) catch {
    error => abort(error.to_string())
  }
}
