///|
pub fn PhysicsWorld2D::new(
  gravity : @vector.Vec2,
  broadphase_cell_size : Double,
  solver_config~ : SolverConfig2D = SolverConfig2D::default(),
) -> PhysicsWorld2D {
  {
    bodies: [],
    gravity,
    broadphase: SpatialHashGrid2D::new(broadphase_cell_size),
    solver_config,
    contact_cache: ContactCache2D::new(),
    velocity_state: VelocityState2D::new(),
    body_index: BodyIndex2D::new(),
    joints_distance: [],
    joints_revolute: [],
    last_gravity: gravity,
  }
}

///|
pub fn PhysicsWorld2D::add_body(
  self : PhysicsWorld2D,
  body : RigidBody2D,
) -> Unit {
  self.bodies.push(body)
}

///|
pub fn PhysicsWorld2D::get_body(
  self : PhysicsWorld2D,
  id : Int32,
) -> RigidBody2D? {
  self.body_index.ensure(self.bodies)
  let index = self.body_index.find(id)
  if index < 0 {
    None
  } else {
    Some(self.bodies[index])
  }
}

///|
pub fn PhysicsWorld2D::body_count(self : PhysicsWorld2D) -> Int32 {
  self.bodies.length()
}

///|
pub fn PhysicsWorld2D::apply_force(
  self : PhysicsWorld2D,
  body_id : Int32,
  force : @vector.Vec2,
) -> Unit {
  for i = 0; i < self.bodies.length(); i = i + 1 {
    if self.bodies[i].id == body_id {
      self.bodies[i] = self.bodies[i].apply_force(force)
      break
    }
  }
}

///|
pub fn PhysicsWorld2D::apply_impulse(
  self : PhysicsWorld2D,
  body_id : Int32,
  impulse : @vector.Vec2,
) -> Unit {
  for i = 0; i < self.bodies.length(); i = i + 1 {
    if self.bodies[i].id == body_id {
      self.bodies[i] = self.bodies[i].apply_impulse(impulse)
      break
    }
  }
}

///|
pub fn PhysicsWorld2D::add_distance_joint(
  self : PhysicsWorld2D,
  joint : DistanceJoint2D,
) -> Unit {
  self.joints_distance.push(joint)
}

///|
pub fn PhysicsWorld2D::add_revolute_joint(
  self : PhysicsWorld2D,
  joint : RevoluteJoint2D,
) -> Unit {
  self.joints_revolute.push(joint)
}

///|
let sleep_velocity_threshold : Double = 0.5

///|
let sleep_angular_threshold : Double = 0.2

///|
let sleep_time_threshold : Double = 0.5 // seconds at rest before sleeping

///|
/// Union-Find for island detection.
fn uf_find(parent : Array[Int32], i : Int32) -> Int32 {
  let mut x = i
  // Path compression loop (no recursion to avoid stack issues)
  for ;; {
    if parent[x] == x {
      break x
    }
    parent[x] = parent[parent[x]]
    x = parent[x]
  }
}

///|
fn uf_union(
  parent : Array[Int32],
  rank : Array[Int32],
  a : Int32,
  b : Int32,
) -> Unit {
  let ra = uf_find(parent, a)
  let rb = uf_find(parent, b)
  if ra == rb {
    return
  }
  if rank[ra] < rank[rb] {
    parent[ra] = rb
  } else if rank[ra] > rank[rb] {
    parent[rb] = ra
  } else {
    parent[rb] = ra
    rank[ra] = rank[ra] + 1
  }
}

///|
/// Phase 1: rebuild the broadphase from current body AABBs and return the
/// candidate pairs.
///
/// `step` and `world_bench.mbt` both call this, so the benchmark can never
/// drift away from the shipped pipeline.
fn PhysicsWorld2D::phase_broadphase_pairs(self : PhysicsWorld2D) -> Int32 {
  let body_count = self.bodies.length()
  self.broadphase.clear()
  for i = 0; i < body_count; i = i + 1 {
    self.broadphase.insert(i, self.bodies[i].world_aabb())
  }
  // Returns a count and leaves the pairs in the grid's pooled columns; the
  // tuple-returning `get_pairs` stays for callers outside the step path.
  self.broadphase.get_pairs_into()
}

