// One additive pass shared by all trails, floating ash and impact sparks.
// Positions remain in world space, so terrain depth and camera orbit apply.

///|
struct Embers {
  vertices : Array[Double]
  indices : Array[Int32]
  right : @math3d.Vec3
  up : @math3d.Vec3
}

///|
fn Embers::new(view : @math3d.Mat4) -> Embers {
  let m = view.elements
  {
    vertices: [],
    indices: [],
    right: @math3d.Vec3::new(m[0], m[4], m[8]),
    up: @math3d.Vec3::new(m[1], m[5], m[9]),
  }
}

///|
let ember_shader : @gfx.ShaderHandle = {
  let source =
    #|struct Uniforms { mvp:mat4x4<f32> };
    #|@group(0) @binding(0) var<uniform> u:Uniforms;
    #|struct In { @location(0) p:vec3<f32>, @location(1) color:vec3<f32>, @location(2) uv:vec2<f32> };
    #|struct Out { @builtin(position) p:vec4<f32>, @location(0) color:vec3<f32>, @location(1) uv:vec2<f32> };
    #|@vertex fn vs_main(v:In)->Out {
    #|  var o:Out; o.p=u.mvp*vec4(v.p,1.); o.color=v.color; o.uv=v.uv; return o;
    #|}
    #|@fragment fn fs_main(v:Out)->@location(0) vec4<f32>{
    #|  let r=dot(v.uv,v.uv);
    #|  let light=max(0.,1.-r)/(1.+7.*r);
    #|  if light<0.025 {discard;}
    #|  return vec4(v.color,light*light);
    #|}
  @gfx.new_shader_handle(122, source)
}

///|
fn Embers::sprite(
  self : Embers,
  center : @math3d.Vec3,
  dx : @math3d.Vec3,
  dy : @math3d.Vec3,
  color : @math3d.Vec3,
) -> Unit {
  let first = self.vertices.length() / 8
  if first >= 8192 {
    return
  }
  fn vertex(x : Double, y : Double) -> Unit {
    let v = self.vertices
    v.push(center.x + dx.x * x + dy.x * y)
    v.push(center.y + dx.y * x + dy.y * y)
    v.push(center.z + dx.z * x + dy.z * y)
    v.push(color.x)
    v.push(color.y)
    v.push(color.z)
    v.push(x)
    v.push(y)
  }
  vertex(-1.0, -1.0)
  vertex(1.0, -1.0)
  vertex(1.0, 1.0)
  vertex(-1.0, 1.0)
  self.indices.append([first, first + 1, first + 2, first, first + 2, first + 3])
}

///|
fn Embers::glow(
  self : Embers,
  p : @math3d.Vec3,
  size : Double,
  color : @math3d.Vec3,
) -> Unit {
  self.sprite(p, self.right.scale(size), self.up.scale(size), color)
}

///|
fn Embers::streak(
  self : Embers,
  p : @math3d.Vec3,
  direction : @math3d.Vec3,
  width : Double,
  color : @math3d.Vec3,
) -> Unit {
  let side = self.right
    .scale(-direction.dot(self.up))
    .add(self.up.scale(direction.dot(self.right)))
  if side.dot(side) < 0.000001 {
    return
  }
  self.sprite(p, direction, side.normalize().scale(width), color)
}

///|
let cinders : @math3d.Vec3 = @math3d.Vec3::new(1.0, 0.38, 0.059)

///|
let frost_light : @math3d.Vec3 = @math3d.Vec3::new(0.12, 0.55, 1.0)

///|
fn Embers::burst(
  self : Embers,
  p : @math3d.Vec3,
  color : @math3d.Vec3,
  radius : Double,
  progress : Double,
  count : Int32,
) -> Unit {
  let fade = 1.0 - progress
  let flash = fade * fade * fade
  self.glow(p, radius * 1.65, color.scale(1.2 * flash))
  self.glow(p, radius * 0.68, @math3d.Vec3::new(2.8, 2.4, 2.0).scale(flash))
  self.sprite(
    p,
    self.right.scale(radius * 1.7),
    self.up.scale(0.085),
    color.scale(2.4 * flash),
  )
  for i in 0..<count {
    let a = i.to_double() * 2.39996
    let seed = ((i * 79 + 11) % 61).to_double() / 61.0
    let t = progress * (0.82 + 0.48 * seed)
    if t >= 1.0 {
      continue
    }
    let speed = radius * (0.45 + 0.64 * seed)
    let dx = @math.cos(a) * speed
    let dz = @math.sin(a) * speed
    let lift = 0.45 + (i * 31 % 11).to_double() * 0.20
    let pos = p.add(@math3d.Vec3::new(dx * t, lift * t - 2.3 * t * t, dz * t))
    let velocity = @math3d.Vec3::new(dx, lift - 4.6 * t, dz)
    let intensity = fade * (0.54 + seed) * 0.76
    self.streak(
      pos,
      velocity.scale(0.21 * fade),
      0.048,
      color.scale(2.8 * intensity),
    )
    if i % 3 == 0 {
      self.glow(pos, 0.34, color.scale(0.63 * intensity))
    }
  }
}

