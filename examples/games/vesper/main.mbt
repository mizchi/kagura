///|
/// Web glue is confined to relative pointer motion, sub-frame clicks, HUD and sound.
extern "js" fn install(
  tap : (String) -> Unit,
  look : (Double, Double) -> Unit,
) -> Unit =
  #| async (tap,look) => {
  #|   // Studio remaps local resources via fetch, including blob-backed modules.
  #|   const response = await fetch("assets/host.mjs");
  #|   if (!response.ok) throw Error("VESPER host: " + response.status);
  #|   const url = URL.createObjectURL(new Blob([await response.text()], {type:"text/javascript"}));
  #|   try { (await import(url)).install(tap,look); } finally { URL.revokeObjectURL(url); }
  #| }

///|
extern "js" fn present(view : String) -> Unit =
  #| s => globalThis.vesper?.present(JSON.parse(s))

///|
extern "js" fn sound(name : String) -> Unit =
  #| s => globalThis.vesper?.sound(s)

///|
extern "js" fn now() -> Double =
  #| () => performance.now()

///|
priv struct App {
  mut duel : @sim.Duel
  mut shield : ShieldMotion
  flow : @scene_flow.Flow
  mut pad : Bool
  mut last : Double
  mut debt : Double
  mut dx : Double
  mut dy : Double
  taps : Array[String]
  mut previous : Array[Int32]
  sky : @mesh3d.Mesh3D
  scene : Scenery
  hero : Rig
  boss : Rig
  glow : Batch
  sky_shader : @gfx.ShaderHandle
  fx_shader : @gfx.ShaderHandle
  shader : @gfx.ShaderHandle
}

///|
fn main {
  @hooks.install("#app")
  let sky = @draw3d.sky_mesh()
  @hooks.register_static_geometry(sky.vertex_data, sky.indices)
  let a : App = {
    duel: @sim.new_duel(),
    shield: lowered(),
    flow: try! @scene_flow.Flow::from_definition(@flow.definition()),
    pad: false,
    last: now(),
    debt: 0,
    dx: 0,
    dy: 0,
    taps: [],
    previous: [],
    sky,
    scene: scenery(),
    hero: rig(false),
    boss: rig(true),
    glow: batch(beam_mesh(Light)),
    sky_shader: @gfx.new_shader_handle(701, grain + "\n" + firmament),
    fx_shader: @gfx.new_shader_handle(703, @fx3d.shader_wgsl),
    shader: @gfx.new_shader_handle(702, grain + "\n" + chancel),
  }
  // Glows add up, so one must not hide another.
  @hooks.set_shader_raster_state(a.fx_shader.id, depth_write=false)
  install(fn(k) { a.taps.push(k) }, fn(x, y) {
    a.dx += x
    a.dy += y
  })
  @engine.run(
    update=fn(snapshot) { a.update(snapshot) },
    draw=fn(ctx) { a.draw(ctx) },
    width=1280,
    height=720,
    title="VESPER",
    canvas="#app",
  )
}

///|
fn App::transition(self : App, event : String) -> Unit {
  let ticket = try! self.flow.send(event)
  ignore(self.flow.commit(ticket))
}