///|
/// Phase 2: narrowphase over the candidate pairs.
///
/// Kept separate from the constraint precompute so a benchmark can price
/// collision detection without the solver setup behind it.
///
/// Note: avoid `continue` in for-loop due to MoonBit JS codegen bug
fn PhysicsWorld2D::phase_narrowphase(
  self : PhysicsWorld2D,
  pair_count : Int32,
) -> Array[(Int32, Int32, Contact2D)] {
  let raw_contacts : Array[(Int32, Int32, Contact2D)] = Array(
    capacity=pair_count,
  )
  let pair_id_a = self.broadphase.pair_id_a
  let pair_id_b = self.broadphase.pair_id_b
  for p = 0; p < pair_count; p = p + 1 {
    let idx_a = pair_id_a[p]
    let idx_b = pair_id_b[p]
    let body_a = self.bodies[idx_a]
    let body_b = self.bodies[idx_b]
    if body_a.inv_mass >= 1.0e-12 || body_b.inv_mass >= 1.0e-12 {
      match generate_contact2d(body_a, body_b) {
        Some(contact) => raw_contacts.push((idx_a, idx_b, contact))
        None => ()
      }
    }
  }
  raw_contacts
}

///|
/// Phase 3: constraint precompute plus warm starting from the previous frame's
/// impulse cache.
///
/// Warm starting applies impulses to `self.bodies`, so this phase mutates the
/// world as well as returning the constraints.
fn PhysicsWorld2D::phase_contact_constraints(
  self : PhysicsWorld2D,
  raw_contacts : Array[(Int32, Int32, Contact2D)],
  sub_dt : Double,
) -> Array[ContactConstraint2D] {
  let config = self.solver_config
  let constraints : Array[ContactConstraint2D] = Array(
    capacity=raw_contacts.length(),
  )
  for c = 0; c < raw_contacts.length(); c = c + 1 {
    let (idx_a, idx_b, contact) = raw_contacts[c]
    let body_a = self.bodies[idx_a]
    let body_b = self.bodies[idx_b]
    let constraint = precompute_constraint2d(
      body_a,
      body_b,
      idx_a,
      idx_b,
      contact,
      config.contact_hertz,
      config.contact_damping_ratio,
      sub_dt,
    )
    // Warm starting: look up cached impulses from previous frame
    let cached = self.contact_cache.find(body_a.id, body_b.id)
    if cached >= 0 {
      let cache = self.contact_cache
      // Check normal similarity (dot > 0.9 means similar direction)
      let dot = cache.normal_x[cached] * contact.normal.x +
        cache.normal_y[cached] * contact.normal.y
      if dot > 0.9 {
        // Apply warm start impulses (scaled down slightly for stability)
        let warm_factor = 0.8
        let jn = cache.normal_impulse[cached] * warm_factor
        let jt = cache.tangent_impulse[cached] * warm_factor
        // `acc_jn` / `acc_jt` are the constraint's only mutable fields, so assign
        // them rather than rebuilding the struct.
        constraint.acc_jn = jn
        constraint.acc_jt = jt
        if jn.abs() > 1.0e-15 || jt.abs() > 1.0e-15 {
          // Expanded to scalars: this built three structs and five `Vec2` per
          // cached contact to add one vector to two velocities. Grouping
          // preserved -- `n.scale(jn).add(t.scale(jt))` is `n.x * jn + t.x * jt`,
          // with `scale(inv_mass)` applied after.
          let n = contact.normal
          let tx = -n.y
          let ty = n.x
          let ix = n.x * jn + tx * jt
          let iy = n.y * jn + ty * jt
          let ba = self.bodies[idx_a]
          let ima = body_a.inv_mass
          self.bodies[idx_a] = {
            ..ba,
            velocity: @vector.Vec2::new(
              ba.velocity.x + ix * ima,
              ba.velocity.y + iy * ima,
            ),
            angular_velocity: ba.angular_velocity +
            (constraint.r_a.x * iy - constraint.r_a.y * ix) * body_a.inv_inertia,
          }
          let bb = self.bodies[idx_b]
          let imb = body_b.inv_mass
          self.bodies[idx_b] = {
            ..bb,
            velocity: @vector.Vec2::new(
              bb.velocity.x - ix * imb,
              bb.velocity.y - iy * imb,
            ),
            angular_velocity: bb.angular_velocity -
            (constraint.r_b.x * iy - constraint.r_b.y * ix) * body_b.inv_inertia,
          }
        }
      }
    }
    constraints.push(constraint)
  }
  constraints
}

