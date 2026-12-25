// ============================================================
// Skeletal Animation Demo - Swaying Tentacles
// ============================================================

///|
let screen_w : Int32 = 640

///|
let screen_h : Int32 = 480

///|
let num_bones : Int32 = 6

///|
let bone_length : Double = 0.5

///|
let tentacle_radius : Double = 0.12

///|
let anim_duration : Double = 4.0

///|
let num_keyframes : Int32 = 32

// ============================================================
// Tentacle data structure
// ============================================================

///|
struct Tentacle {
  skeleton : @skeleton3d.Skeleton
  bind_mesh : @mesh3d.Mesh3D
  skin_data : @skeleton3d.SkinData
  packed_vertex_data : Array[Double]
  player : @animation3d.AnimationPlayer
  base_position : @math3d.Vec3
  color : @math3d.Vec4
  // Per-bone local poses (mutated each frame)
  local_poses : Array[@transform3d.Transform3D]
}

// ============================================================
// Build skeleton: linear chain from root upward
// ============================================================

///|
fn build_tentacle_skeleton() -> @skeleton3d.Skeleton {
  @skeleton3d.Skeleton::from_rest_pose(
    Array::makei(num_bones, i => {
      name: if i == 0 {
        "root"
      } else {
        "bone_\{i}"
      },
      parent: i - 1,
      local_transform: @transform3d.Transform3D::from_position(
        @math3d.Vec3::new(0.0, if i == 0 { 0.0 } else { bone_length }, 0.0),
      ),
    }),
  )
}

// ============================================================
// Build mesh: one box per bone, narrower toward the tip
// ============================================================

