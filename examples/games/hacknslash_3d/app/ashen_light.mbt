// World coordinates are in tiles here. The combat model stays in game units.
// Pack once per frame; all terrain batches, including adjoining regions, share it.

///|
struct GroundLight {
  x : Double
  z : Double
  radius : Double
  strength : Double
}

///|
fn CombatVisual::ground_light(self : CombatVisual) -> GroundLight? {
  let (reach, peak, life) = match self.kind {
    Melee =>
      if self.hits == 0 {
        return None
      } else {
        (1.9 * self.radius, 0.81, 12)
      }
    Bolt => (2.5, -1.1, 18)
    Block(perfect) => (2.2, if perfect { -1.4 } else { 0.6 }, 16)
    Impact(kind) =>
      match kind {
        FlameBlast => (self.radius / tile_size + 1.3, 1.7, 30)
        AstralBlast => (self.radius / tile_size + 1.5, -2.2, 30)
        WhirlwindCut => (self.radius / tile_size, -0.2, 12)
        DashCut => (2.8, 0.9, 14)
      }
  }
  let remaining = 1.0 - self.age.to_double() / life.to_double()
  if remaining <= 0.0 {
    return None
  }
  Some({
    x: self.end_x / tile_size,
    z: self.end_y / tile_size,
    radius: reach,
    strength: peak * remaining * remaining,
  })
}

///|
fn GameState::prepare_ground_light(self : GameState) -> Unit {
  let words = self.ground_uniforms
  words.clear()
  fn write(x : Double, z : Double, r : Double, v : Double) -> Unit {
    words.push(Float::from_double(x).reinterpret_as_int())
    words.push(Float::from_double(z).reinterpret_as_int())
    words.push(Float::from_double(r).reinterpret_as_int())
    words.push(Float::from_double(v).reinterpret_as_int())
  }
  let p = self.world.player
  let time = (self.world.frame_count % 216000).to_double() / 60.0
  if self.world.atlas is Some(atlas) &&
    !self.motion_preview &&
    self.world.authored_scene is None {
    let (wx, wy) = @game.world_waypoint_position(atlas.current)
    write(wx / tile_size, wy / tile_size, time, 1.0)
  } else {
    write(0.0, 0.0, time, 0.0)
  }
  for i = self.combat_visuals.length() - 1
      i >= 0 && words.length() < 20
      i = i - 1 {
    if self.combat_visuals[i].ground_light() is Some(l) {
      write(l.x, l.z, l.radius, l.strength)
    }
  }
  while words.length() < 20 {
    write(0.0, 0.0, 1.0, 0.0)
  }
  write(p.x / tile_size, p.y / tile_size, 0.54, 1.0)
  for e in self.world.enemies {
    if words.length() >= 68 {
      break
    }
    if !e.alive ||
      (e.x - p.x).abs() > 12.0 * tile_size ||
      (e.y - p.y).abs() > 12.0 * tile_size {
      continue
    }
    write(
      e.x / tile_size,
      e.y / tile_size,
      0.28 + e.size * 0.51 / tile_size,
      1.0,
    )
  }
  while words.length() < 68 {
    write(0.0, 0.0, 1.0, 0.0)
  }
}

