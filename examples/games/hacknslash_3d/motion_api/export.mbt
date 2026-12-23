///|
#export_name("export_asset")
pub fn export_asset() -> String {
  @app.export_enemy_motion_asset()
}

///|
#export_name("export_hunter_asset")
pub fn export_hunter_asset() -> String {
  @app.export_hunter_motion_asset()
}

///|
#export_name("export_wolf_asset")
pub fn export_wolf_asset() -> String {
  @app.export_wolf_motion_asset()
}

///|
#export_name("export_zombie_asset")
pub fn export_zombie_asset() -> String {
  @app.export_zombie_motion_asset()
}
