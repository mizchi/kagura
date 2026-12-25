///|
priv enum System {
  Windows
  MacOS
  /// Linux and the others that follow the XDG directories.
  Unix
}

///|
extern "C" fn system_number() -> Int32 = "kgr_system"

///|
/// The file, or no bytes. `readable` becomes 0 for a file that is there but
/// cannot be read.
#borrow(path, readable)
extern "C" fn read_save_file(
  path : Bytes,
  readable : FixedArray[Int32],
) -> Bytes = "kgr_save_read"

///|
#borrow(path, data)
extern "C" fn replace_save_file(
  path : Bytes,
  data : Bytes,
  length : Int32,
) -> Int32 = "kgr_save_replace"

///|
/// Wait for the other copies of a game and hold the saves of one directory. With
/// `writing` the directory is made. `lock_busy` when another copy does not let
/// go, `lock_absent` when the place has no locks.
#borrow(path)
extern "C" fn lock_saves(path : Bytes, writing : Bool) -> Int64 = "kgr_save_lock"

///|
extern "C" fn unlock_saves(lock : Int64) -> Unit = "kgr_save_unlock"

///|
let lock_busy : Int64 = -1

///|
let lock_absent : Int64 = -2

///|
extern "C" fn report_no_directory() -> Unit = "kgr_save_no_directory"

///|
/// Where saves belong on this system. `KAGURA_SAVE_DIR` names another directory,
/// for playing without touching the real saves.
fn save_directory(system : System, env : (String) -> String?) -> String? {
  let env = name => env(name).filter(value => value != "")
  if env("KAGURA_SAVE_DIR") is Some(chosen) {
    return Some(chosen)
  }
  let data = match system {
    Windows => env("APPDATA")
    MacOS => env("HOME").map(home => "\{home}/Library/Application Support")
    Unix =>
      match env("XDG_DATA_HOME") {
        Some(path) if path.has_prefix("/") => Some(path)
        // The XDG rules say to ignore a relative path.
        _ => env("HOME").map(home => "\{home}/.local/share")
      }
  }
  data.map(path => "\{path}/kagura/saves")
}

///|
/// A file name for any key. Capitals are spelled out as well, since macOS and
/// Windows take "Run" and "run" for the same file.
fn save_file_name(key : String) -> String {
  let name = StringBuilder()
  for byte in @utf8.encode(key) {
    match byte {
      b'a'..<=b'z' | b'0'..<=b'9' | b'-' | b'_' | b'.' =>
        name.write_char(byte.to_int().unsafe_to_char())
      _ => {
        let digits = byte.to_int().to_string(radix=16)
        name.write_string("%\{digits.pad_start(2, '0')}")
      }
    }
  }
  // The prefix keeps clear of names that Windows gives to devices, like "con".
  "save-\{name}.txt"
}

///|
fn system_save_directory() -> String? {
  let system = match system_number() {
    1 => Windows
    2 => MacOS
    _ => Unix
  }
  save_directory(system, @env.get_env_var)
}

///|
fn path_in(directory : String, name : String) -> Bytes {
  @utf8.encode("\{directory}/\{name}\u{0}")
}

///|
/// Whether this copy holds the saves, so that a change can look at other saves.
let holding : Ref[Bool] = Ref(false)

///|
/// Do something while no other copy of a game changes the saves. None when
/// another copy holds them for too long.
fn[T] while_holding(directory : String, writing~ : Bool, act : () -> T) -> T? {
  if holding.val {
    return Some(act())
  }
  let lock = lock_saves(path_in(directory, "saves.lock"), writing)
  if lock == lock_busy {
    return None
  }
  holding.val = true
  let done = act()
  holding.val = false
  if lock != lock_absent {
    unlock_saves(lock)
  }
  Some(done)
}

///|
/// The text in the file, "" without a file, or None when it cannot be read.
fn read_text(path : Bytes) -> String? {
  let readable = FixedArray::make(1, 1)
  let data = read_save_file(path, readable)
  if readable[0] == 1 {
    Some(@utf8.decode_lossy(data))
  } else {
    None
  }
}

///|
fn replace_text(path : Bytes, text : String) -> Bool {
  let data = @utf8.encode(text)
  replace_save_file(path, data, data.length()) == 1
}

///|
/// The text saved under the key, or "".
pub fn load_save(key : String) -> String {
  guard system_save_directory() is Some(directory) else { return "" }
  let read = () => read_text(path_in(directory, save_file_name(key)))
  // A copy that never lets go must not make the game look unplayed.
  while_holding(directory, writing=false, read)
  .unwrap_or_else(read)
  .unwrap_or("")
}

///|
/// Replace the text under the key in one move, so that a game that stops halfway
/// leaves the old text or the new one.
pub fn store_save(key : String, text : String) -> Bool {
  change_save(key, path => replace_text(path, text))
}

///|
/// Replace the text under the key by what `change` makes of it. Two copies of a
/// game that do this at once take turns, so neither loses what the other wrote.
pub fn update_save(key : String, change : (String) -> String) -> Bool {
  change_save(key, path => {
    guard read_text(path) is Some(before) else { return false }
    let after = change(before)
    after == before || replace_text(path, after)
  })
}

///|
fn change_save(key : String, act : (Bytes) -> Bool) -> Bool {
  guard system_save_directory() is Some(directory) else {
    report_no_directory()
    return false
  }
  let path = path_in(directory, save_file_name(key))
  while_holding(directory, writing=true, () => act(path)).unwrap_or(false)
}
