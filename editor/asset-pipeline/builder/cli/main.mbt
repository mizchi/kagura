///|
extern "js" fn read_input() -> String =
  #| () => process.getBuiltinModule("node:fs").readFileSync(0, "utf8")

///|
extern "js" fn report_error(message : String) -> Unit =
  #| (message) => { console.error(message); process.exitCode = 2 }

///|
fn main {
  let compile = @builder.create_compiler()
  let error = compile(read_input(), effect => {
    println(@builder.recipe_json(effect))
  })
  if error != "" {
    report_error(error)
  }
}
