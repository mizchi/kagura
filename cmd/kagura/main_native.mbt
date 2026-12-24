///|
#borrow(script, payload, assets)
extern "C" fn launch_node(
  script : Bytes,
  payload : Bytes,
  assets : Bytes,
) -> Unit = "kagura_launch_node"

///|
fn main {
  let raw = @env.args()
  let args = [ for i in 1..<raw.length() => raw[i] ]
  let command = @commands.parse_args(args)
  if command is Ok(Help(_)) {
    println(@commands.help_text())
    return
  }
  let template = match command {
    Ok(NewWeb(directory, template~, ..)) =>
      Some((directory, @commands.Start::Game(template)))
    Ok(NewStarter(directory, ..)) => Some((directory, @commands.Start::Starter))
    Ok(NewFactory(directory, kit)) =>
      Some((directory, @commands.Start::Factory(kit)))
    _ => None
  }
  let files = match template {
    Some((directory, start)) => {
      let name = @commands.project_name(
        directory,
        @env.current_dir().unwrap_or("game"),
      )
      @json.parse(@commands.project_files(name, start)) catch {
        _ => Json::null()
      }
    }
    _ => Json::null()
  }
  let request = @json.parse(
    @commands.parse_cli(FixedArray::from_array(args[:])),
  ) catch {
    _ => Json::null()
  }
  let payload : Json = {
    "request": request,
    "files": files,
    "extra": match command {
      Ok(NewWeb(_, ..) | NewStarter(_, ..) | NewFactory(_, _)) =>
        Json(runtime_payload)
      Ok(Play(_) | Mcp) => Json(play_payload)
      _ => Json::null()
    },
  }
  launch_node(
    @utf8.encode(node_host),
    @utf8.encode(payload.stringify()),
    @utf8.encode(
      if command is Ok(NewStarter(_, ..)) {
        starter_payload
      } else {
        ""
      },
    ),
  )
}
