///|
/// One bone's swing around a model-space axis:
/// `rest + swing * sin(2π * time / duration - lag)`, in degrees.
priv struct Swing {
  bone : String
  axis : @math3d.Vec3
  rest : Double
  swing : Double
  lag : Double
}

///|
fn swing(
  bone : String,
  axis : @math3d.Vec3,
  amount : Double,
  rest~ : Double = 0.0,
  lag~ : Double = 0.0,
) -> Swing {
  { bone, axis, rest, swing: amount, lag, }
}

///|
/// The auto-rigger has no stock motion for dragons, so the demo flaps the wings
/// itself. Every dragon it rigs has the same bone names; the model faces +Z, so
/// the wings turn around Z and the outer bones follow later.
fn dragon_swings() -> Array[Swing] {
  let x = @math3d.Vec3::new(1.0, 0.0, 0.0)
  let y = @math3d.Vec3::new(0.0, 1.0, 0.0)
  let z = @math3d.Vec3::new(0.0, 0.0, 1.0)
  let swings = [
    swing("LeftWing", z, 28.0, rest=-18.0),
    swing("LeftWing1", z, 18.0, lag=0.8),
    swing("LeftWing2", z, 14.0, lag=1.6),
    swing("RightWing", z, -28.0, rest=18.0),
    swing("RightWing1", z, -18.0, lag=0.8),
    swing("RightWing2", z, -14.0, lag=1.6),
    swing("Neck", x, 4.0, lag=0.6),
    swing("Neck1", x, 4.0, lag=1.0),
    swing("Head", x, -6.0, lag=1.0),
    swing("Jaw", x, 7.0, rest=7.0),
  ]
  for i in 1..<7 {
    swings.push(swing("Tail\{i}", y, 7.0, lag=i.to_double() * 0.6))
  }
  swings
}

///|
/// Rest-pose rotation of every bone in model space.
fn rest_rotations(skeleton : @skeleton3d.Skeleton) -> Array[@math3d.Quaternion] {
  fn resolve(i : Int32) -> @math3d.Quaternion {
    let bone = skeleton.bones[i]
    if bone.parent < 0 {
      bone.local_transform.rotation
    } else {
      resolve(bone.parent).multiply(bone.local_transform.rotation)
    }
  }

  Array::makei(skeleton.bone_count(), resolve)
}

///|
/// A looping wing beat, or `None` when the skeleton has no wings.
fn dragon_clip(skeleton : @skeleton3d.Skeleton) -> @animation3d.AnimationClip? {
  let indices : Map[String, Int32] = Map([])
  for i, bone in skeleton.bones {
    indices[bone.name] = i
  }
  guard indices.contains("LeftWing") && indices.contains("RightWing") else {
    return None
  }
  let duration = 1.6
  let keys = 24
  let world = rest_rotations(skeleton)
  let channels : Array[@animation3d.AnimChannel] = []
  for swing in dragon_swings() {
    guard indices.get(swing.bone) is Some(index) else { continue }
    let bone = skeleton.bones[index]
    let parent = if bone.parent < 0 {
      @math3d.Quaternion::identity()
    } else {
      world[bone.parent]
    }
    let times : Array[Double] = []
    let values : Array[Double] = []
    for key in 0..<=keys {
      let phase = 2.0 * @math.PI * key.to_double() / keys.to_double()
      let degrees = swing.rest + swing.swing * @math.sin(phase - swing.lag)
      // Turn around a model-space axis, written in the parent's space.
      let turn = @math3d.Quaternion::from_axis_angle(
        swing.axis,
        degrees * @math.PI / 180.0,
      )
      let turned = parent
        .inverse()
        .multiply(turn)
        .multiply(parent)
        .multiply(bone.local_transform.rotation)
        .normalize()
      times.push(duration * key.to_double() / keys.to_double())
      values.append([turned.x, turned.y, turned.z, turned.w])
    }
    channels.push({
      node_index: index,
      target: Rotation,
      interpolation: Linear,
      times,
      values,
    })
  }
  Some({ name: "wing beat", channels, duration, })
}
