// The scenes of `../scenes/scenes.odin`. Change both together.

///|
let dt : Double = 1.0 / 60.0

///|
enum Kind {
  Flat(Kind2D)
  Solid(Kind3D)
}

///|
struct Scene {
  name : String
  kind : Kind
  count : Int32
  frames : Int32
}

///|
let fingerprint_scenes : Array[Scene] = [
  { name: "pile_256", kind: Flat(Pile), count: 256, frames: 240, },
  { name: "scatter_64", kind: Flat(Scatter), count: 64, frames: 60, },
  { name: "resting_64", kind: Flat(Resting), count: 64, frames: 90, },
  { name: "rope_64", kind: Flat(Rope), count: 64, frames: 240, },
  { name: "hinge_64", kind: Flat(Hinge), count: 64, frames: 240, },
  { name: "boxes_60", kind: Flat(Boxes), count: 60, frames: 300, },
  { name: "tumble_60", kind: Flat(Tumble), count: 60, frames: 300, },
  { name: "bullets_24", kind: Flat(Bullets), count: 24, frames: 90, },
  { name: "shots_90", kind: Flat(Shots), count: 90, frames: 120, },
  { name: "relax_60", kind: Flat(Relax), count: 60, frames: 240, },
  { name: "overlap_48", kind: Flat(Overlap), count: 48, frames: 60, },
  { name: "lean_64", kind: Flat(Lean), count: 64, frames: 150, },
  { name: "rigid_60", kind: Flat(Rigid), count: 60, frames: 240, },
  { name: "pile3d_216", kind: Solid(Pile), count: 216, frames: 240, },
  { name: "scatter3d_64", kind: Solid(Scatter), count: 64, frames: 60, },
  { name: "resting3d_64", kind: Solid(Resting), count: 64, frames: 90, },
  { name: "rope3d_64", kind: Solid(Rope), count: 64, frames: 240, },
  { name: "ball_chain3d_64", kind: Solid(BallChain), count: 64, frames: 240, },
  { name: "boxes3d_60", kind: Solid(Boxes), count: 60, frames: 300, },
  { name: "tumble3d_60", kind: Solid(Tumble), count: 60, frames: 300, },
  { name: "bullets3d_60", kind: Solid(Bullets), count: 60, frames: 90, },
  { name: "walls3d_48", kind: Solid(Walls), count: 48, frames: 120, },
  { name: "slide3d_60", kind: Solid(Slide), count: 60, frames: 120, },
  { name: "relax3d_60", kind: Solid(Relax), count: 60, frames: 240, },
  { name: "overlap3d_144", kind: Solid(Overlap), count: 144, frames: 60, },
  { name: "lean3d_64", kind: Solid(Lean), count: 64, frames: 150, },
  { name: "rigid3d_60", kind: Solid(Rigid), count: 60, frames: 240, },
  { name: "hit3d_36", kind: Solid(Hit), count: 36, frames: 120, },
  { name: "stacks3d_80", kind: Solid(Stacks), count: 80, frames: 180, },
]

///|
let bench_scenes : Array[Scene] = [
  { name: "step_pile_64", kind: Flat(Pile), count: 64, frames: 8, },
  { name: "step_pile_256", kind: Flat(Pile), count: 256, frames: 8, },
  { name: "step_pile_1024", kind: Flat(Pile), count: 1024, frames: 8, },
  { name: "step_scatter_1024", kind: Flat(Scatter), count: 1024, frames: 8, },
  { name: "step_resting_256", kind: Flat(Resting), count: 256, frames: 40, },
  { name: "step_rope_256", kind: Flat(Rope), count: 256, frames: 8, },
  { name: "step_hinge_256", kind: Flat(Hinge), count: 256, frames: 8, },
  { name: "step_pile3d_64", kind: Solid(Pile), count: 64, frames: 8, },
  { name: "step_pile3d_256", kind: Solid(Pile), count: 256, frames: 8, },
  { name: "step_pile3d_1024", kind: Solid(Pile), count: 1024, frames: 8, },
  { name: "step_scatter3d_1024", kind: Solid(Scatter), count: 1024, frames: 8, },
  { name: "step_resting3d_256", kind: Solid(Resting), count: 256, frames: 40, },
  { name: "step_rope3d_256", kind: Solid(Rope), count: 256, frames: 8, },
  {
    name: "step_ball_chain3d_256",
    kind: Solid(BallChain),
    count: 256,
    frames: 8,
  },
  { name: "step_stacks3d_240", kind: Solid(Stacks), count: 240, frames: 8, },
]

///|
/// A running scene. The world is another value once its gravity turns.
enum World {
  World2D(mut world~ : @physics2d.PhysicsWorld2D, kind~ : Kind2D)
  World3D(mut world~ : @physics3d.PhysicsWorld, kind~ : Kind3D)
}

///|
fn World::build(kind : Kind, count : Int32) -> World {
  match kind {
    Flat(kind) => World2D(world=build_2d(kind, count), kind~)
    Solid(kind) => World3D(world=build_3d(kind, count), kind~)
  }
}

///|
/// One frame of a fingerprint: the scene's input, and then a step.
fn World::advance(self : World, frame : Int32) -> Unit {
  match self {
    World2D(world~, kind~) as w => w.world = drive_2d(world, kind, frame)
    World3D(world~, kind~) as w => w.world = drive_3d(world, kind, frame)
  }
  self.step()
}

///|
fn World::step(self : World) -> Unit {
  match self {
    World2D(world~, ..) => world.step(dt)
    World3D(world~, ..) => world.step(dt)
  }
}

///|
fn World::contact_count(self : World) -> Int32 {
  match self {
    World2D(world~, ..) => world.contact_cache.length()
    World3D(world~, ..) => world.contact_cache.length()
  }
}

///|
fn World::sleeping_count(self : World) -> Int32 {
  match self {
    World2D(world~, ..) => world.bodies.filter(b => b.is_sleeping).length()
    World3D(world~, ..) => world.bodies.filter(b => b.is_sleeping).length()
  }
}

///|
fn World::state_hash(self : World) -> UInt64 {
  match self {
    World2D(world~, ..) => hash_2d(world)
    World3D(world~, ..) => hash_3d(world)
  }
}

///|
/// A benchmark iteration: put the bodies back to where they are now, and step.
fn World::reset_and_step(self : World) -> () -> Unit {
  match self {
    World2D(world~, ..) => {
      let start = world.bodies.copy()
      () => {
        for i in 0..<start.length() {
          world.bodies[i] = start[i]
        }
        world.step(dt)
      }
    }
    World3D(world~, ..) => {
      let start = world.bodies.copy()
      () => {
        for i in 0..<start.length() {
          world.bodies[i] = start[i]
        }
        world.step(dt)
      }
    }
  }
}

///|
let radius : Double = 0.5

///|
let pile_spacing : Double = 0.98

///|
let pile_jitter : Double = 0.02

///|
let scatter_spacing : Double = 8.0

///|
let chain_link : Double = 3.0

///|
let resting_spacing : Double = 2.0

///|
let static_id : Int32 = 1_000_000

///|
/// The LCG of `core/physics2d/bench_fixtures.mbt`, which is private to that package.
struct Jitter {
  mut state : UInt32
}

///|
fn Jitter::next_signed(self : Jitter) -> Double {
  self.state = self.state * 1664525 + 1013904223
  ((self.state >> 8) & 0xFFFFFF).reinterpret_as_int().to_double() / 8388608.0 -
  1.0
}

///|
fn grid_columns(count : Int32) -> Int32 {
  let mut columns = 1
  while columns * columns < count {
    columns += 1
  }
  columns
}
