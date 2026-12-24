///|
/// The part of the target to draw into, in pixels of the command's `dst`. The
/// target can have another size, as when a window was resized: see
/// `scale_edge`.
#derive(Eq, Debug)
pub(all) struct Clip {
  left : Int32
  top : Int32
  right : Int32
  bottom : Int32
}

///|
/// Call `f` with the first index, the number of indices and the clip of each
/// region of `command`. Each region takes the next indices, as in the CPU
/// rasterizer. A region that covers the target has no clip, and one that lies
/// outside of it is left out.
pub fn each_region(
  command : @gfx.DrawTrianglesCommand,
  f : (Int32, Int32, Clip?) -> Unit,
) -> Unit {
  let total = command.indices.length()
  let mut next = command.index_offset
  if command.dst_regions.is_empty() {
    f(next, @cmp.maximum(total - next, 0), None)
    return
  }
  let { width, height, .. } = command.dst
  for region in command.dst_regions {
    let first = next
    let count = @cmp.maximum(@cmp.minimum(region.index_count, total - first), 0)
    next += count
    let left = @cmp.maximum(region.x, 0)
    let top = @cmp.maximum(region.y, 0)
    let right = @cmp.minimum(region.x + region.width, width)
    let bottom = @cmp.minimum(region.y + region.height, height)
    if width <= 0 || height <= 0 {
      // Without a size there is nothing to compare the region to.
      f(first, count, None)
    } else if left == 0 && top == 0 && right == width && bottom == height {
      f(first, count, None)
    } else if left < right && top < bottom {
      f(first, count, Some({ left, top, right, bottom, }))
    }
  }
}

///|
/// Move an edge of a clip from a target of `from` pixels to one of `to`,
/// rounded to the nearest pixel. Clips that touch still do afterwards.
pub fn scale_edge(value : Int32, from : Int32, to : Int32) -> Int32 {
  if from == to || from <= 0 {
    value
  } else {
    (value * to * 2 + from - 1) / (from * 2)
  }
}
