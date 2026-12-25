///|
/// Text that a game keeps between runs, under keys that the game chooses. Every
/// game on the computer may share one place, so a key names its game.
pub(all) struct SaveAccess {
  /// "" when nothing is saved under the key.
  load : (String) -> String
  /// Whether the text was stored. On failure the old text stays.
  store : (String, String) -> Bool
}

///|
let save_access : Ref[SaveAccess?] = Ref(None)

///|
pub fn set_save_access(access : SaveAccess) -> Unit {
  save_access.val = Some(access)
}

///|
pub fn reset_save_access() -> Unit {
  save_access.val = None
}

///|
pub fn load_save(key : String) -> String {
  match save_access.val {
    Some(access) => (access.load)(key)
    None => ""
  }
}

///|
pub fn store_save(key : String, text : String) -> Bool {
  match save_access.val {
    Some(access) => (access.store)(key, text)
    None => false
  }
}
