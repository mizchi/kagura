///|
/// The indices that a command draws. Without `clips`, `count` indices from
/// `first` on go anywhere in the target. Otherwise each clip takes six numbers:
/// first index, count, left, top, right and bottom.
priv struct DrawRanges {
  first : Int32
  count : Int32
  clips : FixedArray[Int32]
}

///|
let no_clips : FixedArray[Int32] = []

///|
fn draw_ranges(command : @gfx.DrawTrianglesCommand) -> DrawRanges {
  let mut first = 0
  let mut count = 0
  let mut whole = true
  @regions.each_region(command, (start, length, clip) => {
    if length > 0 {
      if count == 0 {
        first = start
      }
      whole = whole && clip is None && first + count == start
      count += length
    }
  })
  if whole {
    return { first, count, clips: no_clips, }
  }
  let clips : Array[Int32] = []
  let { width, height, .. } = command.dst
  @regions.each_region(command, (start, length, clip) => {
    if length > 0 {
      let clip = clip.unwrap_or({
        left: 0,
        top: 0,
        right: width,
        bottom: height,
      })
      clips.append([start, length, clip.left, clip.top, clip.right, clip.bottom])
    }
  })
  // The command holds every index, also those that no clip draws.
  {
    first: 0,
    count: command.indices.length(),
    clips: FixedArray::from_array(clips),
  }
}
