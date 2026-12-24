///|
/// `random()` for a page that must play the same way twice.
#export_name("createRandom")
pub fn create_random(seed : Int32) -> () -> Double {
  let rng = @random.Rng::new(seed)
  () => rng.unit()
}

///|
#export_name("createPlaytest")
pub fn create_playtest(width : Double, height : Double) -> Playtest {
  Playtest::new(width, height)
}

///|
#export_name("beginScript")
pub fn begin_script(
  playtest : Playtest,
  lines : FixedArray[String],
  read : (String) -> String,
) -> Unit {
  playtest.begin(Array::from_fixed_array(lines), World::new(read))
}

///|
#export_name("nextInput")
pub fn next_input(
  playtest : Playtest,
  read : (String) -> String,
  edit : (String, String, Double) -> String,
) -> String {
  match playtest.advance(World::new(read), edit) {
    Some(input) => input.stringify()
    None => ""
  }
}

///|
#export_name("recordCrash")
pub fn record_crash(playtest : Playtest, message : String) -> Unit {
  playtest.crash(message)
}

///|
/// Give up on the line being run, for a reason only the host knows. The script
/// may still ask for a last input to let go of the mouse.
#export_name("stopScript")
pub fn stop_script(playtest : Playtest, message : String) -> Unit {
  playtest.stop(message)
}

///|
#export_name("scriptReport")
pub fn script_report(playtest : Playtest, read : (String) -> String) -> String {
  playtest.report(World::new(read)).stringify()
}

///|
#export_name("scriptHistory")
pub fn script_history(playtest : Playtest) -> FixedArray[String] {
  FixedArray::from_array(playtest.history[:])
}

///|
#export_name("reportText")
pub fn report_to_text(report : String) -> String {
  report_text(@json.parse(report)) catch {
    _ => report
  }
}

///|
#export_name("describeGame")
pub fn describe_game(
  read : (String) -> String,
  source : String,
  path : String,
) -> String {
  describe(World::new(read), source, path)
}

///|
/// Everything `compareGames` compares, as JSON to keep until later.
#export_name("gameFacts")
pub fn game_facts(read : (String) -> String) -> String {
  Json(flatten(World::new(read))).stringify()
}

///|
/// What two games show differently, as text; "" when nothing does.
#export_name("compareGames")
pub fn compare_games(before : String, after : String) -> String {
  let before : Map[String, String] = @json.from_json(@json.parse(before)) catch {
    _ => Map([])
  }
  let after : Map[String, String] = @json.from_json(@json.parse(after)) catch {
    _ => Map([])
  }
  let lines = differences(before, after)
  if lines.is_empty() {
    ""
  } else {
    section("changed:", lines, shown_changes, "")
  }
}

///|
#export_name("createMcpServer")
pub fn create_mcp_server(version : String) -> McpServer {
  { version, legacy: false, }
}

///|
#export_name("receiveMcp")
pub fn receive_mcp(server : McpServer, line : String) -> String {
  let reaction : Json = match server.receive(line) {
    Reply(message) => { "do": "reply", "message": message }
    Ignore => { "do": "ignore" }
    Cancel(id) => { "do": "cancel", "id": id }
    Call(id~, modern~, tool~, arguments~) =>
      {
        "do": "call",
        "id": id,
        "modern": modern,
        "tool": tool,
        "arguments": arguments,
      }
  }
  reaction.stringify()
}

///|
/// `content` is the JSON text of an MCP content array, `id` of a request ID.
#export_name("mcpToolResult")
pub fn mcp_tool_result(
  server : McpServer,
  id : String,
  modern : Bool,
  content : String,
  failed : Bool,
) -> String {
  let id = @json.parse(id) catch { _ => null }
  let content = @json.parse(content) catch { _ => Json::array([]) }
  server.tool_result(id, modern, content, failed).stringify()
}