///|
/// Trace the outside edge of the retained blade mesh, leading with the tip.
fn Embers::slash(
  self : Embers,
  origin : @math3d.Vec3,
  phase : Double,
  radius : Double,
  side : Double,
  over : Bool,
  tint : @math3d.Vec3,
  power : Double,
) -> Unit {
  for j in 0..<33 {
    let u = j.to_double() / 32.0
    let a = if over { phase } else { phase + (0.5 - u) * 2.5 * side }
    let pitch = if over { (u - 0.5) * 2.0 } else { 0.0 }
    let reach = @math.cos(pitch) * radius
    let dy = if over {
      hunter_overhead_height + @math.sin(pitch) * radius
    } else {
      hunter_sweep_height
    }
    let point = origin.add(
      @math3d.Vec3::new(@math.cos(a) * reach, dy, @math.sin(a) * reach),
    )
    let strength = power * (1.0 - u)
    self.glow(point, 0.53, tint.scale(0.93 * strength))
    self.glow(
      point,
      0.19,
      @math3d.Vec3::new(1.0, 0.92, 0.69).scale(strength * 1.3),
    )
  }
}

///|
fn GameState::push_embers(
  self : GameState,
  camera : @camera3d.Camera3D,
  dst : @gfx.ImageHandle,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  if self.motion_preview {
    return
  }
  let e = Embers::new(camera.view_matrix())
  let player = self.world.player
  let time = self.world.frame_count.to_double() / 60.0
  let waypoint = if self.world.journey.on_road() {
    Some(self.world.journey.beacon())
  } else {
    self.world.atlas.map(atlas => @game.world_waypoint_position(atlas.current))
  }
  if waypoint is Some((x, z)) && self.world.authored_scene is None {
    if (x - player.x).abs() < tile_size * 22.0 &&
      (z - player.y).abs() < tile_size * 22.0 {
      let center = self.effect_position(x, z, 0.0)
      let pulse = 0.82 + 0.18 * @math.sin(time * 2.8)
      let crest = center.add(@math3d.Vec3::new(0.0, 2.25, 0.0))
      e.glow(crest, 1.36, cinders.scale(pulse))
      e.glow(crest, 0.32, @math3d.Vec3::new(1.8, 1.4, 0.52))
      for i in 0..<36 {
        let a = i.to_double() * 2.4 + time * 0.165
        let t = ((time * 32.0).to_int() + i * 83) % 120
        let f = t.to_double() / 120.0
        let pos = center.add(
          @math3d.Vec3::new(
            @math.cos(a) * 1.53,
            0.12 + f * 1.44,
            @math.sin(a) * 1.53,
          ),
        )
        e.sprite(
          pos,
          e.right.scale(0.043),
          e.up.scale(0.096),
          cinders.scale((1.0 - f) * 2.1),
        )
        e.glow(pos, 0.32, cinders.scale((1.0 - f) * 0.42))
      }
    }
  }
  let origin = self.effect_position(player.x, player.y, 0.0)
  let channel = self.world.arts.whirlwind
  if channel.active {
    let radius = self.world.whirlwind_radius() / tile_size
    let phase = player.facing_angle -
      channel.frame.to_double() /
      @game.whirlwind_cycle_frames.to_double() *
      @math.PI *
      2.0
    for i in 0..<2 {
      e.slash(
        origin,
        phase + i.to_double() * @math.PI,
        radius * (1.0 - i.to_double() * 0.2),
        1.0,
        false,
        frost_light,
        0.34,
      )
    }
  } else if self.character.anim_state == Attacking &&
    self.character.weapon.kind == @game.Cleaver {
    let frame = self.character.action_time * 60.0
    let contact = self.character.cleaver_combo.profile().windup.to_double()
    let t = (frame - contact + 2.0) / 7.0
    if t >= 0.0 && t < 1.0 {
      let over = self.character.cleaver_combo == @game.Finisher
      let side = self.character.attack_side
      let phase = if over {
        player.facing_angle
      } else {
        player.facing_angle + (t - 0.5) * side * 2.0
      }
      e.slash(
        origin,
        phase,
        @game.Cleaver.profile().reach / tile_size,
        side,
        over,
        cinders,
        (1.0 - t) * 1.15,
      )
    }
  }
  for v in self.combat_visuals {
    let p = self.effect_position(v.end_x, v.end_y, 0.62)
    match v.kind {
      Melee =>
        if v.hits > 0 {
          e.burst(p, cinders, 1.33 * v.radius, v.age.to_double() / 12.0, 22)
        }
      Block(perfect) =>
        e.burst(
          p,
          if perfect {
            frost_light
          } else {
            cinders
          },
          1.6,
          v.age.to_double() / 16.0,
          14,
        )
      Bolt => {
        let a = self.effect_position(v.x, v.y, 0.68)
        let line = p.sub(a)
        for j in 0..<15 {
          let t = j.to_double() / 15.0
          let pt = a.add(line.scale(t))
          e.glow(
            pt,
            0.78,
            frost_light.scale(0.48 * (1.0 - v.age.to_double() / 18.0)),
          )
        }
        e.burst(p, frost_light, 1.3, v.age.to_double() / 18.0, 11)
      }
      Impact(kind) => {
        let cool = kind == @game.AstralBlast
        let color = if cool { frost_light } else { cinders }
        let t = v.age.to_double() / 30.0
        let radius = v.radius / tile_size
        if kind == @game.WhirlwindCut || kind == @game.DashCut {
          continue
        }
        e.burst(p, color, radius, t, 56)
        if cool {
          let dy = @math3d.Vec3::new(0.0, 3.4, 0.0)
          e.sprite(
            p.add(dy.scale(0.46)),
            e.right.scale(0.67),
            dy,
            color.scale(1.7 * (1.0 - t) * (1.0 - t)),
          )
        }
        for i in 0..<30 {
          let a = i.to_double() * @math.PI / 15.0
          let d = radius * (1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t))
          let pos = self.effect_position(
            v.x + @math.cos(a) * d * tile_size,
            v.y + @math.sin(a) * d * tile_size,
            0.22,
          )
          e.glow(pos, 0.65, color.scale(0.75 * (1.0 - t)))
        }
      }
    }
  }
  for proj in self.world.projectiles {
    if !proj.alive {
      continue
    }
    let arc = if proj.kind == @game.HomingMissile {
      @math.sin(
        (proj.age.to_double() / @game.homing_missile_arc_frames.to_double()).min(
          1.0,
        ) *
        @math.PI,
      ) *
      0.82
    } else {
      0.0
    }
    let p = self.effect_position(
      proj.x,
      proj.y,
      if proj.kind == @game.HomingMissile {
        0.24 + arc
      } else {
        0.34
      },
    )
    let color = if !proj.is_player {
      @math3d.Vec3::new(1.0, 0.064, 0.014)
    } else {
      match proj.kind {
        @game.HomingMissile => frost_light
        @game.Arrow => @math3d.Vec3::new(0.46, 1.0, 0.74)
        _ => cinders
      }
    }
    e.glow(p, 0.94, color.scale(0.92))
    e.glow(p, 0.35, @math3d.Vec3::new(2.0, 1.8, 1.3))
    let velocity = @math3d.Vec3::new(proj.vx, 0.0, proj.vy)
    if velocity.dot(velocity) > 0.0001 {
      let trail = velocity.normalize()
      for j in 1..<7 {
        let f = j.to_double() / 7.0
        let q = p.sub(trail.scale(1.28 * f))
        e.streak(q, trail.scale(0.45), 0.095, color.scale((1.0 - f) * 1.6))
        e.glow(q, 0.45, color.scale((1.0 - f) * 0.28))
      }
    }
  }
  if e.indices.is_empty() {
    return
  }
  cmds.push(
    @draw3d.new_particle_draw_command(
      dst,
      ember_shader,
      @gfx.new_dst_region(0, 0, screen_w, screen_h, e.indices.length()),
      0,
      ember_shader.id,
      self.world.frame_count,
      @gfx.BlendMode::from_int(2),
      e.vertices,
      e.indices,
      camera.view_projection_matrix(),
      [],
    ),
  )
}
