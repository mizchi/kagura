// ============================================================
// IK & Animation State Machine Demo
// ============================================================
// 1. Two-Bone IK: 3-bone arm tracking a circling target
// 2. FABRIK: 6-bone tentacle tracking a separate target
// 3. AnimationStateMachine3D: idle↔walk with crossfade

///|
let screen_w : Int32 = 640

///|
let screen_h : Int32 = 480

///|
let arm_bone_length : Double = 0.8

///|
let tentacle_bones : Int32 = 6

///|
let tentacle_bone_len : Double = 0.5

///|
let tentacle_radius : Double = 0.08

// ============================================================
// A chain of bones along +Y with one box between neighbors
// ============================================================

///|
struct BoneChain {
  skeleton : @skeleton3d.Skeleton
  mesh : @mesh3d.Mesh3D
  skin : @skeleton3d.SkinData
  packed_vertex_data : Array[Double]
  poses : Array[@transform3d.Transform3D]
}

///|
/// `radius` gives half the width of the box that ends at a bone.
fn BoneChain::new(
  names : Array[String],
  bone_length : Double,
  radius : (Int32) -> Double,
) -> BoneChain {
  let skeleton = @skeleton3d.Skeleton::from_rest_pose(
    names.mapi((i, name) => {
      name,
      parent: i - 1,
      local_transform: @transform3d.Transform3D::from_position(
        @math3d.Vec3::new(0.0, if i == 0 { 0.0 } else { bone_length }, 0.0),
      ),
    }),
  )
  let verts : Array[Double] = []
  let indices : Array[Int32] = []
  let joint_indices : Array[Int32] = []
  let weights : Array[Double] = []
  let count = Ref(0)
  for bone in 1..<names.length() {
    let r = radius(bone)
    let y0 = (bone - 1).to_double() * bone_length
    @procedural3d.append_box_segment(
      verts,
      indices,
      joint_indices,
      weights,
      count,
      -r,
      y0,
      -r,
      r,
      y0 + bone_length,
      r,
      bone - 1,
      bone,
    )
  }
  // A joint turns with half of each neighbor. Following one bone alone would
  // flatten the boxes at a sharp bend.
  for vertex in 0..<count.val {
    let bone = joint_indices[vertex * 4]
    if bone > 0 {
      joint_indices[vertex * 4 + 1] = bone - 1
      weights[vertex * 4] = 0.5
      weights[vertex * 4 + 1] = 0.5
    }
  }
  let mesh = @mesh3d.Mesh3D::new(verts, indices)
  let skin : @skeleton3d.SkinData = {
    joint_indices,
    weights,
    vertex_count: count.val,
  }
  {
    skeleton,
    mesh,
    skin,
    packed_vertex_data: @skeleton3d.build_skinned_vertex_data(mesh, skin),
    poses: skeleton.bones.map(bone => bone.local_transform),
  }
}

///|
fn BoneChain::rest(self : BoneChain) -> Unit {
  for i, bone in self.skeleton.bones {
    self.poses[i] = bone.local_transform
  }
}

///|
fn BoneChain::take(
  self : BoneChain,
  poses : Array[@transform3d.Transform3D],
) -> Unit {
  for i in 0..<self.poses.length() {
    self.poses[i] = poses[i]
  }
}

///|
/// The mesh stays at rest; the vertex shader bends it with the bones.
fn BoneChain::object(
  self : BoneChain,
  position : @math3d.Vec3,
  color : @math3d.Vec4,
) -> @scene3d.Object3D {
  let world = self.skeleton.compute_world_transforms(self.poses)
  @scene3d.object3d(
    mesh=self.mesh,
    position~,
    color~,
    skinning=Some(
      @scene3d.SkinningState::new_with_packed(
        self.skin,
        self.skeleton.compute_skinning_matrices(world),
        self.packed_vertex_data,
      ),
    ),
  )
}

// ============================================================
// Build idle/walk animation clips
// ============================================================

