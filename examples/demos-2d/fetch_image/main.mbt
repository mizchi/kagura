///|
let screen_w : Int32 = 320

///|
let screen_h : Int32 = 240

///|
let atlas_page_id : Int32 = 100

///|
fn main {
  @web_hooks.install("#app")
  @atlas.fetch_image("./assets/sample.png", fn(image_opt) {
    match image_opt {
      None => println("Failed to load image")
      Some(spec) => {
        let atlas = @atlas.new_simple_atlas_image_repository(
          spec.width,
          spec.height,
          atlas_page_id,
        )
        let key = @atlas.new_asset_key("sample")
        let _handle = @atlas.create_atlas_image(atlas, key, spec)
        @web_hooks.sync_dirty_atlas_pages_from_repository(atlas) |> ignore
        @engine.run(
          update=fn(_input) {  },
          draw=fn(ctx) {
            let commands : Array[@gfx.DrawTrianglesCommand] = []
            @sprite2d.append_atlas_sprite_draw_command(
              commands,
              atlas,
              key,
              ctx.dst,
              ctx.shader,
              @gfx.new_dst_region(0, 0, ctx.screen_w, ctx.screen_h, 6),
              0,
              0,
              0,
              @gfx.BlendMode::from_int(1),
              -1.0,
              -1.0,
              1.0,
              1.0,
              [],
            )
            |> ignore
            commands
          },
          width=screen_w,
          height=screen_h,
          title="Fetch Image Demo",
          canvas="#app",
        )
      }
    }
  })
}
