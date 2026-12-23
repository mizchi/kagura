///|
#export_name("create")
pub fn create() -> @model.ModelEditor {
  @model.ModelEditor::new()
}

///|
#export_name("snapshot")
pub fn snapshot(editor : @model.ModelEditor) -> String {
  editor.snapshot().stringify()
}

///|
#export_name("request")
pub fn request(editor : @model.ModelEditor, source : String) -> String {
  editor.request(source)
}

///|
#export_name("kawaiko")
pub fn kawaiko() -> String {
  ToJson::to_json(@model.kawaiko_document()).stringify()
}

///|
#export_name("evaluate")
pub fn evaluate(document : String, weights : String) -> String {
  try {
    let doc = @model.decode_document(@json.parse(document))
    let weights : Map[String, Double] = @json.from_json(@json.parse(weights))
    (
      {
        "ok": true,
        "document": ToJson::to_json(@model.evaluate_expressions(doc, weights)),
      } : Json).stringify()
  } catch {
    _ => "{\"ok\":false,\"error\":\"Invalid expression document or weights\"}"
  }
}