///|
/// Phase 3b: precompute the joint constraints for this frame.
fn PhysicsWorld2D::phase_joint_constraints(
  self : PhysicsWorld2D,
  sub_dt : Double,
) -> (Array[DistanceJointConstraint2D], Array[RevoluteJointConstraint2D]) {
  self.body_index.ensure(self.bodies)
  let dist_constraints : Array[DistanceJointConstraint2D] = Array(
    capacity=self.joints_distance.length(),
  )
  for j = 0; j < self.joints_distance.length(); j = j + 1 {
    match
      precompute_distance_joint(
        self.joints_distance[j],
        self.bodies,
        self.body_index,
        sub_dt,
      ) {
      Some(c) => dist_constraints.push(c)
      None => ()
    }
  }
  let rev_constraints : Array[RevoluteJointConstraint2D] = Array(
    capacity=self.joints_revolute.length(),
  )
  for j = 0; j < self.joints_revolute.length(); j = j + 1 {
    match
      precompute_revolute_joint(
        self.joints_revolute[j],
        self.bodies,
        self.body_index,
        sub_dt,
      ) {
      Some(c) => rev_constraints.push(c)
      None => ()
    }
  }
  (dist_constraints, rev_constraints)
}

///|
/// Phase 4a: integrate velocities for one substep.
fn PhysicsWorld2D::phase_integrate_velocities(
  self : PhysicsWorld2D,
  vel : VelocityState2D,
  sub_dt : Double,
) -> Unit {
  let gravity = self.gravity
  let body_count = self.bodies.length()
  for i = 0; i < body_count; i = i + 1 {
    let body = self.bodies[i]
    if body.is_dynamic() && !body.is_sleeping {
      let force = body.force
      let inv_mass = body.inv_mass
      let accel_x = gravity.x + force.x * inv_mass
      let accel_y = gravity.y + force.y * inv_mass
      let linear_decay = 1.0 - body.linear_damping * sub_dt
      vel.vx[i] = (vel.vx[i] + accel_x * sub_dt) * linear_decay
      vel.vy[i] = (vel.vy[i] + accel_y * sub_dt) * linear_decay
      let angular_accel = body.torque * body.inv_inertia
      vel.w[i] = (vel.w[i] + angular_accel * sub_dt) *
        (1.0 - body.angular_damping * sub_dt)
    }
  }
}

///|
/// Phase 4b: relaxation over contacts and joints for one substep.
fn PhysicsWorld2D::phase_solve_velocities(
  self : PhysicsWorld2D,
  constraints : Array[ContactConstraint2D],
  dist_constraints : Array[DistanceJointConstraint2D],
  rev_constraints : Array[RevoluteJointConstraint2D],
  vel : VelocityState2D,
  iterations : Int32,
  use_bias~ : Bool = true,
) -> Unit {
  // Velocities live in `vel` for the whole substep loop, so this pass neither
  // loads nor stores -- it allocates nothing at all. Positions and masses are
  // still read straight from the bodies; neither changes here.
  for _iter = 0; _iter < iterations; _iter = _iter + 1 {
    for ci = 0; ci < constraints.length(); ci = ci + 1 {
      solve_constraint2d(constraints, ci, self.bodies, vel, use_bias)
    }
    for di = 0; di < dist_constraints.length(); di = di + 1 {
      solve_distance_joint(dist_constraints, di, self.bodies, vel, use_bias)
    }
    for ri = 0; ri < rev_constraints.length(); ri = ri + 1 {
      solve_revolute_joint(rev_constraints, ri, self.bodies, vel, use_bias)
    }
  }
}

