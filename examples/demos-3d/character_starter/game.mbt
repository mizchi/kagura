///|
/// Rules of the game: where everyone stands and what they do. Lengths are in
/// metres, +Y is up, and a position is where the feet are.
struct Game {
  player : Actor
  rival : Actor
  coach : Actor
  mut camera_yaw : Double
  mut cursor : (Double, Double)?
  mut held : Array[Int32]
  view : View
  director : @cutscene.Director[@camera3d.Camera3D]
  sounds : @kit.Sounds
  mut muting : Bool
  gate : @inputstate.InputGate
}

///|
/// A character and its body. `name` is its part in the cast of
/// `assets/characters/index.json`, which says who plays it. The avatar is missing
/// until that list has loaded.
struct Actor {
  name : String
  ahead : @math3d.Vec3 // where it looks at first
  mut position : @math3d.Vec3
  mut velocity : @math3d.Vec3
  mut grounded : Bool
  mut avatar : @avatar3d.Avatar?
  mut health : Int32
  mut rest : Double // seconds until it gets up again
}

///|
/// A box to stand on: centre, width, depth and height of the top.
struct Block {
  x : Double
  z : Double
  width : Double
  depth : Double
  top : Double
}

///|
let blocks : Array[Block] = [
  { x: 4.0, z: -2.0, width: 2.0, depth: 2.0, top: 0.6, },
  { x: 6.2, z: -2.0, width: 2.0, depth: 2.0, top: 1.2, },
  { x: -5.0, z: -5.0, width: 3.0, depth: 1.0, top: 0.9, },
]

///|
let tick : Double = 1.0 / 60.0

///|
let run_speed : Double = 4.4

///|
let walk_speed : Double = 1.4

///|
let crouch_speed : Double = 1.0

///|
let jump_speed : Double = 5.6

///|
let gravity : Double = 15.0

///|
let arena : Double = 11.0

///|
let body_width : Double = 0.7

///|
/// Higher steps than this need a jump.
let step_height : Double = 0.25

///|
fn Actor::new(
  name : String,
  x : Double,
  z : Double,
  ahead : @math3d.Vec3,
) -> Actor {
  {
    name,
    ahead,
    position: @math3d.Vec3::new(x, 0.0, z),
    velocity: @math3d.Vec3::zero(),
    grounded: true,
    avatar: None,
    health: 3,
    rest: 0.0,
  }
}

///|
fn Game::new() -> Game {
  let towards = @math3d.Vec3::unit_z()
  // What to hear until `assets/sounds/index.json` has a file of that name.
  let sounds = @kit.Sounds::new({
    "swing": () => @kit.tone(260.0, 90.0, 110.0, volume=0.05),
    "hit": () => @kit.play(Hit),
    "fall": () => @kit.tone(130.0, 40.0, 420.0, volume=0.2),
  })
  {
    player: Actor::new("player", 0.0, 3.0, towards.negate()),
    rival: Actor::new("rival", 0.0, -1.5, towards),
    coach: Actor::new("coach", -3.0, 0.0, @math3d.Vec3::new(1.0, 0.0, 1.0)),
    camera_yaw: 0.0,
    cursor: None,
    held: [],
    view: View::new(),
    // The voices of the lines are in the same list. `skipped` stops the sounds that
    // the lesson plays.
    director: @cutscene.Director::new(
      skipped=() => sounds.stop("swing"),
      speaks=() => sounds.speaks(),
      voices=name => sounds.voice(name),
      says=name => sounds.say(name),
    ),
    sounds,
    muting: false,
    gate: @inputstate.InputGate::new(carry=walk_keys),
  }
}

///|
fn Game::actors(self : Game) -> Array[Actor] {
  [self.player, self.rival, self.coach]
}

///|
/// What `kagura play` and Studio read under `state`. `stand_ins` is all that
/// still waits for its finished version: the parts without a model, the draft
/// lines and the voices of the lesson, and the sounds without a file.
fn Game::report(self : Game) -> Json {
  let parts = self
    .actors()
    .filter(actor => actor.avatar.map_or(true, avatar => avatar.is_stand_in()))
    .map(actor => actor.name)
  let stand_ins : Array[String] = [
    ..parts,
    ..self.director.stand_ins(self.lesson()),
    ..self.sounds.stand_ins(),
  ]
  {
    "player": self.player.report(),
    "rival": self.rival.report(),
    "coach": self.coach.report(),
    "camera_yaw": self.camera_yaw,
    "cutscene": self.director.report(),
    "stand_ins": stand_ins,
  }
}

///|
/// `motion` is null until the cast has loaded. `missing` are the motions it was
/// asked for and does not have.
fn Actor::report(self : Actor) -> Json {
  let motion = self.avatar.map(avatar => {
    avatar.playing().unwrap_or(avatar.motion().name())
  })
  {
    "x": self.position.x,
    "y": self.position.y,
    "z": self.position.z,
    "grounded": self.grounded,
    "health": self.health,
    "motion": motion.map_or(Json::null(), name => Json(name)),
    "acting": self.avatar.map_or(false, avatar => avatar.is_acting()),
    "missing": self.avatar.map_or([], avatar => avatar.missing()),
  }
}

