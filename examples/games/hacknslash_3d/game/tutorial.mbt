// Only newly confirmed woodland characters follow the road. Legacy saves and
// the authoring fixtures retain their original controls and inventory.

///|
#derive(Eq, Debug)
pub(all) enum HunterJourney {
  FreeHunt
  FindBeacon
  FirstHunt
  LearnDodge
  ReachCourt
  LearnArt
  ClearCourt
  BindArt
  PackHunt
  LeaveRoad
  Adventure
}

///|
pub extend HunterJourney with Eq::{equal, not_equal}

///|
pub extend HunterJourney with @moonbitlang/core/debug.Debug::{to_repr}

///|
let road_track : @tutorial.Track[HunterJourney] = @tutorial.Track::new(
  [
    @tutorial.Step(FindBeacon, "beacon"),
    @tutorial.Step(FirstHunt, "strike"),
    @tutorial.Step(LearnDodge, "dodge"),
    @tutorial.Step(ReachCourt, "court"),
    @tutorial.Step(LearnArt, "art"),
    @tutorial.Substep(ClearCourt, "clear"),
    @tutorial.Step(BindArt, "bind"),
    @tutorial.Step(PackHunt, "pack"),
    @tutorial.Step(LeaveRoad, "gate"),
  ],
  complete=(Adventure, "adventure"),
).unwrap()

///|
pub fn HunterJourney::road_progress(self : HunterJourney) -> (Int32, Int32)? {
  road_track.step_number(self).map(i => (i, road_track.total))
}

///|
pub fn HunterJourney::on_road(self : HunterJourney) -> Bool {
  self != FreeHunt && self != Adventure
}

///|
pub fn HunterJourney::can_bind(self : HunterJourney) -> Bool {
  self == FreeHunt || road_track.reached(self, BindArt)
}

///|
pub fn HunterJourney::can_dodge(self : HunterJourney) -> Bool {
  self == FreeHunt || road_track.reached(self, LearnDodge)
}

///|
pub fn HunterJourney::id(self : HunterJourney) -> String {
  road_track.checkpoint(self).or("free")
}

///|
pub fn journey_from_id(id : String) -> HunterJourney {
  road_track.restore(id).or(FreeHunt)
}

///|
pub fn CharacterArchetype::signature_skill(
  self : CharacterArchetype,
) -> SkillId {
  match self {
    Melee => Whirlwind
    Mage => ChainLightning
    Ranger => HomingMissile
    Summoner => SummonFlamingSkull
  }
}

///|
pub fn CharacterArchetype::signature_key(self : CharacterArchetype) -> Int32 {
  self.signature_skill().hotbar_key().unwrap()
}

///|
pub fn road_starting_slots() -> Array[Int32] {
  [74, 0, 0, 0]
}

///|
/// Three clearings joined by a narrow stone road. Use the same collision grid
/// and forest renderer as the overworld, but never capture it in the atlas.
fn pilgrim_road(seed : Int32) -> DungeonData {
  let grid = @terrain.Grid2D::make(map_cols, map_rows, @terrain.Floor)
  let rooms : Array[@terrain.Room] = [
    { id: 0, rect: { x: 8, y: 32, w: 9, h: 10, }, },
    { id: 1, rect: { x: 7, y: 23, w: 11, h: 8, }, },
    { id: 2, rect: { x: 8, y: 14, w: 9, h: 8, }, },
  ]
  for z in 0..<map_rows {
    let width = if z >= 32 && z <= 41 {
      4
    } else if z >= 23 && z <= 30 {
      5
    } else if z >= 14 && z <= 21 {
      4
    } else {
      2
    }
    for x in 0..<map_cols {
      let dx = (x - 12).abs()
      if x == 0 || x == map_cols - 1 || z == 0 || z == map_rows - 1 {
        grid.set(x, z, @terrain.Wall)
      } else if z >= 13 && z <= 41 && dx <= width {
        if dx <= 1 || ((z == 35 || z == 26 || z == 17) && dx <= 3) {
          grid.set(x, z, @terrain.Corridor)
        }
      } else if dx == width + 1 ||
        ((z == 12 || z == 42) && dx <= 6) ||
        (dx <= 11 && z >= 7 && z <= 47 && hunting_hash(x, z, seed) % 4 == 0) {
        grid.set(x, z, @terrain.Wall)
      }
    }
    // Close the two shoulders of each narrow passage.
    if z == 31 || z == 22 || z == 13 {
      for x in 6..<19 {
        if (x - 12).abs() > 2 {
          grid.set(x, z, @terrain.Wall)
        }
      }
    }
  }
  {
    grid,
    rooms,
    start_x: 12.5 * tile_size,
    start_y: 39.5 * tile_size,
    height_map: Array::make(map_cols * map_rows, 0.0),
    terrain_surface: None,
    landscape: None,
  }
}

///|
pub fn HunterJourney::beacon(self : HunterJourney) -> (Double, Double) {
  let z = match self {
    FindBeacon | FirstHunt => 35.5
    LearnDodge | ReachCourt | LearnArt | ClearCourt | BindArt => 27.5
    PackHunt => 19.5
    _ => 15.5
  }
  (12.5 * tile_size, z * tile_size)
}

