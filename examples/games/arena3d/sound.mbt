///|
/// Sounds play at full volume up to this distance. It exceeds the third-person
/// camera boom (5 m), so sounds at the player are equally loud in both views.
let sound_ref_distance : Double = 6.0

///|
/// The ears are at the camera, so left and right match what is on screen.
fn GameState::audio_listener(self : GameState) -> @audio3d.AudioListener3D {
  let camera = self.view_camera()
  @audio3d.AudioListener3D::from_camera(
    camera.position,
    camera.target.sub(camera.position),
    camera.up,
  )
}

///|
/// Restart a sound with the volume and pan of a world position.
fn GameState::play_sound_at(
  self : GameState,
  id : @audio.PlayerId,
  position : @math3d.Vec3,
) -> Unit {
  let source = {
    ..@audio3d.default_audio_source3d(position, id),
    ref_distance: sound_ref_distance,
  }
  @audio3d.update_audio3d(self.audio_ctx, self.audio_listener(), [source])
  self.audio_ctx.seek(id, 0.0) catch {
    _ => ()
  }
  self.audio_ctx.play(id) catch {
    _ => ()
  }
}
