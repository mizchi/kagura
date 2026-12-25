///|
/// Close enough to talk.
fn Game::near_coach(self : Game) -> Bool {
  self.player.position.distance(self.coach.position) < 1.8
}

///|
/// A scene inside the game: the coach presents the rival, who walks up.
fn Game::lesson(self : Game) -> @cutscene.Cutscene[@camera3d.Camera3D] {
  let (player, rival, coach) = (self.player, self.rival, self.coach)
  let start = rival.position
  // Two metres from whoever is nearer, so that nobody stands in the way.
  let (host, guest) = if start.distance(player.position) <
    start.distance(coach.position) {
    (player, coach)
  } else {
    (coach, player)
  }
  let way = host.position.sub(start)
  let ahead = way.normalize()
  let walk = (way.length() - 2.0).max(0.0)
  let mark = start.add(ahead.scale(walk))
  let ticks = (walk / walk_speed / tick).ceil().to_int()
  // The camera stands on the side where nobody is.
  let aside = ahead.cross(@math3d.Vec3::unit_y())
  let aside = if aside.dot(guest.position.sub(start)) > 0.0 {
    aside.negate()
  } else {
    aside
  }
  let lesson : @cutscene.Cutscene[@camera3d.Camera3D] = @cutscene.Cutscene::new(
    "lesson",
  )
  lesson
  ..cue(() => {
    player.look_at(coach)
    coach.look_at(player)
  })
  ..shot(blend=40, (camera, _) => over_shoulder(camera, player, coach))
  ..line("HERE COMES YOUR RIVAL", by="COACH")
  // After a fight it may still be on the ground.
  ..until("the rival is up", () => rival.health > 0, limit=300)
  ..shot(over=ticks + 60, (camera, t) => {
    let from = ahead.scale(0.8).add(aside.scale(0.6)).scale(3.6 - 1.3 * t)
    camera.framing(
      rival.position.add(from).add(height(1.5)),
      rival.position.add(height(1.4)),
      fov_y_rad=0.7,
    )
  })
  ..during(ticks, t => {
    rival.position = start.lerp(mark, t)
    rival.walk(ahead.scale(if t < 1.0 { walk_speed } else { 0.0 }))
  })
  ..wait(ticks + 20)
  ..cue(() => if rival.avatar is Some(avatar) { avatar.act(ahead) })
  ..line("THREE HITS BRING IT DOWN", by="COACH")
  ..fact(() => rival.stand_up())
}

///|
fn height(y : Double) -> @math3d.Vec3 {
  @math3d.Vec3::new(0.0, y, 0.0)
}

///|
/// Look at `other` from behind `actor`, who stays at the edge of the picture.
fn over_shoulder(
  camera : @camera3d.Camera3D,
  actor : Actor,
  other : Actor,
) -> @camera3d.Camera3D {
  let back = actor.position.sub(other.position).normalize()
  let aside = @math3d.Vec3::unit_y().cross(back)
  camera.framing(
    actor.position.add(back.scale(1.3)).add(aside.scale(0.7)).add(height(1.7)),
    other.position.add(aside.scale(0.2)).add(height(1.4)),
    fov_y_rad=0.7,
  )
}

///|
fn Actor::look_at(self : Actor, other : Actor) -> Unit {
  if self.avatar is Some(avatar) {
    avatar.face(other.position.sub(self.position))
  }
}
