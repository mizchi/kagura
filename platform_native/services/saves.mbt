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
/// The file, or no bytes when it cannot be read.
#borrow(path)
extern "C" fn read_save_file(path : Bytes) -> Bytes = "kgr_save_read"

///|
#borrow(path, data)
extern "C" fn replace_save_file(
  path : Bytes,
  data : Bytes,
  length : Int32,
) -> Int32 = "kgr_save_replace"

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
fn save_path(key : String) -> Bytes? {
  let system = match system_number() {
    1 => Windows
    2 => MacOS
    _ => Unix
  }
  save_directory(system, @env.get_env_var).map(directory => {
    @utf8.encode("\{directory}/\{save_file_name(key)}\u{0}")
  })
}

///|
/// The text saved under the key, or "".
pub fn load_save(key : String) -> String {
  match save_path(key) {
    Some(path) => @utf8.decode_lossy(read_save_file(path))
    None => ""
  }
}

///|
/// Replace the text under the key in one move, so that a game that stops halfway
/// leaves the old text or the new one.
pub fn store_save(key : String, text : String) -> Bool {
  match save_path(key) {
    Some(path) => {
      let data = @utf8.encode(text)
      replace_save_file(path, data, data.length()) == 1
    }
    None => {
      report_no_directory()
      false
    }
  }
}