///|
/// The same world-space noise shades masonry and wet earth across chunk seams.
fn ashen_ground_wgsl() -> String {
  let source =
    #|fn ash_hash(p:vec2<f32>)->f32 {
    #|  var q=fract(p.xyx*vec3(0.1031,0.1030,0.0973));
    #|  q+=dot(q,q.yzx+33.33);
    #|  return fract((q.x+q.y)*q.z);
    #|}
    #|fn ash_noise(p:vec2<f32>)->f32 {
    #|  let i=floor(p); let f=fract(p); let t=f*f*(3.-2.*f);
    #|  return mix(mix(ash_hash(i),ash_hash(i+vec2(1.,0.)),t.x),
    #|    mix(ash_hash(i+vec2(0.,1.)),ash_hash(i+1.),t.x),t.y);
    #|}
    #|fn ash_surface(p:vec3<f32>, n:vec3<f32>, albedo:vec3<f32>, mat:u32, kind:u32)->vec3<f32> {
    #|  let uv=p.xz+u.focus.yw+vec2(0.39,-0.21)*p.y;
    #|  let away=length(p.xz-u.focus.xz);
    #|  let pools=ash_noise(uv*.49);
    #|  let earth=ash_noise(uv*3.25);
    #|  let chips=ash_noise(uv*17.5);
    #|  let grit=ash_hash(floor(uv*52.));
    #|  let rock=chips*.36+earth*.54+grit*.10;
    #|  var base=mix(albedo,vec3(dot(albedo,vec3(.27,.57,.16))),.36);
    #|  let floorTile=kind==1u && n.y>.55;
    #|  if floorTile && (mat<=2u || mat==13u || mat==14u || mat==22u) {
    #|    let track=mat==2u || mat==13u || mat==14u;
    #|    let path=mix(vec3(.066,.084,.082),vec3(.196,.162,.133),smoothstep(.2,.78,rock+select(-.17,.095,track)));
    #|    let shale=vec2(uv.x+uv.y*.23,uv.y-uv.x*.23)*vec2(1.3,1.96)+(earth-.5)*.24+(chips-.5)*.09;
    #|    let brick=shale+vec2(ash_hash(vec2(0.,floor(shale.y))),0.);
    #|    let edge=abs(fract(brick)-.5);
    #|    let gap=.5-max(edge.x,edge.y);
    #|    let seam=smoothstep(.0,.055,gap);
    #|    let grain=ash_hash(floor(brick));
    #|    let exposed=smoothstep(.42,.73,pools*.50+rock*.50+select(-.18,.10,track));
    #|    base=mix(path,base,.21)*mix(1.,.24+seam*(.54+.54*grain),exposed);
    #|    base+=vec3(.072,.065,.053)*exposed*smoothstep(.025,.055,gap)*(1.-smoothstep(.055,.091,gap))*chips;
    #|    base+=vec3(.18,.125,.054)*smoothstep(.75,.96,rock)*grit;
    #|  }
    #|  let key=max(0.,dot(n,normalize(-u.light_dir.xyz)));
    #|  let wet=pow(max(0.,rock-.21),4.)*pools;
    #|  let canopy=ash_noise(uv*.28+vec2(1.5,-1.5));
    #|  let shaft=smoothstep(.23,.86,canopy*.6+pools*.4);
    #|  let eye=normalize(u.occlusion.eye.xyz-p);
    #|  let rim=pow(max(0.,1.-abs(dot(n,eye))),3.);
    #|  let moon=vec3(.65,.83,1.12);
    #|  var color=base*(.44+rock*1.23)*(.26+key*.88)*moon*(.41+shaft*.90);
    #|  color+=moon*(.016*rim+.16*wet)*key;
    #|  if mat==19u {
    #|    let ripple=ash_noise(uv*vec2(3.,13.)+vec2(0.,u.hearth.z*.37));
    #|    color=mix(vec3(.009,.033,.043),vec3(.044,.133,.16),pools)+moon*.26*pow(ripple,9.);
    #|  }
    #|  if mat==8u { color+=vec3(1.8,.50,.061); }
    #|  let r=length(p.xz-u.hearth.xy);
    #|  let fire=u.hearth.w*(.93+.07*sin(u.hearth.z*4.7))*exp(-.36*r*r);
    #|  let oil=exp(-.24*away*away);
    #|  let rough=base*(.23+rock*1.65)+vec3(.035);
    #|  color+=rough*vec3(1.,.51,.19)*(.55*oil+.93*fire);
    #|  for(var i=0u;i<4u;i++) {
    #|    let fx=u.flares[i];
    #|    let d=clamp(1.-length(p.xz-fx.xy)/fx.z,0.,1.);
    #|    let hue=select(vec3(.17,.55,1.),vec3(1.,.32,.055),fx.w>0.);
    #|    color+=(rough+.06)*hue*(2.8*d*d*abs(fx.w));
    #|  }
    #|  if floorTile {
    #|    var dark=0.;
    #|    for(var i=0u;i<12u;i++){
    #|      let a=u.actors[i];
    #|      if a.w<=0. { break; }
    #|      let delta=(p.xz-a.xy)/a.z;
    #|      let shade=delta-vec2(.31,.44);
    #|      dark=max(dark, .63*max(0.,1.-dot(delta,delta))+.41*max(0.,1.-.44*dot(shade,shade)));
    #|    }
    #|    color*=1.-min(.94,dark);
    #|  }
    #|  let haze=smoothstep(6.,32.,away);
    #|  return mix(color,vec3(.042,.064,.078),haze*.82);
    #|}
  source
}
