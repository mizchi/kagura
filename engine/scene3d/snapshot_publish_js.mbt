///|
/// Publishes a builder for the scene3d snapshot as
/// `globalThis.__kaguraScene3DSnapshot` (`{ json, parsed }`, the same shape as
/// `__kaguraUISnapshot`). The snapshot is built only when something reads the
/// global, so publishing every frame costs a few closures.
///
/// Also publishes `globalThis.kaguraDevtoolsScene`, which answers screen
/// queries about the last drawn frame: `pick(x, y)` returns
/// `[{path, distance}]` and `outline(path)` returns `[[x1, y1, x2, y2]]`, both
/// in fractions of the image. Both are empty for a snapshot without a camera.
///
/// JS target only; the native build has a no-op with the same signature.

///|
extern "js" fn js_publish_scene3d_snapshot_lazy(
  build : () -> String,
  pick : (Double, Double) -> String,
  outline : (String) -> String,
) -> Unit =
  #| (build, pick, outline) => {
  #|   let state=globalThis.__kaguraLazyScene3DSnapshot;
  #|   if (!state) {
  #|     state=globalThis.__kaguraLazyScene3DSnapshot={build:null,value:undefined,dirty:false};
  #|     Object.defineProperty(globalThis,'__kaguraScene3DSnapshot',{
  #|       configurable:true,
  #|       get() {
  #|         if (state.dirty) {
  #|           const json=state.build();
  #|           let parsed=null;
  #|           try { parsed=JSON.parse(json); } catch (_err) {}
  #|           state.value={json,parsed};
  #|           state.dirty=false;
  #|         }
  #|         return state.value;
  #|       },
  #|       set(value) { state.value=value; state.dirty=false; state.build=null; }
  #|     });
  #|     globalThis.kaguraDevtoolsScene=Object.freeze({
  #|       apiVersion:1,
  #|       pick: (x,y) => {
  #|         if (![x,y].every(Number.isFinite)) throw Error("Expected finite numbers");
  #|         return JSON.parse(state.pick(x,y));
  #|       },
  #|       outline: path => JSON.parse(state.outline(String(path))),
  #|     });
  #|   }
  #|   state.build=build; state.dirty=true;
  #|   state.pick=pick; state.outline=outline;
  #| }

///|
fn pick_json(snapshot : Scene3DSnapshot, x : Double, y : Double) -> String {
  let hits = snapshot.pick(x, y) catch { _ => [] }
  Json(hits.map(h => ({ "path": Json(h.0), "distance": Json(h.1) } : Json))).stringify()
}

///|
fn outline_json(snapshot : Scene3DSnapshot, path : String) -> String {
  let edges = snapshot.outline(path) catch { _ => [] }
  Json(edges.map(e => ([Json(e.0), Json(e.1), Json(e.2), Json(e.3)] : Json))).stringify()
}

///|
pub fn publish_scene3d_snapshot_lazy(build : () -> Scene3DSnapshot) -> Unit {
  // Tools ask about one frame several times: the tree, a pick, an outline.
  let mut built : Scene3DSnapshot? = None
  fn snapshot() {
    match built {
      Some(value) => value
      None => {
        let value = build()
        built = Some(value)
        value
      }
    }
  }

  js_publish_scene3d_snapshot_lazy(
    () => snapshot().to_json().stringify(),
    (x, y) => pick_json(snapshot(), x, y),
    path => outline_json(snapshot(), path),
  )
}