///|
fn GameWorld::road_wave(self : GameWorld) -> Unit {
  self.enemies.clear()
  let (x, y) = self.journey.beacon()
  fn add(
    kind : EnemyKind,
    offset : Double,
    depth : Double,
    hp : Int32,
    speed : Double,
  ) -> Unit {
    let enemy = make_enemy(
      x + offset * tile_size,
      y + depth * tile_size,
      kind,
      hp,
      speed,
      10.0,
    )
    enemy.move_angle = @math.PI / 2.0
    self.enemies.push(enemy)
  }
  match self.journey {
    FirstHunt => add(Basic, 0.0, -1.45, 3, 0.45)
    LearnArt | ClearCourt => {
      add(Basic, -0.78, -0.8, 5, 0.65)
      add(Basic, 0.78, -0.8, 5, 0.65)
    }
    PackHunt => {
      add(Basic, -1.35, 0.0, 7, 0.7)
      add(Basic, 1.35, 0.0, 7, 0.7)
      add(Wolf, 0.0, -1.7, 9, 0.85)
    }
    _ => ()
  }
}

///|
/// Checkpoints replay just the current drill. Rewards are granted only when
/// transitioning, never when loading a checkpoint.
pub fn GameWorld::restore_road(self : GameWorld) -> Unit {
  self.atlas = None
  self.dungeon = pilgrim_road(self.seed)
  self.auto_play = false
  self.manual_combat = true
  self.chests = []
  self.items = []
  self.projectiles = []
  self.telegraph_markers = []
  self.summons.clear()
  self.auto_cleared_rooms = Array::make(self.dungeon.rooms.length(), false)
  self.reward_cleared_rooms = Array::make(self.dungeon.rooms.length(), false)
  self.discovered_rooms = Array::make(self.dungeon.rooms.length(), true)
  self.discovered_rooms_version += 1
  self.player.facing_angle = -@math.PI / 2.0
  self.player.x = self.dungeon.start_x
  let z = match self.journey {
    FirstHunt | LearnDodge | ReachCourt => 35.5
    LearnArt | ClearCourt => 28.5
    BindArt | PackHunt => 26.5
    LeaveRoad => 19.5
    _ => 39.5
  }
  self.player.y = z * tile_size
  self.road_wave()
}

///|
fn GameWorld::begin_road(self : GameWorld) -> Unit {
  self.journey = road_track.start()
  for node in self.skills.nodes {
    node.level = 0
  }
  self.skills.skill_points = 0
  self.hunter_slots = road_starting_slots()
  self.refresh_player_stats()
  self.player.hp = self.player_stats.max_hp
  self.restore_road()
}

///|
fn GameWorld::signature_used(self : GameWorld) -> Bool {
  match self.archetype {
    Melee =>
      self.arts.whirlwind.active &&
      self.arts.whirlwind.frame >= whirlwind_contact_frame
    Mage => self.chain_lightning_cooldown_timer > 0
    Ranger => self.homing_missile_cooldown_timer > 0
    Summoner => self.summons.skull_cooldown > 0
  }
}

///|
fn GameWorld::near_beacon(self : GameWorld) -> Bool {
  let (x, y) = self.journey.beacon()
  let dx = self.player.x - x
  let dy = self.player.y - y
  dx * dx + dy * dy <= tile_size * tile_size * 1.65
}

///|
/// Called after simulation, so a key press rejected by cooldowns never
/// completes a lesson. The app persists transitions and refreshes the camera.
pub fn GameWorld::advance_road(self : GameWorld) -> Bool {
  if !self.journey.on_road() || self.mode.current() != Playing {
    return false
  }
  let achieved = match self.journey {
    FindBeacon | ReachCourt | LeaveRoad => self.near_beacon()
    FirstHunt | ClearCourt | PackHunt => !self.enemies.any(e => e.alive)
    LearnDodge =>
      self.player.dash_cooldown_timer > 0 && self.player.dash_timer == 0
    LearnArt => {
      let used = self.signature_used()
      if !used && !self.enemies.any(e => e.alive) {
        self.road_wave()
      }
      used
    }
    BindArt => self.hunter_slots[2] != 0 || self.hunter_slots[3] != 0
    FreeHunt | Adventure => false
  }
  guard achieved && road_track.next(self.journey) is Some(stage) else {
    return false
  }
  // The signature may already have killed the last enemy on this frame.
  let next = if stage == ClearCourt {
    if self.enemies.any(e => e.alive) {
      self.journey = stage
      return true
    }
    road_track.next(stage).unwrap()
  } else {
    stage
  }
  if next == LearnArt {
    let id = self.archetype.signature_skill()
    self.skills.nodes[self.skills.find_index(id)].level = 1
    self.hunter_slots[1] = self.archetype.signature_key()
    self.refresh_player_stats()
  }
  if next == BindArt {
    self.stop_whirlwind()
  }
  self.journey = next
  self.player.hp = self.player_stats.max_hp
  self.projectiles.clear()
  self.telegraph_markers.clear()
  if next == Adventure {
    self.skills.skill_points += 1
    self.player.dash_timer = 0
    self.player.dash_cooldown_timer = 0
    self.attack_timer = 0
    self.apply_dungeon(self.seed, 1)
    self.floor_announce_timer = 120
  } else {
    self.road_wave()
  }
  true
}
