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
/// Every bit of the state a frame leaves behind.
fn hash_world(world : @physics2d.PhysicsWorld2D) -> UInt64 {
  let mut h = hash_start
  for body in world.bodies {
    for
      value in [
        body.position.x,
        body.position.y,
        body.velocity.x,
        body.velocity.y,
        body.angle,
        body.angular_velocity,
        body.sleep_timer,
      ] {
      h = mix(h, value.reinterpret_as_uint64())
    }
    h = mix_bool(h, body.is_sleeping)
  }
  h
}

///|
fn sleeping_count(world : @physics2d.PhysicsWorld2D) -> Int32 {
  let mut count = 0
  for body in world.bodies {
    if body.is_sleeping {
      count += 1
    }
  }
  count
}

///|
fn hex(value : UInt64) -> String {
  value.to_string(radix=16).pad_start(16, '0')
}
