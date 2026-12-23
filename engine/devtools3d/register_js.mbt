///|
extern "js" fn register_js(
  state : () -> String,
  detach : () -> Bool,
  attach : () -> Unit,
  orbit : (Double, Double) -> Unit,
  fly : (Double, Double, Double) -> Unit,
  pan : (Double, Double) -> Unit,
  dolly : (Double) -> Unit,
  focus : (Double, Double, Double, Double) -> Bool,
) -> Unit =
  #| (state, detach, attach, orbit, fly, pan, dolly, focus) => {
  #|   const finite = (...values) => {
  #|     if (!values.every(Number.isFinite)) throw Error("Expected finite numbers");
  #|     return values;
  #|   };
  #|   globalThis.kaguraDevtoolsCamera = Object.freeze({
  #|     apiVersion: 1,
  #|     state: () => JSON.parse(state()),
  #|     detach: () => { if (!detach()) throw Error("The game has not drawn a camera yet"); },
  #|     attach,
  #|     orbit: (yaw, pitch) => orbit(...finite(yaw, pitch)),
  #|     fly: (right, up, forward) => fly(...finite(right, up, forward)),
  #|     pan: (right, up) => pan(...finite(right, up)),
  #|     dolly: factor => {
  #|       if (!(factor > 0)) throw Error("Expected a positive factor");
  #|       dolly(...finite(factor));
  #|     },
  #|     focus: (center, radius = 1) => {
  #|       const [x, y, z, r] = finite(...center, radius);
  #|       if (!focus(x, y, z, r)) throw Error("The game has not drawn a camera yet");
  #|     },
  #|   });
  #| }

///|
fn register(camera : ViewCamera) -> Unit {
  register_js(
    () => camera.to_json().stringify(),
    () => camera.detach(),
    () => camera.attach(),
    (yaw, pitch) => camera.orbit(yaw, pitch),
    (right, up, forward) => camera.fly(right, up, forward),
    (right, up) => camera.pan(right, up),
    factor => camera.dolly(factor),
    (x, y, z, radius) => camera.focus(@math3d.Vec3::new(x, y, z), radius),
  )
}