///|
/// Phase 4c: integrate positions for one substep, taking the CCD path for
/// bullet bodies.
fn PhysicsWorld2D::phase_integrate_positions(
  self : PhysicsWorld2D,
  vel : VelocityState2D,
  sub_dt : Double,
) -> Unit {
  let body_count = self.bodies.length()
  for i = 0; i < body_count; i = i + 1 {
    let body = self.bodies[i]
    if body.is_dynamic() && !body.is_sleeping {
      // Velocity comes from the buffer; the body's own copy is a substep stale
      // by now. The `RigidBody2D` rebuild stays -- position and angle do change
      // here -- but the two `Vec2` that scaled and added velocity do not.
      let vx = vel.vx[i]
      let vy = vel.vy[i]
      let w = vel.w[i]
      let position = body.position
      if body.is_bullet {
        match ccd_sweep_body(i, self.bodies, vel, sub_dt) {
          Some(toi) => {
            // Advance only to TOI (with small margin)
            let safe_toi = if toi > 0.01 { toi * 0.95 } else { 0.0 }
            let step_dt = sub_dt * safe_toi
            self.bodies[i] = {
              ..body,
              position: @vector.Vec2::new(
                position.x + vx * step_dt,
                position.y + vy * step_dt,
              ),
              angle: body.angle + w * sub_dt * safe_toi,
            }
          }
          None =>
            self.bodies[i] = {
              ..body,
              position: @vector.Vec2::new(
                position.x + vx * sub_dt,
                position.y + vy * sub_dt,
              ),
              angle: body.angle + w * sub_dt,
            }
        }
      } else {
        self.bodies[i] = {
          ..body,
          position: @vector.Vec2::new(
            position.x + vx * sub_dt,
            position.y + vy * sub_dt,
          ),
          angle: body.angle + w * sub_dt,
        }
      }
    }
  }
}

///|
/// Phase 5: publish this frame's accumulated impulses for next frame's warm
/// start.
fn PhysicsWorld2D::phase_save_contact_cache(
  self : PhysicsWorld2D,
  constraints : Array[ContactConstraint2D],
) -> Unit {
  // Rebuilt in place. This used to build a second `Map` and copy it into the
  // first, so every contact paid two `Int64` key constructions, two hashes and
  // two inserts, plus a manifold, a points array and a `ManifoldPoint`.
  self.contact_cache.clear()
  for c = 0; c < constraints.length(); c = c + 1 {
    let con = constraints[c]
    self.contact_cache.store(
      self.bodies[con.idx_a].id,
      self.bodies[con.idx_b].id,
      con.contact.normal,
      con.acc_jn,
      con.acc_jt,
    )
  }
}

///|
/// Phase 6: clear the per-frame force accumulators.
fn PhysicsWorld2D::phase_clear_forces(self : PhysicsWorld2D) -> Unit {
  for i = 0; i < self.bodies.length(); i = i + 1 {
    let body = self.bodies[i]
    if body.is_dynamic() {
      self.bodies[i] = { ..body, force: @vector.Vec2::zero(), torque: 0.0, }
    }
  }
}

///|
/// `{ ..world, gravity }` is how a game turns gravity, and says nothing to the
/// bodies that fell asleep under the old one.
fn PhysicsWorld2D::wake_on_new_gravity(self : PhysicsWorld2D) -> Unit {
  let (gravity, last) = (self.gravity, self.last_gravity)
  if gravity.x == last.x && gravity.y == last.y {
    return
  }
  self.last_gravity = gravity
  for i, body in self.bodies {
    if body.is_dynamic() {
      self.bodies[i] = body.wake()
    }
  }
}