///|
fn build_idle_clip() -> @animation3d.AnimationClip {
  let channels : Array[@animation3d.AnimChannel] = [
    {
      node_index: 0,
      target: @animation3d.Translation,
      interpolation: @animation3d.Linear,
      times: [0.0, 1.0, 2.0],
      values: [0.0, 0.0, 0.0, 0.0, 0.05, 0.0, 0.0, 0.0, 0.0],
    },
  ]
  { name: "idle", channels, duration: 2.0, }
}

///|
fn build_walk_clip() -> @animation3d.AnimationClip {
  let channels : Array[@animation3d.AnimChannel] = [
    {
      node_index: 0,
      target: @animation3d.Translation,
      interpolation: @animation3d.Linear,
      times: [0.0, 0.5, 1.0],
      values: [0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0],
    },
  ]
  { name: "walk", channels, duration: 1.0, }
}

// ============================================================
// DemoState
// ============================================================

///|
struct DemoState {
  // Two-bone IK arm
  arm : BoneChain
  // FABRIK tentacle
  tentacle : BoneChain
  // Animation state machine
  state_machine : @animation3d.AnimationStateMachine3D
  sm_poses : Array[@transform3d.Transform3D]
  // Rendering
  cube_mesh : @mesh3d.Mesh3D
  ground_mesh : @mesh3d.Mesh3D
  mut camera : @camera3d.OrbitCamera
  lighting : @light3d.LightingEnvironment
  input : @inpututil.InputHelper
  shader3d : @gfx.ShaderHandle
  shader3d_skinned : @gfx.ShaderHandle
  mut frame : Int32
  mut time : Double
}

///|
fn DemoState::new() -> DemoState {
  let camera = @camera3d.OrbitCamera::new(
    @math3d.Vec3::new(0.0, 1.0, 0.0),
    5.0,
    0.4,
    0.5,
    @math.PI / 4.0,
    screen_w.to_double() / screen_h.to_double(),
    0.1,
    100.0,
  )
  let lighting = @light3d.LightingEnvironment::new(
    @light3d.DirectionalLight::new(
      @math3d.Vec3::new(-0.5, -1.0, -0.3),
      @math3d.Vec3::new(1.0, 1.0, 1.0),
      1.0,
    ),
    @light3d.AmbientLight::new(@math3d.Vec3::new(1.0, 1.0, 1.0), 0.3),
  )
  let arm = BoneChain::new(["shoulder", "elbow", "hand"], arm_bone_length, _ => {
    0.15
  })
  let tentacle = BoneChain::new(
    Array::makei(tentacle_bones, i => "t_\{i}"),
    tentacle_bone_len,
    bone => {
      let taper = 1.0 - bone.to_double() / tentacle_bones.to_double() * 0.6
      tentacle_radius * taper
    },
  )
  // Animation state machine
  let clips : Map[String, @animation3d.AnimationClip] = Map([])
  clips["idle"] = build_idle_clip()
  clips["walk"] = build_walk_clip()
  let transitions : Array[@animation3d.AnimTransition3D] = [
    {
      from_state: "idle",
      to_state: "walk",
      trigger: "move",
      blend_duration: 0.5,
    },
    {
      from_state: "walk",
      to_state: "idle",
      trigger: "stop",
      blend_duration: 0.5,
    },
  ]
  let state_machine = @animation3d.AnimationStateMachine3D::new(
    clips, transitions, "idle",
  )
  let sm_poses : Array[@transform3d.Transform3D] = [
    @transform3d.Transform3D::new(),
  ]
  {
    arm,
    tentacle,
    state_machine,
    sm_poses,
    cube_mesh: @mesh3d.Mesh3D::cube(0.5),
    ground_mesh: @mesh3d.Mesh3D::plane(16.0, 16.0),
    camera,
    lighting,
    input: @inpututil.new_input_helper(),
    shader3d: @gfx.new_shader_handle(10, @draw3d.shader3d_lit_untextured_wgsl()),
    shader3d_skinned: @gfx.new_shader_handle(
      11,
      @draw3d.shader3d_lit_skinned_wgsl(),
    ),
    frame: 0,
    time: 0.0,
  }
}

