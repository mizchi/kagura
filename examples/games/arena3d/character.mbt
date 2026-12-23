///|
/// Share of full movement input while Shift is held.
let walk_input : Double = 0.3

///|
let character_image_id : Int32 = 700

///|
/// The body under the character is a sphere, so its feet are one radius below.
fn GameState::player_view(
  self : GameState,
  key : String,
  scale : @math3d.Vec3,
  color : @math3d.Vec4,
) -> @scene3d.View {
  match self.avatar {
    Some(avatar) =>
      avatar.view(
        key~,
        position=self.player.position.sub(@math3d.Vec3::new(0.0, 0.5, 0.0)),
      )
    None =>
      @scene3d.mesh(
        key~,
        mesh=self.meshes.player,
        position=self.player.position,
        scale~,
        color~,
      )
  }
}

///|
fn GameState::update_avatar(self : GameState) -> Unit {
  guard self.avatar is Some(avatar) else { return }
  let velocity = self.physics
    .get_body(player_body_id)
    .map(body => body.velocity)
    .unwrap_or(@math3d.Vec3::zero())
  avatar.update(1.0 / 60.0, velocity~, grounded=self.on_ground)
}

///|
/// The plain sphere comes first, then every registered character.
fn GameState::next_character(self : GameState) -> Unit {
  let next = self.character + 1
  self.select_character(if next < self.characters.length() { next } else { -1 })
}

///|
fn GameState::select_character(self : GameState, index : Int32) -> Unit {
  self.character = index
  match self.characters.get(index) {
    // The current body stays until the next one is ready.
    Some(spec) =>
      load_avatar(spec, character_image_id + index, fn(avatar) {
        if self.character == index {
          avatar.face(self.aim_direction())
          self.avatar = Some(avatar)
          self.avatar_id = spec.id
        }
      })
    None => self.avatar = None
  }
}

///|
fn GameState::use_characters(
  self : GameState,
  characters : Array[@avatar3d.AvatarSpec],
  selected : String,
) -> Unit {
  self.characters.append(characters)
  for i, spec in characters {
    if spec.id == selected {
      self.select_character(i)
    }
  }
}

///|
fn GameState::character_snapshot(self : GameState) -> Json {
  // The requested character may still be loading; report the visible one.
  guard self.avatar is Some(avatar) else { return null }
  {
    "id": self.avatar_id,
    "motion": avatar.motion().name(),
    "acting": avatar.is_acting(),
    "heading": avatar.heading(),
  }
}
