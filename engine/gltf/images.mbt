///|
/// The base color texture of the first textured material, still encoded, with
/// its MIME type. `None` when the materials only have colors, or when the image
/// is a separate file. Decoding belongs to the platform.
pub fn base_color_image(
  source : String,
  buffers : Array[Bytes],
) -> (Bytes, String)? raise GltfError {
  let root = @json.parse(source) catch {
    _ => raise GltfError::ParseError("invalid JSON")
  }
  guard root
    is {
      "materials": Array(materials),
      "textures": Array(textures),
      "images": Array(images),
      "bufferViews": Array(views),
      ..
    } else {
    return None
  }
  for material in materials {
    guard material
      is {
        "pbrMetallicRoughness": {
          "baseColorTexture": { "index": Number(texture, ..), .. },
          ..
        },
        ..
      } &&
      textures.get(texture.to_int()) is Some(texture) else {
      continue
    }
    let image = match texture {
      {
        "extensions": {
          "EXT_texture_webp": { "source": Number(image, ..), .. },
          ..
        },
        ..
      } => image.to_int()
      { "source": Number(image, ..), .. } => image.to_int()
      _ => return None
    }
    guard images.get(image)
      is Some({ "bufferView": Number(view, ..), "mimeType": String(mime), .. }) &&
      views.get(view.to_int())
      is Some({ "byteLength": Number(length, ..), .. } as range) else {
      // Another material's image would be the wrong picture.
      return None
    }
    let buffer = if range is { "buffer": Number(i, ..), .. } {
      i.to_int()
    } else {
      0
    }
    let start = if range is { "byteOffset": Number(i, ..), .. } {
      i.to_int()
    } else {
      0
    }
    let end = start + length.to_int()
    guard buffers.get(buffer) is Some(bytes) &&
      start >= 0 &&
      start <= end &&
      end <= bytes.length() else {
      raise GltfError::ParseError("image is outside its buffer")
    }
    return Some((bytes[start:end].to_owned(), mime))
  }
  None
}