///|
fn DemoState::update(self : DemoState, snapshot : @core.InputSnapshot) -> Unit {
  @inpututil.update_input_helper(self.input, snapshot)
  self.frame = self.frame + 1
  self.time = self.time + 1.0 / 60.0
  self.camera = self.camera.orbit(0.003, 0.0)
  let dt = 1.0 / 60.0
  // -- Two-Bone IK: target circles at close range to force visible bending --
  // arm total length = 2 * 0.8 = 1.6, target at ~0.8 to force ~90° bend
  let ik_target = @math3d.Vec3::new(
    @math.cos(self.time * 0.8) * 0.6,
    0.6 + @math.sin(self.time * 0.5) * 0.3,
    @math.sin(self.time * 0.6) * 0.4,
  )
  self.arm.rest()
  let ik_result = @ik3d.solve_two_bone_ik({
    skeleton: self.arm.skeleton,
    local_poses: self.arm.poses,
    upper_bone: 0,
    lower_bone: 1,
    end_bone: 2,
    target: ik_target,
    pole_target: None,
  })
  self.arm.take(ik_result.local_poses)
  // -- FABRIK: tentacle target moves in skeleton-local space --
  // Total tentacle length = 5 * 0.5 = 2.5
  let fab_target = @math3d.Vec3::new(
    @math.sin(self.time * 0.8) * 1.0,
    1.5 + @math.cos(self.time * 1.2) * 0.8,
    @math.sin(self.time * 0.5) * 0.5,
  )
  self.tentacle.rest()
  let fab_result = @ik3d.solve_fabrik({
    skeleton: self.tentacle.skeleton,
    local_poses: self.tentacle.poses,
    chain: Array::makei(tentacle_bones, i => i),
    target: fab_target,
    tolerance: 0.01,
    max_iterations: 10,
  })
  self.tentacle.take(fab_result.local_poses)
  // -- Animation State Machine: toggle idle/walk every 3 seconds --
  let cycle = (self.time / 3.0).to_int() % 2
  if cycle == 0 && self.state_machine.current_state_name() == "walk" {
    let _ = self.state_machine.trigger("stop")
  } else if cycle == 1 && self.state_machine.current_state_name() == "idle" {
    let _ = self.state_machine.trigger("move")
  }
  self.state_machine.update(dt)
  let sm_node_poses = self.state_machine.sample()
  self.sm_poses[0] = @transform3d.Transform3D::new()
  @animation3d.apply_node_poses(self.sm_poses, sm_node_poses)
}

///|
fn DemoState::draw(
  self : DemoState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  // The cube moves with the state machine.
  let sm_pos = self.sm_poses[0].position
  let named = [
    (
      "arm",
      self.arm.object(
        @math3d.Vec3::new(-1.5, 0.0, 0.0),
        @math3d.Vec4::new(0.3, 0.5, 0.9, 1.0),
      ),
    ),
    (
      "tentacle",
      self.tentacle.object(
        @math3d.Vec3::new(1.5, 0.0, 0.0),
        @math3d.Vec4::new(0.2, 0.8, 0.4, 1.0),
      ),
    ),
    (
      "cube",
      @scene3d.object3d(
        mesh=self.cube_mesh,
        position=@math3d.Vec3::new(sm_pos.x, 0.25 + sm_pos.y, sm_pos.z - 3.0),
        color=@math3d.Vec4::new(0.8, 0.3, 0.6, 1.0),
      ),
    ),
    (
      "ground",
      @scene3d.object3d(
        mesh=self.ground_mesh,
        position=@math3d.Vec3::new(0.0, -0.05, 0.0),
        color=@math3d.Vec4::new(0.4, 0.5, 0.35, 1.0),
        sort_bias=100.0,
      ),
    ),
  ]
  let camera = @devtools3d.view_camera(self.camera.to_camera3d())
  let drawn = @scene3d.DrawnScene::new(camera)
  for entry in named {
    let (name, object) = entry
    drawn.add_object(name, object)
  }
  drawn.publish()
  let scene = @scene3d.scene3d(
    objects=named.map(entry => entry.1),
    camera~,
    lighting=self.lighting,
  )
  @renderer3d.render_scene3d_to_dst(
    scene,
    ctx.dst,
    self.shader3d,
    ctx.screen_w,
    ctx.screen_h,
    shader3d_skinned=Some(self.shader3d_skinned),
  )
}
