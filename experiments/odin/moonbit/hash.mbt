///|
let hash_start : UInt64 = 0xcbf29ce484222325UL

///|
/// FNV-1a over 64-bit words, with the high half folded back so that exponent bits count.
fn mix(h : UInt64, word : UInt64) -> UInt64 {
  let h = (h ^ word) * 0x100000001b3UL
  h ^ (h >> 32)
}

///|
fn mix_int(h : UInt64, value : Int32) -> UInt64 {
  mix(h, value.to_int64().reinterpret_as_uint64())
}

///|
fn mix_bool(h : UInt64, value : Bool) -> UInt64 {
  mix_int(h, if value { 1 } else { 0 })
}

///|
fn mix_all(h : UInt64, values : ArrayView[Double]) -> UInt64 {
  let mut h = h
  for value in values {
    h = mix(h, value.reinterpret_as_uint64())
  }
  h
}

///|
/// Every bit of the state a frame leaves behind.
fn hash_2d(world : @physics2d.PhysicsWorld2D) -> UInt64 {
  let mut h = hash_start
  for body in world.bodies {
    h = mix_all(h, [
      body.position.x,
      body.position.y,
      body.velocity.x,
      body.velocity.y,
      body.angle,
      body.angular_velocity,
      body.sleep_timer,
      if body.is_sleeping {
        1.0
      } else {
        0.0
      },
    ])
  }
  h
}

///|
/// Besides the state of the bodies, this covers what a ray and a sphere make of them.
fn hash_3d(world : @physics3d.PhysicsWorld) -> UInt64 {
  let mut h = hash_start
  let eye = vec3(-3.0, 2.5, 7.0)
  for body in world.bodies {
    h = mix_all(h, [
      body.position.x,
      body.position.y,
      body.position.z,
      body.velocity.x,
      body.velocity.y,
      body.velocity.z,
      body.rotation.x,
      body.rotation.y,
      body.rotation.z,
      body.rotation.w,
      body.angular_velocity.x,
      body.angular_velocity.y,
      body.angular_velocity.z,
      body.sleep_timer,
      if body.is_sleeping {
        1.0
      } else {
        0.0
      },
    ])
    let target = body.position.add(vec3(0.2, 0.25, 0.1))
    let inside = body.position.add(vec3(0.05, 0.1, 0.02))
    let rays = [
      @collision3d.Ray::new(eye, target.sub(eye)),
      @collision3d.Ray::new(inside, vec3(0.3, 1.0, 0.2)),
    ]
    for ray in rays {
      let hit = body.raycast(ray)
      if hit.hit {
        h = mix_all(h, [hit.distance, hit.point.x, hit.point.y, hit.point.z])
      }
    }
    let near = body.position.add(vec3(0.5, 0.4, 0.3))
    let touches = body.intersects_sphere(@collision3d.Sphere::new(near, 0.3))
    h = mix_all(h, [if touches { 1.0 } else { 0.0 }])
  }
  h
}

///|
fn hex(value : UInt64) -> String {
  value.to_string(radix=16).pad_start(16, '0')
}
