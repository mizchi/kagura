///|
fn reply(server : McpServer, message : Json) -> Json {
  match server.receive(message.stringify()) {
    Reply(message) => message
    _ => null
  }
}

///|
let meta : Json = {
  "io.modelcontextprotocol/protocolVersion": "2026-07-28",
  "io.modelcontextprotocol/clientCapabilities": {},
}

///|
fn error_code(message : Json) -> Double {
  match message {
    { "error": error, .. } => number_field(error, "code", 0.0)
    _ => 0.0
  }
}

///|
test "a current client discovers the server and lists tools without a handshake" {
  let server = create_mcp_server("1.2.3")
  let found = reply(server, {
    "jsonrpc": "2.0",
    "id": "d",
    "method": "server/discover",
    "params": { "_meta": meta },
  })
  assert_true(
    found
    is {
      "id": "d",
      "result": {
        "resultType": "complete",
        "supportedVersions": ["2026-07-28"],
        "capabilities": { "tools": _, .. },
        "ttlMs": Number(_, ..),
        "cacheScope": "public",
        "_meta": {
          "io.modelcontextprotocol/serverInfo": { "version": "1.2.3", .. },
          ..
        },
        ..
      },
      ..
    },
  )
  let listed = reply(server, {
    "jsonrpc": "2.0",
    "id": 2,
    "method": "tools/list",
    "params": { "_meta": meta },
  })
  guard listed
    is {
      "result": { "tools": Array(listed), "resultType": "complete", .. },
      ..
    } else {
    fail("no tools")
  }
  assert_eq(listed.map(tool => text_field(tool, "name")), [
    "play_start", "play_act", "play_observe", "play_screenshot", "play_reload", "play_save",
    "play_run", "play_stop",
  ])
}

///|
test "requests that name no version, or an unknown one, are refused with a reason" {
  let server = create_mcp_server("1")
  let bare : Json = { "jsonrpc": "2.0", "id": 1, "method": "tools/list" }
  assert_eq(error_code(reply(server, bare)), -32602.0)
  let old = reply(server, {
    "jsonrpc": "2.0",
    "id": 1,
    "method": "server/discover",
    "params": {
      "_meta": {
        "io.modelcontextprotocol/protocolVersion": "1900-01-01",
        "io.modelcontextprotocol/clientCapabilities": {},
      },
    },
  })
  assert_true(
    old
    is {
      "error": {
        "code": Number(-32022.0, ..),
        "data": { "supported": ["2026-07-28"], "requested": "1900-01-01", .. },
        ..
      },
      ..
    },
  )
}

///|
test "an older client opens with initialize and gets the older shape" {
  let server = create_mcp_server("1")
  let opened = reply(server, {
    "jsonrpc": "2.0",
    "id": 1,
    "method": "initialize",
    "params": { "protocolVersion": "2025-06-18", "capabilities": {} },
  })
  assert_true(
    opened is { "result": { "protocolVersion": "2025-06-18", .. }, .. },
  )
  assert_true(
    server.receive(
      "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}",
    )
    is Ignore,
  )
  let listed = reply(server, {
    "jsonrpc": "2.0",
    "id": 2,
    "method": "tools/list",
  })
  assert_true(
    listed is { "result": { "tools": Array(_), "resultType"? : None, .. }, .. },
  )
  assert_true(
    reply(server, { "jsonrpc": "2.0", "id": 3, "method": "ping" })
    is { "result": Object(_), .. },
  )
  let unknown = reply(server, {
    "jsonrpc": "2.0",
    "id": 1,
    "method": "initialize",
    "params": { "protocolVersion": "1999-01-01" },
  })
  assert_true(
    unknown is { "result": { "protocolVersion": "2025-11-25", .. }, .. },
  )
}

///|
fn call(server : McpServer, name : String, arguments : Json) -> Reaction {
  let message : Json = {
    "jsonrpc": "2.0",
    "id": 7,
    "method": "tools/call",
    "params": { "_meta": meta, "name": name, "arguments": arguments },
  }
  server.receive(message.stringify())
}

///|
test "a call reaches the host only with arguments that fit" {
  let server = create_mcp_server("1")
  assert_true(
    call(server, "play_act", { "session": "s1", "script": ["wait 1"] })
    is Call(id=Number(7.0, ..), modern=true, tool="play_act", ..),
  )
  fn refusal(name : String, arguments : Json) -> String {
    match call(server, name, arguments) {
      Reply(
        {
          "result": {
            "isError": True,
            "content": [{ "text": String(text), .. }],
            ..
          },
          ..
        },
      ) => text
      _ => ""
    }
  }

  inspect(
    refusal("play_act", { "session": "s1" }),
    content="play_act needs script",
  )
  inspect(
    refusal("play_act", { "session": "s1", "script": "wait 1" }),
    content="script must be an array of strings",
  )
  inspect(
    refusal("play_observe", { "session": "s1", "source": "log" }),
    content="source must be one of ui, state, scene, fields",
  )
  inspect(
    refusal("play_start", { "width": 0 }),
    content="width must be an integer from 1 to 8192",
  )
  inspect(
    refusal("play_stop", { "session": "s1", "force": true }),
    content="play_stop has no argument \"force\". It takes: session",
  )
  guard call(server, "play_fly", {}) is Reply(unknown) else { fail("called") }
  assert_eq(error_code(unknown), -32602.0)
}

///|
test "cancellation, answers and noise are told apart" {
  let server = create_mcp_server("1")
  assert_true(
    server.receive(
      "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/cancelled\",\"params\":{\"requestId\":\"a\"}}",
    )
    is Cancel(String("a")),
  )
  assert_true(
    server.receive("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{}}") is Ignore,
  )
  guard server.receive("{oops") is Reply(broken) else { fail("ignored") }
  assert_eq(error_code(broken), -32700.0)
  guard server.receive("[]") is Reply(batch) else { fail("ignored") }
  assert_eq(error_code(batch), -32600.0)
}
