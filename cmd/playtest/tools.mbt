///|
/// The tools an agent sees. Few on purpose: every definition is read by the
/// model on every turn, and the verbs live in one script argument instead.
priv struct Tool {
  name : String
  title : String
  description : String
  properties : Map[String, Json]
  required : Array[String]
  read_only : Bool
}

///|
fn text_property(description : String) -> Json {
  { "type": "string", "minLength": 1, "description": description }
}

///|
fn size_property(description : String) -> Json {
  {
    "type": "integer",
    "minimum": 1,
    "maximum": 8192,
    "description": description,
  }
}

///|
let session_property : Json = text_property("Session ID from play_start.")

///|
let script_property : Json = {
  "type": "array",
  "items": { "type": "string" },
  "minItems": 1,
  "maxItems": 500,
  "description": "Script lines, run in order. Stops at the first line that fails.",
}

///|
let instructions : String =
  #|Play a Kagura (MoonBit) game without a browser or a GPU. The game is paused between calls and only moves when play_act runs a script, so take your time: nothing happens while you think.
  #|1. play_start builds a project and shows what the game publishes: UI nodes, state, 3D scene, editable fields.
  #|2. play_act runs script lines and answers with what changed. Prefer "until <condition>" to guessing a number of ticks, and "expect <condition>" to check a result.
  #|3. play_observe reads one source in full. play_screenshot returns the frame. It draws 2D, kagura_playkit/stage and plain lit 3D, and says when it lacks other 3D: read source scene for that.
  #|4. After editing code, play_reload rebuilds and plays the same script again to the same moment.
  #|5. play_save writes the script as a playtest file. play_run, or `kagura play --file`, runs it as a test.

///|
let tools : Array[Tool] = [
  {
    name: "play_start",
    title: "Start a game",
    description: "Build a Kagura game and start it, paused after its first tick. Returns a session ID and what the game shows. Compile errors come back as the result. Runs with a fixed clock, a seeded Math.random, no network and no saved data, so the same script always plays the same way.",
    properties: {
      "project": text_property(
        "Game directory, or an example name in a Kagura checkout. Default: the current directory.",
      ),
      "seed": {
        "type": "integer",
        "description": "Seed for Math.random (default 1).",
      },
      "width": size_property("Viewport width. Default: the game's own."),
      "height": size_property("Viewport height. Default: the game's own."),
      "initial_state": text_property(
        "Name of an initial state the game declares.",
      ),
    },
    required: [],
    read_only: false,
  },
  {
    name: "play_act",
    title: "Play",
    description: "Run script lines in the game and report the tick, the first problem, what changed and the sounds played. A shot or storyboard line returns its pictures instead of writing files. Lines:\n" +
    @playtest.grammar,
    properties: {
      "session": session_property,
      "script": script_property,
      "screenshot": {
        "type": "boolean",
        "description": "Also return the frame after the script.",
      },
    },
    required: ["session", "script"],
    read_only: false,
  },
  {
    name: "play_observe",
    title: "Look at the game",
    description: "Read what the game shows now without moving it. Without a source: a short overview. With a source: all of it. With a path as well: one UI id, state path, scene path, or a part of one.",
    properties: {
      "session": session_property,
      "source": {
        "type": "string",
        "enum": ["ui", "state", "scene", "fields"],
        "description": "What to read.",
      },
      "path": text_property(
        "UI node id, state path such as player.items.0, or scene path.",
      ),
    },
    required: ["session"],
    read_only: true,
  },
  {
    name: "play_screenshot",
    title: "Take a picture",
    description: "Return the current frame as a PNG, drawn on the CPU. Of 3D it draws kagura_playkit/stage and plain lit meshes, and the reply says when others are left out. Reading play_observe costs less when a question is about values.",
    properties: { "session": session_property },
    required: ["session"],
    read_only: true,
  },
  {
    name: "play_reload",
    title: "Rebuild and return here",
    description: "Rebuild the project after a code change and play this session's script again from the start, so you are back at the same moment in the new code. Reports the first line that no longer works, and what the game shows differently from before.",
    properties: { "session": session_property },
    required: ["session"],
    read_only: false,
  },
  {
    name: "play_save",
    title: "Save as a playtest",
    description: "Write everything this session did to a playtest file (JSON). Plays it once more first and says whether it ended the same. Add expect lines with play_act before saving, otherwise the file checks little.",
    properties: {
      "session": session_property,
      "path": text_property(
        "File to write, ending in .json, inside the server's directory.",
      ),
    },
    required: ["session", "path"],
    read_only: false,
  },
  {
    name: "play_run",
    title: "Run a playtest file",
    description: "Build the project a playtest file names and run its script from the start. Leaves no session behind.",
    properties: {
      "path": text_property("Playtest file inside the server's directory."),
      "exact": {
        "type": "boolean",
        "description": "Also require the same final frame and state as when it was saved.",
      },
    },
    required: ["path"],
    read_only: false,
  },
  {
    name: "play_stop",
    title: "End a session",
    description: "Close a session. Its script is lost unless saved.",
    properties: { "session": session_property },
    required: ["session"],
    read_only: false,
  },
]

///|
fn Tool::definition(self : Tool) -> Json {
  {
    "name": self.name,
    "title": self.title,
    "description": self.description,
    "inputSchema": {
      "type": "object",
      "properties": Json::object(self.properties),
      "required": self.required,
      "additionalProperties": false,
    },
    "annotations": {
      "title": self.title,
      "readOnlyHint": self.read_only,
      // A game runs on this machine, with nothing outside it.
      "destructiveHint": false,
      "openWorldHint": false,
    },
  }
}

///|
/// Check arguments against the few schema words `tools` uses. Returns what is
/// wrong in words a model can act on, or "".
fn Tool::reject(self : Tool, arguments : Json) -> String {
  guard arguments is Object(given) else { return "arguments must be an object" }
  for name in self.required {
    if !given.contains(name) {
      return "\{self.name} needs \{name}"
    }
  }
  for name, value in given {
    guard self.properties.get(name) is Some(schema) else {
      return "\{self.name} has no argument \"\{name}\". It takes: \{self.properties.keys().to_array().join(", ")}"
    }
    let problem = mismatch(schema, value)
    if problem != "" {
      return "\{name} \{problem}"
    }
  }
  ""
}

///|
fn mismatch(schema : Json, value : Json) -> String {
  match (text_field(schema, "type"), value) {
    ("string", String(text)) =>
      match schema {
        { "enum": Array(allowed), .. } =>
          if allowed.contains(value) {
            ""
          } else {
            "must be one of \{allowed.map(name => if name is String(text) { text } else { name.stringify() }).join(", ")}"
          }
        _ => if text == "" { "must not be empty" } else { "" }
      }
    ("boolean", True | False) => ""
    ("integer", Number(number, ..)) => {
      let low = number_field(schema, "minimum", -2147483648.0)
      let high = number_field(schema, "maximum", 2147483647.0)
      if number.floor() == number && number >= low && number <= high {
        ""
      } else {
        "must be an integer from \{low} to \{high}"
      }
    }
    ("array", Array(items)) => {
      let high = number_field(schema, "maxItems", 0.0)
      if items.is_empty() || items.length().to_double() > high {
        "must have 1 to \{high} items"
      } else if items.iter().all(item => item is String(_)) {
        ""
      } else {
        "must be an array of strings"
      }
    }
    ("array", _) => "must be an array of strings"
    (kind, _) => "must be \{if kind == "integer" { "an" } else { "a" }} \{kind}"
  }
}