///|
/// Key codes of the browser: letters are their upper-case character code.
let key_shift : Int32 = 16

///|
let key_space : Int32 = 32

///|
let key_enter : Int32 = 13

///|
let key_escape : Int32 = 27

///|
let walk_keys : Array[Int32] = ['W', 'A', 'S', 'D', 37, 38, 39, 40, key_shift]

///|
let look_keys : Array[Int32] = ['Q', 'E']

///|
let key_mute : Int32 = 'M'

///|
/// What the player can do depends on the scene that plays, if there is one.
fn Game::update(self : Game, input : @core.InputSnapshot) -> Unit {
  let down = fn(key : Int32) { input.pressed_keys.contains(key) }
  if down(key_mute) && !self.muting {
    @kit.toggle_mute()
  }
  self.muting = down(key_mute)
  let spot = if self.director.is_playing() {
    self.words().held_spot(input)
  } else {
    ""
  }
  self.director.step(
    advance=down(key_space) || down(key_enter) || down('F') || spot == "line",
    skip=down(key_escape) || spot == "skip",
  )
  let pass : @inputstate.Pass = match self.director.control() {
    Locked => Nothing
    Look => Only(keys=look_keys, pointer=true)
    Move => Only(keys=[..walk_keys, ..look_keys], pointer=true)
    Free => Everything
  }
  self.act(self.gate.filter(input, pass))
}

///|
fn Game::act(self : Game, input : @core.InputSnapshot) -> Unit {
  let keys = input.pressed_keys
  let down = fn(key : Int32) { keys.contains(key) }
  let pressed = fn(key : Int32) { down(key) && !self.held.contains(key) }
  let axis = fn(plus : Bool, minus : Bool) {
    (if plus { 1.0 } else { 0.0 }) - (if minus { 1.0 } else { 0.0 })
  }
  self.turn_camera(input)
  // The camera looks along -Z when its yaw is 0.
  let right = axis(down('D') || down(39), down('A') || down(37))
  let ahead = axis(down('W') || down(38), down('S') || down(40))
  let (sin, cos) = (@math.sin(self.camera_yaw), @math.cos(self.camera_yaw))
  let wish = @math3d.Vec3::new(
    right * cos - ahead * sin,
    0.0,
    -right * sin - ahead * cos,
  )
  let direction = if wish.length() > 0.0 { wish.normalize() } else { wish }
  let player = self.player
  let crouching = down('C') && player.grounded
  let speed = if crouching {
    crouch_speed
  } else if down(key_shift) {
    walk_speed
  } else {
    run_speed
  }
  if player.playing() == Some("roll") {
    // A roll keeps its direction.
  } else {
    player.walk(direction.scale(speed))
    if player.grounded {
      if pressed(key_space) {
        player.jump()
      } else if pressed('R') && direction.length() > 0.0 {
        player.walk(direction.scale(run_speed))
        player.play("roll", Once)
      } else if pressed('F') {
        if self.near_coach() {
          self.director.play(self.lesson())
        } else {
          self.punch()
        }
      } else if crouching {
        player.play(
          if direction.length() > 0.0 {
            "crouch_walk"
          } else {
            "crouch"
          },
          Loop,
        )
      }
    }
    if !crouching && player.playing() is Some("crouch" | "crouch_walk") {
      player.stop()
    }
  }
  self.rival.recover()
  // Asked in every tick, so that a model that takes over talks as well.
  self.coach.play("talk", Loop)
  for actor in self.actors() {
    actor.step()
  }
  for other in [self.rival, self.coach] {
    player.keep_apart(other)
  }
  self.held = keys.copy()
}

///|
/// Drag to look around; Q and E do the same.
fn Game::turn_camera(self : Game, input : @core.InputSnapshot) -> Unit {
  let at = (input.cursor_x, input.cursor_y)
  if !input.pressed_mouse_buttons.is_empty() {
    if self.cursor is Some((x, _)) {
      self.camera_yaw -= (at.0 - x) * 0.008
    }
    self.cursor = Some(at)
  } else {
    self.cursor = None
  }
  if input.pressed_keys.contains('Q') {
    self.camera_yaw += 1.8 * tick
  }
  if input.pressed_keys.contains('E') {
    self.camera_yaw -= 1.8 * tick
  }
}

///|
/// The player strikes ahead; the rival notices when it is close enough.
fn Game::punch(self : Game) -> Unit {
  guard self.player.avatar is Some(avatar) && !avatar.is_acting() else {
    return
  }
  let to_rival = self.rival.position.sub(self.player.position)
  let near = to_rival.length() < 1.5 && self.rival.health > 0
  avatar.act(if near { to_rival } else { avatar.facing() })
  if near {
    self.rival.take_hit(to_rival.negate())
    self.sounds.play(if self.rival.health > 0 { "hit" } else { "fall" })
  } else {
    self.sounds.play("swing")
  }
}

