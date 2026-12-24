///|
/// Model Context Protocol over stdio, tools only.
///
/// Revision 2026-07-28 has no handshake: every request names its version in
/// `_meta`. Older clients open with `initialize`, which switches this process to
/// the older rules for requests without `_meta`. Both are answered here.
let modern_versions : Array[String] = ["2026-07-28"]

///|
/// Newest first. A tools-only server looks the same in all of them.
let legacy_versions : Array[String] = [
  "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05",
]

///|
struct McpServer {
  version : String
  mut legacy : Bool
}

///|
let version_key : String = "io.modelcontextprotocol/protocolVersion"

///|
let capabilities_key : String = "io.modelcontextprotocol/clientCapabilities"

///|
fn field_of(json : Json, name : String) -> Json? {
  match json {
    Object(fields) => fields.get(name)
    _ => None
  }
}

///|
fn error_message(
  id : Json,
  code : Int32,
  message : String,
  data? : Json,
) -> Json {
  let error : Map[String, Json] = {
    "code": Json::number(code.to_double()),
    "message": Json::string(message),
  }
  if data is Some(data) {
    error["data"] = data
  }
  { "jsonrpc": "2.0", "id": id, "error": Json::object(error) }
}

///|
/// A result carries more in the newer revision; older clients ignore none of it
/// but were never told to expect it, so they get the plain fields.
fn McpServer::result(
  self : McpServer,
  id : Json,
  modern : Bool,
  fields : Map[String, Json],
  cached~ : Bool,
) -> Json {
  let result = fields.copy()
  if modern {
    result["resultType"] = Json::string("complete")
    result["_meta"] = {
      "io.modelcontextprotocol/serverInfo": self.server_info(),
    }
    if cached {
      // The tools are compiled in: they cannot change while this process runs.
      result["ttlMs"] = Json::number(3600000.0)
      result["cacheScope"] = Json::string("public")
    }
  }
  { "jsonrpc": "2.0", "id": id, "result": Json::object(result) }
}

///|
fn McpServer::server_info(self : McpServer) -> Json {
  { "name": "kagura", "title": "Kagura playtest", "version": self.version }
}

///|
fn McpServer::tool_result(
  self : McpServer,
  id : Json,
  modern : Bool,
  content : Json,
  failed : Bool,
) -> Json {
  self.result(
    id,
    modern,
    { "content": content, "isError": Json::boolean(failed) },
    cached=false,
  )
}

///|
/// What the host has to do about one incoming message.
priv enum Reaction {
  Reply(Json)
  Ignore
  /// Run a tool and answer with `tool_result`.
  Call(id~ : Json, modern~ : Bool, tool~ : String, arguments~ : Json)
  Cancel(Json)
}

///|
fn McpServer::receive(self : McpServer, line : String) -> Reaction {
  let message = @json.parse(line) catch {
    _ => return Reply(error_message(null, -32700, "Parse error"))
  }
  guard field_of(message, "method") is Some(String(name)) else {
    // An answer to a request this server never sends, or not JSON-RPC at all.
    return if field_of(message, "result") is Some(_) ||
      field_of(message, "error") is Some(_) {
      Ignore
    } else {
      Reply(error_message(null, -32600, "Invalid request"))
    }
  }
  let params = field_of(message, "params").unwrap_or(Json::object(Map([])))
  guard field_of(message, "id") is Some(id) else {
    return if name == "notifications/cancelled" &&
      field_of(params, "requestId") is Some(id) {
      Cancel(id)
    } else {
      Ignore
    }
  }
  guard id is (String(_) | Number(_, ..)) else {
    return Reply(
      error_message(null, -32600, "Request id must be a string or a number"),
    )
  }
  if name == "initialize" {
    return Reply(self.initialize(id, params))
  }
  let modern = match self.era(id, params) {
    Ok(modern) => modern
    Err(refusal) => return Reply(refusal)
  }
  match name {
    "server/discover" if modern =>
      Reply(
        self.result(
          id,
          modern,
          {
            "supportedVersions": Json(modern_versions),
            "capabilities": { "tools": {} },
            "instructions": Json::string(instructions),
          },
          cached=true,
        ),
      )
    "ping" if !modern => Reply(self.result(id, modern, Map([]), cached=false))
    "tools/list" =>
      Reply(
        self.result(
          id,
          modern,
          { "tools": Json::array(tools.map(tool => tool.definition())) },
          cached=true,
        ),
      )
    "tools/call" => self.call(id, modern, params)
    _ => Reply(error_message(id, -32601, "Method not found: \{name}"))
  }
}

///|
fn McpServer::initialize(self : McpServer, id : Json, params : Json) -> Json {
  self.legacy = true
  let wanted = text_field(params, "protocolVersion")
  let version = if legacy_versions.contains(wanted) {
    wanted
  } else {
    legacy_versions[0]
  }
  self.result(
    id,
    false,
    {
      "protocolVersion": Json::string(version),
      "capabilities": { "tools": {} },
      "serverInfo": self.server_info(),
      "instructions": Json::string(instructions),
    },
    cached=false,
  )
}

///|
/// Whether a request follows the revision without a handshake.
fn McpServer::era(
  self : McpServer,
  id : Json,
  params : Json,
) -> Result[Bool, Json] {
  let meta = field_of(params, "_meta").unwrap_or(null)
  match field_of(meta, version_key) {
    Some(String(version)) =>
      if !modern_versions.contains(version) {
        Err(
          error_message(id, -32022, "Unsupported protocol version", data={
            "supported": modern_versions,
            "requested": version,
          }),
        )
      } else if field_of(meta, capabilities_key) is Some(Object(_)) {
        Ok(true)
      } else {
        Err(error_message(id, -32602, "Missing _meta \{capabilities_key}"))
      }
    _ =>
      if self.legacy {
        Ok(false)
      } else {
        Err(
          error_message(
            id,
            -32602,
            "Missing _meta \{version_key}. Send it with every request, or open with initialize",
          ),
        )
      }
  }
}

///|
fn McpServer::call(
  self : McpServer,
  id : Json,
  modern : Bool,
  params : Json,
) -> Reaction {
  let name = text_field(params, "name")
  guard tools.iter().find_first(tool => tool.name == name) is Some(tool) else {
    return Reply(error_message(id, -32602, "Unknown tool: \{name}"))
  }
  let arguments = field_of(params, "arguments").unwrap_or(Json::object(Map([])))
  let problem = tool.reject(arguments)
  if problem != "" {
    // A result, not a protocol error, so the model can correct itself.
    let content : Json = [{ "type": "text", "text": problem }]
    return Reply(self.tool_result(id, modern, content, true))
  }
  Call(id~, modern~, tool=name, arguments~)
}
