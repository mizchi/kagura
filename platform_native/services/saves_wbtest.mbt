///|
fn directory(system : System, variables : Map[String, String]) -> String? {
  save_directory(system, name => variables.get(name))
}

///|
test "each system keeps saves in its own place" {
  let home = Map([("HOME", "/home/a")])
  debug_inspect(
    directory(Unix, home),
    content="Some(\"/home/a/.local/share/kagura/saves\")",
  )
  debug_inspect(
    directory(MacOS, home),
    content="Some(\"/home/a/Library/Application Support/kagura/saves\")",
  )
  debug_inspect(
    directory(Windows, Map([("APPDATA", "C:\\Users\\a\\AppData\\Roaming")])),
    content="Some(\"C:\\\\Users\\\\a\\\\AppData\\\\Roaming/kagura/saves\")",
  )
  assert_eq(
    directory(Unix, Map([("HOME", "/home/a"), ("XDG_DATA_HOME", "/data")])),
    Some("/data/kagura/saves"),
  )
  // Empty and relative ones do not count.
  assert_eq(
    directory(
      Unix,
      Map([
        ("HOME", "/home/a"),
        ("XDG_DATA_HOME", "data"),
        ("KAGURA_SAVE_DIR", ""),
      ]),
    ),
    Some("/home/a/.local/share/kagura/saves"),
  )
  for system in [Unix, MacOS, Windows] {
    assert_eq(directory(system, Map([])), None)
    assert_eq(
      directory(
        system,
        Map([("HOME", "/home/a"), ("KAGURA_SAVE_DIR", "/tmp/s")]),
      ),
      Some("/tmp/s"),
    )
  }
}

///|
test "every key has a file name of its own" {
  assert_eq(
    save_file_name("kagura.twentyfold.run"),
    "save-kagura.twentyfold.run.txt",
  )
  assert_eq(save_file_name("../a b\n"), "save-..%2fa%20b%0a.txt")
  assert_eq(save_file_name("旅"), "save-%e6%97%85.txt")
  assert_eq(save_file_name("Run"), "save-%52un.txt")
  assert_eq(save_file_name("%52un"), "save-%2552un.txt")
}

///|
/// Save below a directory that does not exist yet, with letters outside ASCII.
fn with_saves_in(name : String, act : (String) -> Unit raise) -> Unit raise {
  let place = "_build/saves-test/\{@env.now()}/\{name}"
  let before = @env.get_env_var("KAGURA_SAVE_DIR")
  @env.set_env_var("KAGURA_SAVE_DIR", place)
  let result : Result[Unit, Error] = Ok(act(place)) catch { e => Err(e) }
  match before {
    Some(value) => @env.set_env_var("KAGURA_SAVE_DIR", value)
    None => @env.unset_env_var("KAGURA_SAVE_DIR")
  }
  result.unwrap_or_error()
}

///|
test "text comes back from a file, and goes nowhere else" {
  with_saves_in("保存", place => {
    assert_eq(load_save("旅.Run"), "")
    assert_true(store_save("旅.Run", "三階\n🎲"))
    assert_true(store_save("旅.run", "別の旅"))
    assert_eq(load_save("旅.Run"), "三階\n🎲")
    // Shorter text leaves nothing of the longer one, and "" empties the save.
    assert_true(store_save("旅.Run", "四"))
    assert_eq(load_save("旅.Run"), "四")
    assert_true(store_save("旅.Run", ""))
    assert_eq(load_save("旅.Run"), "")
    assert_eq(load_save("旅.run"), "別の旅")
    // What could not be read back is not written.
    assert_false(store_save("旅.run", "a".repeat(16 * 1024 * 1024 + 1)))
    assert_eq(load_save("旅.run"), "別の旅")
    // A file cannot hold a directory, so this fails and keeps what was there.
    @env.set_env_var("KAGURA_SAVE_DIR", "\{place}/\{save_file_name("旅.run")}")
    assert_false(store_save("a", "lost"))
    assert_eq(load_save("a"), "")
    @env.set_env_var("KAGURA_SAVE_DIR", place)
    assert_eq(load_save("旅.run"), "別の旅")
  })
}

///|
test "a change starts from what is stored" {
  with_saves_in("変更", place => {
    assert_true(update_save("wins", text => "\{text}a"))
    assert_true(
      update_save("wins", text => {
        // Another save can be read and written from inside.
        store_save("last", load_save("wins")) |> ignore
        "\{text}b"
      }),
    )
    assert_eq(load_save("wins"), "ab")
    assert_eq(load_save("last"), "a")
    // A save that is there but cannot be read is not taken for an empty one.
    @env.set_env_var("KAGURA_SAVE_DIR", "\{place}/\{save_file_name("dir")}")
    assert_true(store_save("x", ""))
    @env.set_env_var("KAGURA_SAVE_DIR", place)
    let mut called = false
    assert_false(
      update_save("dir", _ => {
        called = true
        "over"
      }),
    )
    assert_false(called)
  })
}

///|
test "a copy that holds the saves makes the others wait" {
  with_saves_in("順番", place => {
    assert_true(store_save("wins", "1"))
    let other = lock_saves(path_in(place, "saves.lock"), false)
    assert_true(other >= 0)
    let start = now_ms()
    assert_false(update_save("wins", _ => "2"))
    let waited = now_ms() - start
    assert_false(store_save("wins", "3"))
    // A second, with room for a busy machine.
    assert_true(waited >= 1000.0 && waited < 4000.0)
    assert_eq(load_save("wins"), "1")
    unlock_saves(other)
    assert_true(update_save("wins", text => "\{text}2"))
    assert_eq(load_save("wins"), "12")
  })
}

///|
test "installing the services does not open the player's saves" {
  @host.reset_save_access()
  install()
  assert_false(@host.store_save("kagura.test", "text"))
  @host.reset_file_access()
  @host.reset_clock()
}
