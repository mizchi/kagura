///|
test "the base color image is cut out of the buffer, not the normal map" {
  let source =
    #|{"asset":{"version":"2.0"},
    #| "materials":[{"normalTexture":{"index":0}},
    #|  {"pbrMetallicRoughness":{"baseColorTexture":{"index":1}}}],
    #| "textures":[{"source":0},{"source":1}],
    #| "images":[{"bufferView":0,"mimeType":"image/png"},{"bufferView":1,"mimeType":"image/jpeg"}],
    #| "bufferViews":[{"buffer":0,"byteLength":2},{"buffer":0,"byteOffset":2,"byteLength":3}]}
  guard base_color_image(source, [b"\x01\x02\x03\x04\x05\x06"])
    is Some((bytes, mime)) else {
    fail("no image")
  }
  assert_eq(bytes, b"\x03\x04\x05")
  assert_eq(mime, "image/jpeg")
}

///|
test "a model without textures has no base color image" {
  assert_true(base_color_image("{\"asset\":{\"version\":\"2.0\"}}", []) is None)
}

///|
test "an external image is not replaced by another material's image" {
  let source =
    #|{"asset":{"version":"2.0"},
    #| "materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}}},
    #|  {"pbrMetallicRoughness":{"baseColorTexture":{"index":1}}}],
    #| "textures":[{"source":0},{"source":1}],
    #| "images":[{"uri":"color.png"},{"bufferView":0,"mimeType":"image/png"}],
    #| "bufferViews":[{"buffer":0,"byteLength":2}]}
  assert_true(base_color_image(source, [b"\x01\x02"]) is None)
}

///|
test "an image with a negative length is refused" {
  let source =
    #|{"asset":{"version":"2.0"},
    #| "materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}}}],
    #| "textures":[{"source":0}],
    #| "images":[{"bufferView":0,"mimeType":"image/png"}],
    #| "bufferViews":[{"buffer":0,"byteOffset":2,"byteLength":-1}]}
  let refused = try {
    ignore(base_color_image(source, [b"\x01\x02\x03"]))
    false
  } catch {
    _ => true
  }
  assert_true(refused)
}
