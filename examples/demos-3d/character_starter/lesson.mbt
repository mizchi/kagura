///|
/// Close enough to talk.
fn Game::near_coach(self : Game) -> Bool {
  self.player.position.distance(self.coach.position) < 1.8
}

///|
/// A scene inside the game: the coach presents the rival, who walks up. The words
/// are a `draft`: write your own. `voice` names their recordings in
/// `assets/sounds/index.json`; without one, nobody speaks.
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
  ..line(
    "ほら、相手が来た。",
    by="コーチ",
    voice="lesson_1",
    draft=true,
  )
  // After a fight it may still be on the ground.
  ..until("the rival is up", () => rival.health > 0, limit=300)
  ..shot(over=ticks + 60, (camera, t) => {
    let from = ahead.scale(0.8).add(aside.scale(0.6)).scale(3.6 - 1.3 * t)
    let at = rival.head()
    camera.framing(at.add(from.scale(rival.size())), at, fov_y_rad=0.7)
  })
  ..during(ticks, t => {
    rival.position = start.lerp(mark, t)
    rival.walk(ahead.scale(if t < 1.0 { walk_speed } else { 0.0 }))
  })
  ..wait(ticks + 20)
  ..cue(() => {
    if rival.avatar is Some(avatar) {
      avatar.act(ahead)
    }
    self.sounds.play("swing")
  })
  ..line(
    "三回当てれば倒せる。やってみよう。",
    by="コーチ",
    voice="lesson_2",
    draft=true,
  )
  ..fact(() => rival.stand_up())
}

///|
/// Look at `other` from behind `actor`, who stays at the edge of the picture.
fn over_shoulder(
  camera : @camera3d.Camera3D,
  actor : Actor,
  other : Actor,
) -> @camera3d.Camera3D {
  let apart = actor.position.sub(other.position)
  let back = apart.normalize()
  let aside = @math3d.Vec3::unit_y().cross(back)
  let size = actor.size()
  // Far enough to the side to see past a body of this size.
  let half = 0.32 * size
  let past = half / (apart.length() - half).max(0.1)
  let side = size.max(1.1 * past * (1.3 * size + apart.length()))
  let from = back
    .scale(1.3 * size)
    .add(aside.scale(side))
    .add(@math3d.Vec3::unit_y().scale(0.2 * size))
  camera.framing(
    actor.head().add(from),
    other.head().add(aside.scale(0.2)),
    fov_y_rad=0.7,
  )
}

///|
fn Actor::look_at(self : Actor, other : Actor) -> Unit {
  if self.avatar is Some(avatar) {
    avatar.face(other.position.sub(self.position))
  }
}
