///|
/// Angles are clockwise from -Z, Y is up. All durations are 60 Hz ticks.
#derive(Eq)
pub(all) enum Move {
  Ready
  Guarding
  Roll
  Jump
  Drink
  Cut(Int32)
  Heavy
  Flare
  Sweep
  Crush
  Lunge
  Stagger
  Fallen
}

///|
/// The animation and the hit test share the same contact frame.
pub struct Timing {
  frames : @action_timing.Timing
  reach : Double
  arc : Double
  damage : Int32
  cost : Double
}

///|
pub fn timing(m : Move) -> Timing {
  let (contact, end, reach, arc, damage, cost) = match m {
    Cut(1) => (11, 31, 2.64, 1.18, 27, 17.0)
    Cut(2) => (10, 30, 2.65, 1.34, 30, 17.0)
    Cut(_) => (16, 44, 2.95, 1.4, 48, 23.0)
    Heavy => (31, 61, 3.25, 0.86, 69, 31.0)
    Flare => (19, 49, 4.6, 1.8, 87, 21.0)
    Sweep => (47, 99, 3.45, 1.84, 28, 0.0)
    Crush => (67, 135, 3.95, 0.79, 46, 0.0)
    Lunge => (39, 86, 3.18, 0.69, 34, 0.0)
    Roll => (0, 32, 0.0, 0.0, 0, 21.0)
    Jump => (0, 39, 0.0, 0.0, 0, 12.0)
    Drink => (35, 64, 0.0, 0.0, 0, 0.0)
    Stagger => (0, 24, 0.0, 0.0, 0, 0.0)
    _ => (0, 0, 0.0, 0.0, 0, 0.0)
  }
  let cancel_from = match m {
    Cut(1) | Cut(2) => Some(22)
    _ => None
  }
  let frames = @action_timing.Timing::new(
    contact~,
    end~,
    active=if damage > 0 || m == Drink { 1 } else { 0 },
    cancel_from?,
  )
  { frames, reach, arc, damage, cost, }
}

///|
pub struct Fighter {
  mut pos : @math3d.Vec3
  mut yaw : Double
  mut hp : Int32
  mut motion : Move
  mut follow_from : (Move, Int32)?
  mut tick : Int32
  mut stride : Double
  mut speed : Double
  mut flash : Int32
}

///|
/// Commands from a player cannot select AI moves, hit reactions or combo indices.
pub(all) enum Action {
  Attack
  PowerAttack
  Cast
  Leap
  Heal
}

///|
pub(all) struct Input {
  right : Double
  forward : Double
  yaw : Double
  pitch : Double
  lock : Bool
  evade : Bool
  block : Bool
  action : Action?
}

///|
pub fn idle() -> Input {
  {
    right: 0,
    forward: 0,
    yaw: 0,
    pitch: 0,
    lock: false,
    evade: false,
    block: false,
    action: None,
  }
}

///|
pub struct Burst {
  origin : @math3d.Vec3
  color : Int32
  force : Int32
  cause : Move
  mut age : Int32
}

///|
pub struct Duel {
  hero : Fighter
  warden : Fighter
  mut yaw : Double
  mut pitch : Double
  mut locked : Bool
  priv mut tracking : Double
  mut awake : Bool
  mut ticks : Int32
  mut stamina : Double
  mut focus : Int32
  mut flasks : Int32
  mut stagger : Int32
  freeze : @hitstop.Hitstop
  mut burst : Burst?
  priv mut regen : Int32
  priv mut held : Int32
  priv mut travel : @math3d.Vec3
  priv buffer : @action_timing.Buffer[Move]
  priv mut pattern : Int32
  priv mut guard_age : Int32
  priv mut guard_rest : Int32
  priv mut combo : Int32
  priv mut chain : Int32
  priv mut poise_timer : Int32
}

///|
pub fn v(x : Double, y : Double, z : Double) -> @math3d.Vec3 {
  @math3d.Vec3::new(x, y, z)
}

///|
pub fn facing(yaw : Double) -> @math3d.Vec3 {
  v(@math.sin(yaw), 0, -@math.cos(yaw))
}

///|
pub fn heading(d : @math3d.Vec3) -> Double {
  @math.atan2(d.x, -d.z)
}

///|
pub fn wrap(a : Double) -> Double {
  @math.atan2(@math.sin(a), @math.cos(a))
}

///|
fn fighter(z : Double, yaw : Double, hp : Int32) -> Fighter {
  {
    pos: v(0, 0, z),
    yaw,
    hp,
    motion: Ready,
    follow_from: None,
    tick: 0,
    stride: 0,
    speed: 0,
    flash: 0,
  }
}

///|
pub const Vitality : Int32 = 120

///|
pub const BossHp : Int32 = 600

///|
pub const Radius : Double = 12.0

///|
/// Height of the shield grip and block sparks above the ground, in metres.
pub const ShieldHeight : Double = 1.22

///|
pub fn new_duel() -> Duel {
  {
    hero: fighter(8, 0, Vitality),
    warden: fighter(-3.5, @math.PI, BossHp),
    yaw: 0,
    pitch: 0.166,
    locked: false,
    tracking: 0,
    awake: false,
    ticks: 0,
    stamina: 100,
    focus: 50,
    flasks: 3,
    stagger: 0,
    freeze: @hitstop.Hitstop::new(),
    burst: None,
    regen: 0,
    held: 0,
    travel: v(0, 0, 0),
    buffer: @action_timing.Buffer::new(),
    pattern: 0,
    guard_age: 0,
    guard_rest: 0,
    combo: 0,
    chain: 0,
    poise_timer: 0,
  }
}

///|
pub fn Duel::finished(self : Duel) -> Bool {
  self.hero.hp == 0 || self.warden.hp == 0
}

///|
pub fn Fighter::lift(self : Fighter) -> Double {
  if self.motion == Jump {
    @math.sin(@math.PI * self.tick.to_double() / 39) * 1.23
  } else {
    0.0
  }
}

///|
pub fn Duel::camera(self : Duel, aspect : Double) -> @camera3d.Camera3D {
  let f = facing(self.yaw)
  let r = facing(self.yaw + @math.PI * 0.5)
  // The impulse lives on the effect clock. Recoil settles while the hit is held.
  let (kick, drift, lift) = match self.burst {
    Some(b) if b.force > 0 => {
      let age = b.age.to_double()
      let k = b.force.to_double() / 8.0 * @math.exp(-age * 0.21)
      let side = if b.cause == Cut(2) { -1.0 } else { 1.0 }
      (
        k,
        k * side * 0.085 * @math.cos(age * 1.5),
        k * 0.09 * @math.sin(1.37 * age - 0.7),
      )
    }
    _ => (0.0, 0.0, 0.0)
  }
  // Offset further as the duel closes, so the two silhouettes stay apart.
  let separation = self.hero.pos.distance(self.warden.pos).max(3.0)
  let aim = self.hero.pos
    .add(r.scale(0.88 + self.tracking * 0.23))
    .add(v(0, 1.31 + self.hero.lift() * 0.32, 0))
  let eye = aim
    .sub(f.scale(4.87 * @math.cos(self.pitch)))
    .add(r.scale(self.tracking * 7.4 / separation))
    .add(r.scale(drift))
    .add(v(0, 4.87 * @math.sin(self.pitch) + lift, 0))
  @camera3d.Camera3D::new_perspective(
    eye,
    aim.add(v(0, 0.29 - lift * 0.52, 0)).sub(r.scale(drift * 0.48)),
    @math3d.Vec3::unit_y(),
    0.94 - 0.057 * kick,
    aspect,
    0.06,
    200,
  )
}