///|
fn Actor::take_hit(self : Actor, from : @math3d.Vec3) -> Unit {
  self.health -= 1
  if self.avatar is Some(avatar) {
    avatar.face(from)
  }
  if self.health > 0 {
    self.play("hit", Once)
  } else {
    self.play("death", Hold)
    self.rest = 4.0
  }
}

///|
/// Get up some time after going down.
fn Actor::recover(self : Actor) -> Unit {
  if self.health <= 0 {
    self.rest -= tick
    if self.rest <= 0.0 {
      self.stand_up()
    }
  }
}

///|
fn Actor::stand_up(self : Actor) -> Unit {
  self.health = 3
  self.stop()
}

///|
fn Actor::walk(self : Actor, velocity : @math3d.Vec3) -> Unit {
  self.velocity = @math3d.Vec3::new(velocity.x, self.velocity.y, velocity.z)
}

///|
fn Actor::jump(self : Actor) -> Unit {
  self.velocity = @math3d.Vec3::new(
    self.velocity.x,
    jump_speed,
    self.velocity.z,
  )
  self.grounded = false
}

///|
/// `avatar` plays the part from now on, where the one before it stood.
fn Actor::wear(self : Actor, avatar : @avatar3d.Avatar) -> Unit {
  avatar.face(self.avatar.map_or(self.ahead, before => before.facing()))
  self.avatar = Some(avatar)
  if self.health <= 0 {
    self.play("death", Hold)
  }
}

///|
/// Its size next to a grown person. The camera keeps its distance by this, so
/// that a scene still works when someone taller takes over the part.
fn Actor::size(self : Actor) -> Double {
  self.avatar.map_or(1.0, avatar => avatar.height() / 1.8)
}

///|
/// Where its head is while it stands.
fn Actor::head(self : Actor) -> @math3d.Vec3 {
  let height = self.avatar.map_or(1.5, avatar => avatar.head())
  self.position.add(@math3d.Vec3::unit_y().scale(height))
}

///|
/// Start a motion unless it is already showing.
fn Actor::play(
  self : Actor,
  motion : String,
  playback : @avatar3d.Playback,
) -> Unit {
  if self.avatar is Some(avatar) && avatar.playing() != Some(motion) {
    ignore(avatar.play(motion, playback~))
  }
}

///|
fn Actor::playing(self : Actor) -> String? {
  self.avatar.bind(avatar => avatar.playing())
}

///|
fn Actor::stop(self : Actor) -> Unit {
  if self.avatar is Some(avatar) {
    avatar.stop()
  }
}

///|
/// Step back from someone standing in the way.
fn Actor::keep_apart(self : Actor, other : Actor) -> Unit {
  let apart = self.position.sub(other.position)
  let flat = @math3d.Vec3::new(apart.x, 0.0, apart.z)
  let distance = flat.length()
  if other.health > 0 &&
    distance > 0.0 &&
    distance < body_width &&
    apart.y.abs() < 1.5 {
    let at = self.position.add(flat.scale(body_width / distance - 1.0))
    if ground_height(at.x, at.z) <= at.y + step_height {
      self.position = at
    }
  }
}

///|
/// Height of the ground at a place, counting the blocks.
fn ground_height(x : Double, z : Double) -> Double {
  let mut top = 0.0
  for block in blocks {
    if (x - block.x).abs() < block.width / 2.0 &&
      (z - block.z).abs() < block.depth / 2.0 {
      top = top.max(block.top)
    }
  }
  top
}

///|
/// Move the body by one tick, then let the avatar follow it.
fn Actor::step(self : Actor) -> Unit {
  let from = self.position
  let mut x = (from.x + self.velocity.x * tick).clamp(min=-arena, max=arena)
  let mut z = (from.z + self.velocity.z * tick).clamp(min=-arena, max=arena)
  // Slide along the side of a block that is too high to step on.
  if ground_height(x, from.z) > from.y + step_height {
    x = from.x
  }
  if ground_height(x, z) > from.y + step_height {
    z = from.z
  }
  let ground = ground_height(x, z)
  let fall = self.velocity.y - gravity * tick
  let y = from.y + fall * tick
  // Walking down a small step does not count as a fall.
  let reach = if self.grounded { ground + step_height } else { ground }
  if fall <= 0.0 && y <= reach {
    self.grounded = true
    self.position = @math3d.Vec3::new(x, ground, z)
    self.velocity = @math3d.Vec3::new(self.velocity.x, 0.0, self.velocity.z)
  } else {
    self.grounded = false
    self.position = @math3d.Vec3::new(x, y, z)
    self.velocity = @math3d.Vec3::new(self.velocity.x, fall, self.velocity.z)
  }
  if self.avatar is Some(avatar) {
    avatar.update(tick, velocity=self.velocity, grounded=self.grounded)
  }
}
