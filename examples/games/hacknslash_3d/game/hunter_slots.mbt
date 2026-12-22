// Action command IDs are shared by all input adapters. Slots own assignments;
// presets only supply defaults. Legacy save IDs never become live commands.

///|
pub let hunter_slot_actions : Array[Int32] = [
  74, 50, 86, 70, 84, 51, 52, 53, 54, 56, 57, 48,
]

///|
pub fn SkillId::hotbar_key(self : SkillId) -> Int32? {
  match self {
    Whirlwind => Some(50)
    SplittingFireball => Some(51)
    IceNova => Some(52)
    ChainLightning => Some(53)
    HomingMissile => Some(54)
    Counter => Some(56)
    SummonFlamingSkull => Some(57)
    RaiseZombie => Some(48)
    _ => None
  }
}

///|
pub fn GameWorld::hunter_action_learned(self : GameWorld, key : Int32) -> Bool {
  match key {
    74 => true
    86 | 70 | 84 => self.journey.can_bind()
    _ =>
      self.skills.nodes.any(node => {
        node.level > 0 && node.id.hotbar_key() == Some(key)
      })
  }
}

///|
fn GameWorld::slot_layout(self : GameWorld) -> @loadout.Layout[Int32] {
  { size: 4, empty: 0, allow_empty: self.journey != FreeHunt, }
}

///|
pub fn GameWorld::assign_hunter_slot(
  self : GameWorld,
  slot : Int32,
  key : Int32,
) -> Bool {
  if !self.journey.can_bind() || !self.hunting_grounds {
    return false
  }
  if self.journey == BindArt {
    if slot < 2 || self.hunter_slots.contains(key) {
      return false
    }
  }
  guard self
    .slot_layout()
    .assign(self.hunter_slots, slot, key, available=k => {
      self.hunter_action_learned(k)
    })
    is Some(updated) else {
    return false
  }
  self.hunter_slots = updated
  true
}

///|
pub fn GameWorld::restore_hunter_slots(
  self : GameWorld,
  saved : Array[Int32],
) -> Unit {
  let layout = self.slot_layout()
  if self.journey == FreeHunt {
    let migrated = saved.map(old => {
      match old {
        49 => 74
        67 => 86
        _ => old
      }
    })
    self.hunter_slots = layout
      .restore(migrated, available=k => hunter_slot_actions.contains(k))
      .or(self.hunter_preset.profile().keys.copy())
    return
  }
  self.hunter_slots = road_starting_slots()
  if self.journey == LearnArt ||
    self.journey == ClearCourt ||
    self.journey == BindArt {
    self.hunter_slots[1] = self.archetype.signature_key()
  } else if self.journey.can_bind() {
    if layout.restore(saved, available=k => self.hunter_action_learned(k))
      is Some(slots) {
      self.hunter_slots = slots
    }
  }
}

///|
/// Dedicated shortcuts, gamepads and the hotbar obey the same four-slot limit.
/// J remains available so editing the first slot cannot strand a character.
pub fn GameWorld::can_use_action(self : GameWorld, key : Int32) -> Bool {
  self.journey == FreeHunt ||
  key == 74 ||
  (self.hunter_slots.contains(key) && self.hunter_action_learned(key))
}
