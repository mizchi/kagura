///|
/// Register a source image for the headless renderer without painting it. A game
/// that `kagura play` steps draws every step, and few of them are looked at.
extern "js" fn register_preview(
  image_id : Int32,
  width : Int32,
  height : Int32,
  paint : () -> Bytes,
) -> Unit =
  #| (image_id, width, height, paint) => {
  #|   const images = (globalThis.__kaguraSourceImages ??= []);
  #|   let pixels = null;
  #|   const image = { image_id, width, height, get pixels() { return pixels ??= paint(); } };
  #|   const at = images.findIndex(other => other.image_id === image_id);
  #|   if (at < 0) images.push(image); else images[at] = image;
  #| }
