///|
#export_name("create")
pub fn create(source : String) -> @game.GameWorld {
  let world = @game.GameWorld::new(seed=42)
  world.apply_scene_json(source) catch {
    error => abort(error.to_string())
  }
  world.mode.restore(@game.Playing)
  world
}

///|
#export_name("snapshot")
pub fn snapshot(world : @game.GameWorld) -> String {
  world.scene_snapshot_json()
}

///|
#export_name("blocked")
pub fn blocked(world : @game.GameWorld, x : Double, z : Double) -> Bool {
  @game.check_wall_collision(
    world.dungeon.grid,
    x * @game.tile_size,
    z * @game.tile_size,
    12.0,
  )
}

///|
#export_name("step")
pub fn step(world : @game.GameWorld, x : Double, z : Double) -> Unit {
  world.tick(x, z)
}