///|
/// Input edges stay queued across frames on displays faster than 60 Hz.
fn App::update(self : App, input : @core.InputSnapshot) -> Unit {
  let time = now()
  self.debt += ((time - self.last) * 0.06).clamp(min=0, max=6)
  self.last = time
  if self.debt < 1 {
    return
  }
  let keys = input.pressed_keys
  let mouse = input.pressed_mouse_buttons
  let pad = input.gamepads.get(0)
  let buttons = match pad {
    Some(p) => p.pressed_buttons
    None => []
  }
  let axes = match pad {
    Some(p) => p.axes
    None => []
  }
  fn stick(i : Int32) -> Double {
    let value = axes.get(i).unwrap_or(0.0)
    if value.abs() < 0.18 {
      0.0
    } else {
      value
    }
  }
  fn tap(code : String, id : Int32) -> Bool {
    self.taps.contains(code) ||
    (buttons.contains(id) && !self.previous.contains(id))
  }
  fn key(pos : Int32, neg : Int32) -> Double {
    (if keys.contains(pos) { 1.0 } else { 0.0 }) -
    (if keys.contains(neg) { 1.0 } else { 0.0 })
  }
  if buttons.length() > 0 || stick(0) != 0 || stick(1) != 0 {
    self.pad = true
  }
  if self.taps.length() > 0 || keys.length() > 0 || pad is None {
    self.pad = false
  }
  if self.taps.contains("blur") {
    if self.flow.current() == "duel" && self.duel.awake {
      self.transition("pause")
    }
  } else if self.duel.finished() &&
    (tap("Enter", 0) || self.taps.contains("KeyR")) {
    self.transition("retry")
    self.duel = @sim.new_duel()
    self.shield = lowered()
    self.taps.clear()
    self.previous = buttons
  } else if !self.duel.finished() &&
    (tap("KeyH", 9) || self.taps.contains("Escape")) {
    self.transition(
      if self.flow.current() == "guide" {
        "resume"
      } else {
        "pause"
      },
    )
  }
  let action : @sim.Action? = if tap("KeyR", 2) {
    Some(Heal)
  } else if tap("KeyF", 0) {
    Some(Leap)
  } else if tap("KeyE", 6) {
    Some(Cast)
  } else if tap("KeyK", 7) || self.taps.contains("StrongClick") {
    Some(PowerAttack)
  } else if tap("KeyJ", 5) || self.taps.contains("Mouse0") {
    Some(Attack)
  } else {
    None
  }
  let mut first = true
  while self.debt >= 1 {
    if self.flow.current() != "guide" {
      let controls : @sim.Input = {
        right: key(68, 65) + stick(0),
        forward: key(87, 83) - stick(1),
        yaw: (key(39, 37) + stick(2)) * 0.046 + self.dx * 0.0033,
        pitch: (key(40, 38) + stick(3)) * 0.033 + self.dy * 0.0029,
        lock: first && (tap("KeyQ", 11) || self.taps.contains("Mouse1")),
        evade: keys.contains(32) ||
        buttons.contains(1) ||
        (first && self.taps.contains("Space")),
        block: keys.contains(76) ||
        mouse.contains(2) ||
        buttons.contains(4) ||
        (first && (self.taps.contains("Mouse2") || self.taps.contains("KeyL"))),
        action: if first {
          action
        } else {
          None
        },
      }
      self.duel.step(controls, sound)
      self.shield = self.shield.advance(self.duel)
      if self.flow.current() == "duel" && self.duel.finished() {
        self.transition(if self.duel.hero.hp == 0 { "lose" } else { "win" })
      }
    }
    self.dx = 0
    self.dy = 0
    self.debt -= 1
    first = false
  }
  self.previous = buttons
  self.taps.clear()
}

///|
#derive(ToJson)
priv struct Hud {
  tick : Int32
  hp : Int32
  max_hp : Int32
  max_boss : Int32
  stamina : Double
  focus : Int32
  flasks : Int32
  yaw : Double
  bearing : Double
  locked : Bool
  awake : Bool
  boss : Int32
  poise : Int32
  exposed : Bool
  target_x : Double
  target_y : Double
  x : Double
  z : Double
  hurt : Int32
  paused : Bool
  pad : Bool
  motion : String
  enemy : String
}

///|
fn label(motion : @sim.Move) -> String {
  match motion {
    Cut(n) => "cut\{n}"
    Heavy => "heavy"
    Flare => "flare"
    Roll => "roll"
    Drink => "drink"
    Guarding => "guard"
    Stagger => "stagger"
    Jump => "jump"
    Ready => "ready"
    Sweep => "sweep"
    Crush => "crush"
    Lunge => "lunge"
    Fallen => "fallen"
  }
}

///|
fn App::hud(self : App, vp : Mat4) -> Unit {
  let g = self.duel
  let p = g.hero
  let b = g.warden
  let clip = vp.mul_vec4(@math3d.Vec4::from_vec3(b.pos.add(v(0, 2.18, 0)), 1))
  let hud : Hud = {
    tick: g.ticks,
    hp: p.hp,
    max_hp: @sim.Vitality,
    max_boss: @sim.BossHp,
    stamina: g.stamina,
    focus: g.focus,
    flasks: g.flasks,
    yaw: g.yaw,
    bearing: @sim.wrap(@sim.heading(b.pos.sub(p.pos)) - g.yaw),
    locked: g.locked && clip.w > 0.01,
    awake: g.awake,
    boss: b.hp,
    poise: g.stagger,
    exposed: b.motion == Stagger,
    target_x: 0.5 + clip.x / clip.w.max(0.01) * 0.5,
    target_y: 0.5 - clip.y / clip.w.max(0.01) * 0.5,
    x: p.pos.x,
    z: p.pos.z,
    hurt: p.flash,
    paused: self.flow.current() == "guide",
    pad: self.pad,
    motion: label(p.motion),
    enemy: label(b.motion),
  }
  present(@json.ToJson::to_json(hud).stringify())
}