///|
/// Phase 7: advance sleep timers, then sleep or wake whole contact islands.
/// The union-find pass is skipped entirely when no body is asleep and none has
/// been at rest long enough to fall asleep -- the 3D shape, and the same
/// argument: with no candidate, every island containing a dynamic body comes out
/// `false`, and with nothing asleep the apply loop then writes nothing. So on a
/// moving scene this is one pass over the bodies and no island bookkeeping at
/// all.
fn PhysicsWorld2D::phase_update_sleep(
  self : PhysicsWorld2D,
  constraints : Array[ContactConstraint2D],
  dt : Double,
) -> Unit {
  let n = self.bodies.length()
  if n == 0 {
    return
  }
  let mut has_sleeping_body = false
  let mut has_sleep_candidate = false
  // Update sleep timers per body
  for i = 0; i < n; i = i + 1 {
    let body = self.bodies[i]
    if body.is_dynamic() {
      if body.is_sleeping {
        has_sleeping_body = true
      }
      let speed = body.velocity.length()
      let angular_speed = body.angular_velocity.abs()
      if speed < sleep_velocity_threshold &&
        angular_speed < sleep_angular_threshold {
        let sleep_timer = body.sleep_timer + dt
        if sleep_timer >= sleep_time_threshold {
          has_sleep_candidate = true
        }
        self.bodies[i] = { ..body, sleep_timer, }
      } else {
        // Wake up if moving
        self.bodies[i] = { ..body, is_sleeping: false, sleep_timer: 0.0, }
      }
    }
  }
  if !has_sleeping_body && !has_sleep_candidate {
    return
  }
  // Build Union-Find for islands from active contacts
  let parent : Array[Int32] = Array::make(n, 0)
  let rank : Array[Int32] = Array::make(n, 0)
  for i = 0; i < n; i = i + 1 {
    parent[i] = i
  }
  for c = 0; c < constraints.length(); c = c + 1 {
    let con = constraints[c]
    uf_union(parent, rank, con.idx_a, con.idx_b)
  }
  // Check islands: if ALL dynamic bodies in an island are sleepy, put them to sleep
  // If ANY body in an island is awake/active, wake the whole island
  //
  // Indexed by island root rather than hashed: this was a `Map[Int, Bool]` built
  // from scratch every frame, with a lookup and an insert per dynamic body and
  // another lookup per body in the apply loop. Roots are body indices, so an
  // array of `n` covers them exactly. Entries for indices that are not roots are
  // never read, and every dynamic body's own root is written before the apply
  // loop reads it, so `true` is the safe initial value -- the same value the
  // `None` arm gave the first body of each island.
  let island_can_sleep : Array[Bool] = Array::make(n, true)
  for i = 0; i < n; i = i + 1 {
    let body = self.bodies[i]
    if body.is_dynamic() {
      let root = uf_find(parent, i)
      island_can_sleep[root] = island_can_sleep[root] &&
        body.sleep_timer >= sleep_time_threshold
    }
  }
  // Apply sleep/wake per island
  for i = 0; i < n; i = i + 1 {
    let body = self.bodies[i]
    if body.is_dynamic() {
      let root = uf_find(parent, i)
      if island_can_sleep[root] {
        if !body.is_sleeping {
          self.bodies[i] = {
            ..body,
            is_sleeping: true,
            velocity: @vector.Vec2::zero(),
            angular_velocity: 0.0,
          }
        }
      } else if body.is_sleeping {
        self.bodies[i] = { ..body, is_sleeping: false, sleep_timer: 0.0, }
      }
    }
  }
}

///|
/// Advances the world by `dt` seconds and drops the forces applied since the
/// last step. With a `dt` of 0, as in a paused game, it does only the latter:
/// the bodies and the contact cache stay as they are.
pub fn PhysicsWorld2D::step(self : PhysicsWorld2D, dt : Double) -> Unit {
  if dt == 0.0 {
    // The soft constraints divide by `dt`. Solving them here would leave NaN in
    // the contact cache, and the next step would warm start the bodies with it.
    self.phase_clear_forces()
    return
  }
  let config = self.solver_config
  let substeps = config.substeps
  let sub_dt = dt / substeps.to_double()
  self.wake_on_new_gravity()
  let pairs = self.phase_broadphase_pairs()
  let raw_contacts = self.phase_narrowphase(pairs)
  let constraints = self.phase_contact_constraints(raw_contacts, sub_dt)
  let (dist_constraints, rev_constraints) = self.phase_joint_constraints(sub_dt)
  // One load in, one store out, for the whole substep loop -- the 3D shape, see
  // `physics3d/world.mbt`. Ordering is load-bearing the same way: the
  // constraint and joint precomputes above read velocity off the bodies, so the
  // load comes after them, and `phase_update_sleep` below reads it off the
  // bodies, so the store comes before that.
  let vel = self.velocity_state
  let relax_iterations = config.relax_iterations
  vel.load(self.bodies)
  for s in 0..<substeps {
    self.phase_integrate_velocities(vel, sub_dt)
    self.phase_solve_velocities(
      constraints,
      dist_constraints,
      rev_constraints,
      vel,
      config.velocity_iterations,
    )
    self.phase_integrate_positions(vel, sub_dt)
    if s + 1 < substeps || relax_iterations > 0 {
      for i, c in rev_constraints {
        rev_constraints[i] = turn_revolute_joint(c, self.bodies)
      }
    }
    // Relaxation: the biased pass above had to inject velocity to push overlap
    // out, and that velocity is still in the buffer. Solving the same
    // constraints rigidly takes it back out. Off by default.
    if relax_iterations > 0 {
      self.phase_solve_velocities(
        constraints,
        dist_constraints,
        rev_constraints,
        vel,
        relax_iterations,
        use_bias=false,
      )
    }
  }
  vel.store(self.bodies)
  self.phase_save_contact_cache(constraints)
  self.phase_clear_forces()
  self.phase_update_sleep(constraints, dt)
}
