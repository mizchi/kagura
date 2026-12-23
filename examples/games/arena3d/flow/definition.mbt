///|
pub fn definition() -> @scene_flow.Definition {
  let project = @scenes.project() catch { error => abort(error.to_string()) }
  project.flow_definition()
}

///|
#export_name("definition_json")
pub fn definition_json() -> String {
  definition().to_json().stringify()
}
