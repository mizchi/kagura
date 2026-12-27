///|
fn cell(
  kind : Shape,
  color : Int32,
  frames : Int32,
  start~ : Int32 = 0,
  angle~ : Int32 = 0,
  scale~ : Int32 = 100,
  weight~ : Int32 = 100,
  y~ : Int32 = 0,
) -> Cell {
  { kind, color, start, frames, angle, scale, weight, x: 0, y, }
}

///|
fn preset(index : Int32) -> Project {
  let layers = match index {
    1 =>
      [
        cell(Cloud, 0x982b45, 22, start=2),
        cell(Ring, 0xff7243, 12),
        cell(Cloud, 0xff6b1e, 17, scale=85),
        cell(Cloud, 0xffcb45, 13, scale=67),
        cell(Rays, 0xffdf66, 19),
        cell(Star, 0xffffdf, 10, scale=85),
      ]
    2 =>
      [
        cell(Rays, 0x479cff, 14, start=3, scale=60, y=18),
        cell(Bolt, 0x5743fc, 16, weight=210),
        cell(Bolt, 0x54dfff, 16, weight=110),
        cell(Bolt, 0xf2ffff, 16, weight=42),
        cell(Star, 0xe2ffff, 9, start=3, scale=58, y=18),
      ]
    3 =>
      [
        cell(Ring, 0x693fe3, 21, start=2),
        cell(Seal, 0xa672ff, 24, weight=175),
        cell(Seal, 0xffd2ff, 24, weight=52),
        cell(Rays, 0xe68dff, 18, start=5),
        cell(Star, 0xfffaff, 19, start=2, scale=58),
      ]
    4 =>
      [
        cell(Ring, 0x168e92, 12, scale=88),
        cell(Star, 0x00dba9, 18, angle=40, weight=155),
        cell(Rays, 0x76ffce, 20),
        cell(Star, 0xb1ffdd, 16),
        cell(Star, 0xffffff, 14, scale=78, weight=45),
      ]
    5 =>
      [
        cell(Cloud, 0x4a4766, 26, y=8),
        cell(Cloud, 0x8385ac, 25, y=5, scale=96, weight=92),
        cell(Cloud, 0xe1ddfa, 22, y=3, scale=89, weight=83),
        cell(Cloud, 0x9794be, 23, y=8, scale=86, weight=78),
        cell(Rays, 0xffb691, 15, start=2, angle=-25),
      ]
    _ =>
      [
        cell(Ring, 0xff4857, 12, scale=73, weight=66),
        cell(Rays, 0xffad46, 18, angle=-12),
        cell(Slash, 0xf83459, 13, angle=56, scale=84, weight=155),
        cell(Slash, 0xffba58, 13, angle=56, scale=84, weight=58),
        cell(Slash, 0xff6522, 14, start=2, angle=-32, weight=165),
        cell(Slash, 0xfff8c6, 14, start=2, angle=-32, weight=75),
        cell(Star, 0xfffee8, 8, start=2, scale=56, weight=70),
      ]
  }
  { format: Format, fps: 24, seed: 703, layers, }
}

///|
#export_name("presetJSON")
pub fn preset_json(index : Int32) -> String {
  @json.Json(preset(index)).stringify()
}

///|
/// Vary the composition as a whole to preserve aligned outlines and highlights.
#export_name("variation")
pub fn variation(source : String, seed : Int32) -> String {
  let p = parse_project(source) catch { _ => return "" }
  let rng = @random.Rng::new(seed)
  let rotation = rng.range(-45, 45)
  let scale = rng.range(75, 115)
  let width = rng.range(72, 138)
  let channel = rng.below(3) * 8
  let layers = p.layers.map(c => {
    let color = ((c.color << channel) | (c.color >> (24 - channel))) & 0xffffff
    {
      ..c,
      color,
      angle: (c.angle + rotation + 540) % 360 - 180,
      scale: (c.scale * scale / 100).min(160).max(10),
      weight: (c.weight * width / 100).min(220).max(10),
    }
  })
  @json.Json({ ..p, seed, layers, }).stringify()
}