///|
fn build_tentacle_mesh() -> (@mesh3d.Mesh3D, @skeleton3d.SkinData) {
  let verts : Array[Double] = []
  let indices : Array[Int32] = []
  let joint_indices : Array[Int32] = []
  let weights : Array[Double] = []
  let count = Ref(0)
  // The root bone has no length. Each box follows its bone at the top and the
  // bone below at the bottom, so neighbors stay connected when they bend.
  for bone in 1..<num_bones {
    let taper = 1.0 - bone.to_double() / num_bones.to_double() * 0.6
    let r = tentacle_radius * taper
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
  (
    @mesh3d.Mesh3D::new(verts, indices),
    { joint_indices, weights, vertex_count: count.val, },
  )
}

// ============================================================
// Build animation: sine wave Z-rotation per bone
// ============================================================

///|
fn build_tentacle_animation(
  phase_offset : Double,
) -> @animation3d.AnimationClip {
  let channels : Array[@animation3d.AnimChannel] = []
  for bone_i in 1..<num_bones {
    let times : Array[Double] = []
    let values : Array[Double] = []
    let amplitude = 0.3 * bone_i.to_double() / (num_bones - 1).to_double()
    let freq = 2.0 * @math.PI / anim_duration
    for k in 0..<num_keyframes {
      let t = k.to_double() / (num_keyframes - 1).to_double() * anim_duration
      times.push(t)
      let angle = amplitude *
        @math.sin(t * freq + phase_offset + bone_i.to_double() * 0.5)
      // Z-axis rotation quaternion: (0, 0, sin(a/2), cos(a/2))
      let half = angle / 2.0
      let sx = @math.sin(half)
      let cx = @math.cos(half)
      values.push(0.0) // x
      values.push(0.0) // y
      values.push(sx) // z
      values.push(cx) // w
    }
    channels.push({
      node_index: bone_i,
      target: @animation3d.Rotation,
      interpolation: @animation3d.Linear,
      times,
      values,
    })
  }
  { name: "tentacle_wave", channels, duration: anim_duration, }
}

// ============================================================
// Create a Tentacle
// ============================================================

///|
fn create_tentacle(
  position : @math3d.Vec3,
  color : @math3d.Vec4,
  phase : Double,
) -> Tentacle {
  let skeleton = build_tentacle_skeleton()
  let (bind_mesh, skin_data) = build_tentacle_mesh()
  let packed_vertex_data = @skeleton3d.build_skinned_vertex_data(
    bind_mesh, skin_data,
  )
  let clip = build_tentacle_animation(phase)
  let player = @animation3d.AnimationPlayer::new(clip)
  // Initialize local poses from bone rest transforms
  let local_poses : Array[@transform3d.Transform3D] = []
  for i in 0..<num_bones {
    local_poses.push(skeleton.bones[i].local_transform)
  }
  {
    skeleton,
    bind_mesh,
    skin_data,
    packed_vertex_data,
    player,
    base_position: position,
    color,
    local_poses,
  }
}

// ============================================================
// Compute skinning matrices for the current frame
// ============================================================

///|
fn compute_tentacle_skinning_matrices(t : Tentacle) -> Array[@math3d.Mat4] {
  // Reset local poses to rest
  for i in 0..<num_bones {
    t.local_poses[i] = t.skeleton.bones[i].local_transform
  }
  @animation3d.apply_node_poses(t.local_poses, t.player.sample())
  // Compute world transforms and skinning matrices
  let world_transforms = t.skeleton.compute_world_transforms(t.local_poses)
  t.skeleton.compute_skinning_matrices(world_transforms)
}

// ============================================================
// DemoState
// ============================================================

///|
struct DemoState {
  tentacles : Array[Tentacle]
  ground_mesh : @mesh3d.Mesh3D
  mut camera : @camera3d.OrbitCamera
  lighting : @light3d.LightingEnvironment
  input : @inpututil.InputHelper
  shader3d : @gfx.ShaderHandle
  shader3d_skinned : @gfx.ShaderHandle
  mut frame : Int32
}

///|
fn DemoState::new() -> DemoState {
  let camera = @camera3d.OrbitCamera::new(
    @math3d.Vec3::new(0.0, 1.0, 0.0),
    6.0,
    0.3,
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
  let tentacles : Array[Tentacle] = [
    create_tentacle(
      @math3d.Vec3::new(0.0, 0.0, 0.0),
      @math3d.Vec4::new(0.2, 0.8, 0.3, 1.0),
      0.0,
    ),
    create_tentacle(
      @math3d.Vec3::new(-1.5, 0.0, -0.5),
      @math3d.Vec4::new(0.8, 0.3, 0.2, 1.0),
      2.0,
    ),
    create_tentacle(
      @math3d.Vec3::new(1.5, 0.0, 0.5),
      @math3d.Vec4::new(0.3, 0.4, 0.9, 1.0),
      4.0,
    ),
  ]
  {
    tentacles,
    ground_mesh: @mesh3d.Mesh3D::plane(12.0, 12.0),
    camera,
    lighting,
    input: @inpututil.new_input_helper(),
    shader3d: @gfx.new_shader_handle(10, @draw3d.shader3d_lit_untextured_wgsl()),
    shader3d_skinned: @gfx.new_shader_handle(
      11,
      @draw3d.shader3d_lit_skinned_wgsl(),
    ),
    frame: 0,
  }
}

///|
fn DemoState::update(self : DemoState, snapshot : @core.InputSnapshot) -> Unit {
  @inpututil.update_input_helper(self.input, snapshot)
  self.frame = self.frame + 1
  self.camera = self.camera.orbit(0.003, 0.0)
  let dt = 1.0 / 60.0
  for t in self.tentacles {
    t.player.update(dt)
  }
}

///|
fn DemoState::draw(
  self : DemoState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  let objects : Array[@scene3d.Object3D] = []
  // Render each tentacle
  for t in self.tentacles {
    let skinning_matrices = compute_tentacle_skinning_matrices(t)
    objects.push(
      @scene3d.object3d(
        mesh=t.bind_mesh,
        position=t.base_position,
        color=t.color,
        skinning=Some(
          @scene3d.SkinningState::new_with_packed(
            t.skin_data,
            skinning_matrices,
            t.packed_vertex_data,
          ),
        ),
      ),
    )
  }
  // Ground plane
  objects.push(
    @scene3d.object3d(
      mesh=self.ground_mesh,
      position=@math3d.Vec3::new(0.0, -0.05, 0.0),
      color=@math3d.Vec4::new(0.4, 0.5, 0.35, 1.0),
      sort_bias=100.0,
    ),
  )
  let camera = @devtools3d.view_camera(self.camera.to_camera3d())
  let drawn = @scene3d.DrawnScene::new(camera)
  let ground = objects.length() - 1
  for i, object in objects {
    if i == ground {
      drawn.add_object("ground", object)
    } else {
      drawn.add_object("tentacles", object, id=i)
    }
  }
  drawn.publish()
  let scene = @scene3d.scene3d(objects~, camera~, lighting=self.lighting)
  @renderer3d.render_scene3d_to_dst(
    scene,
    ctx.dst,
    self.shader3d,
    ctx.screen_w,
    ctx.screen_h,
    shader3d_skinned=Some(self.shader3d_skinned),
  )
}
