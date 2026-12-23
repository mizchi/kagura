///|
fn component_count(type_ : String) -> Int32 {
  match type_ {
    "SCALAR" => 1
    "VEC2" => 2
    "VEC3" => 3
    "VEC4" => 4
    "MAT2" => 4
    "MAT3" => 9
    "MAT4" => 16
    _ => 1
  }
}

///|
/// Read one integer component as a float. Normalized values follow the
/// glTF 2.0 decoding rules (signed: `max(c / (2^(b-1) - 1), -1)`, unsigned:
/// `c / (2^b - 1)`). Non-normalized integers, which KHR_mesh_quantization
/// allows for attributes, are returned as-is.
fn read_integer_component(
  buf : Bytes,
  offset : Int32,
  component_type : Int32,
  normalized : Bool,
) -> Double {
  let (value, scale) = match component_type {
    5120 => (read_i8(buf, offset), 127.0)
    5121 => (buf[offset].to_int(), 255.0)
    5122 => (read_i16_le(buf, offset), 32767.0)
    _ => (read_u16_le(buf, offset), 65535.0)
  }
  let v = value.to_double()
  if !normalized {
    v
  } else if v / scale < -1.0 {
    -1.0
  } else {
    v / scale
  }
}

///|
/// Read an accessor as floats. Accepts FLOAT and the (normalized) BYTE /
/// UNSIGNED_BYTE / SHORT / UNSIGNED_SHORT forms that glTF allows for
/// weights, colors, texture coordinates and animation samplers, and that
/// quantizing exporters such as gltfpack emit.
fn read_accessor_floats(
  doc : GltfDocument,
  accessor_index : Int32,
  buffers : Array[Bytes],
) -> Array[Double] raise GltfError {
  if accessor_index < 0 || accessor_index >= doc.accessors.length() {
    raise GltfError::InvalidAccessor(
      "index out of range: " + accessor_index.to_string(),
    )
  }
  let acc = doc.accessors[accessor_index]
  if acc.buffer_view < 0 || acc.buffer_view >= doc.buffer_views.length() {
    raise GltfError::InvalidBufferView(
      "index out of range: " + acc.buffer_view.to_string(),
    )
  }
  let bv = doc.buffer_views[acc.buffer_view]
  if bv.buffer < 0 || bv.buffer >= buffers.length() {
    raise GltfError::BufferOutOfRange(bv.buffer)
  }
  let buf = buffers[bv.buffer]
  let comp_count = component_count(acc.type_)
  let total = acc.count * comp_count
  let result : Array[Double] = Array::make(total, 0.0)
  let base_offset = bv.byte_offset + acc.byte_offset
  let comp_size = match acc.component_type {
    5120 | 5121 => 1 // BYTE, UNSIGNED_BYTE
    5122 | 5123 => 2 // SHORT, UNSIGNED_SHORT
    5126 => 4 // FLOAT
    _ => raise GltfError::UnsupportedComponentType(acc.component_type)
  }
  let stride = if bv.byte_stride > 0 {
    bv.byte_stride
  } else {
    comp_count * comp_size
  }
  for i in 0..<acc.count {
    let elem_offset = base_offset + i * stride
    for j in 0..<comp_count {
      let offset = elem_offset + j * comp_size
      result[i * comp_count + j] = if acc.component_type == 5126 {
        read_f32_le(buf, offset)
      } else {
        read_integer_component(buf, offset, acc.component_type, acc.normalized)
      }
    }
  }
  result
}

///|
/// Read accessor as unsigned byte values (for JOINTS_0 with UNSIGNED_BYTE).
fn read_accessor_ubytes(
  doc : GltfDocument,
  accessor_index : Int32,
  buffers : Array[Bytes],
) -> Array[Int32] raise GltfError {
  if accessor_index < 0 || accessor_index >= doc.accessors.length() {
    raise GltfError::InvalidAccessor(
      "index out of range: " + accessor_index.to_string(),
    )
  }
  let acc = doc.accessors[accessor_index]
  if acc.buffer_view < 0 || acc.buffer_view >= doc.buffer_views.length() {
    raise GltfError::InvalidBufferView(
      "index out of range: " + acc.buffer_view.to_string(),
    )
  }
  let bv = doc.buffer_views[acc.buffer_view]
  if bv.buffer < 0 || bv.buffer >= buffers.length() {
    raise GltfError::BufferOutOfRange(bv.buffer)
  }
  let buf = buffers[bv.buffer]
  let comp_count = component_count(acc.type_)
  let total = acc.count * comp_count
  let result : Array[Int32] = Array::make(total, 0)
  let base_offset = bv.byte_offset + acc.byte_offset
  let default_stride = comp_count * 1
  let stride = if bv.byte_stride > 0 { bv.byte_stride } else { default_stride }
  for i in 0..<acc.count {
    let elem_offset = base_offset + i * stride
    for j in 0..<comp_count {
      result[i * comp_count + j] = buf[elem_offset + j].to_int()
    }
  }
  result
}

///|
/// Read accessor as unsigned short values (for JOINTS_0 with UNSIGNED_SHORT).
fn read_accessor_ushorts(
  doc : GltfDocument,
  accessor_index : Int32,
  buffers : Array[Bytes],
) -> Array[Int32] raise GltfError {
  if accessor_index < 0 || accessor_index >= doc.accessors.length() {
    raise GltfError::InvalidAccessor(
      "index out of range: " + accessor_index.to_string(),
    )
  }
  let acc = doc.accessors[accessor_index]
  if acc.buffer_view < 0 || acc.buffer_view >= doc.buffer_views.length() {
    raise GltfError::InvalidBufferView(
      "index out of range: " + acc.buffer_view.to_string(),
    )
  }
  let bv = doc.buffer_views[acc.buffer_view]
  if bv.buffer < 0 || bv.buffer >= buffers.length() {
    raise GltfError::BufferOutOfRange(bv.buffer)
  }
  let buf = buffers[bv.buffer]
  let comp_count = component_count(acc.type_)
  let total = acc.count * comp_count
  let result : Array[Int32] = Array::make(total, 0)
  let base_offset = bv.byte_offset + acc.byte_offset
  let default_stride = comp_count * 2
  let stride = if bv.byte_stride > 0 { bv.byte_stride } else { default_stride }
  for i in 0..<acc.count {
    let elem_offset = base_offset + i * stride
    for j in 0..<comp_count {
      result[i * comp_count + j] = read_u16_le(buf, elem_offset + j * 2)
    }
  }
  result
}

///|
/// Read joint indices from a primitive's JOINTS_`set` attribute.
fn read_skin_joints_from_primitive(
  doc : GltfDocument,
  prim : GltfPrimitive,
  buffers : Array[Bytes],
  set~ : Int32,
) -> Array[Int32] raise GltfError {
  let joints_idx = match prim.attributes.get("JOINTS_\{set}") {
    Some(i) => i
    None => raise GltfError::MissingAttribute("JOINTS_\{set}")
  }
  let acc = doc.accessors[joints_idx]
  match acc.component_type {
    5121 => // UNSIGNED_BYTE
      read_accessor_ubytes(doc, joints_idx, buffers)
    5123 => // UNSIGNED_SHORT
      read_accessor_ushorts(doc, joints_idx, buffers)
    _ => raise GltfError::UnsupportedComponentType(acc.component_type)
  }
}

///|
/// Read weights from a primitive's WEIGHTS_`set` attribute.
fn read_skin_weights_from_primitive(
  doc : GltfDocument,
  prim : GltfPrimitive,
  buffers : Array[Bytes],
  set~ : Int32,
) -> Array[Double] raise GltfError {
  let weights_idx = match prim.attributes.get("WEIGHTS_\{set}") {
    Some(i) => i
    None => raise GltfError::MissingAttribute("WEIGHTS_\{set}")
  }
  read_accessor_floats(doc, weights_idx, buffers)
}

///|
fn read_accessor_indices(
  doc : GltfDocument,
  accessor_index : Int32,
  buffers : Array[Bytes],
) -> Array[Int32] raise GltfError {
  if accessor_index < 0 || accessor_index >= doc.accessors.length() {
    raise GltfError::InvalidAccessor(
      "index out of range: " + accessor_index.to_string(),
    )
  }
  let acc = doc.accessors[accessor_index]
  if acc.buffer_view < 0 || acc.buffer_view >= doc.buffer_views.length() {
    raise GltfError::InvalidBufferView(
      "index out of range: " + acc.buffer_view.to_string(),
    )
  }
  let bv = doc.buffer_views[acc.buffer_view]
  if bv.buffer < 0 || bv.buffer >= buffers.length() {
    raise GltfError::BufferOutOfRange(bv.buffer)
  }
  let buf = buffers[bv.buffer]
  let result : Array[Int32] = Array::make(acc.count, 0)
  let base_offset = bv.byte_offset + acc.byte_offset
  match acc.component_type {
    5123 => {
      // UNSIGNED_SHORT
      let stride = if bv.byte_stride > 0 { bv.byte_stride } else { 2 }
      for i in 0..<acc.count {
        result[i] = read_u16_le(buf, base_offset + i * stride)
      }
    }
    5125 => {
      // UNSIGNED_INT
      let stride = if bv.byte_stride > 0 { bv.byte_stride } else { 4 }
      for i in 0..<acc.count {
        result[i] = read_u32_le(buf, base_offset + i * stride)
      }
    }
    5121 => {
      // UNSIGNED_BYTE
      let stride = if bv.byte_stride > 0 { bv.byte_stride } else { 1 }
      for i in 0..<acc.count {
        result[i] = buf[base_offset + i * stride].to_int()
      }
    }
    _ => raise GltfError::UnsupportedComponentType(acc.component_type)
  }
  result
}

///|
fn build_mesh_from_primitive(
  doc : GltfDocument,
  prim : GltfPrimitive,
  buffers : Array[Bytes],
) -> @mesh3d.Mesh3D raise GltfError {
  if prim.mode != 4 {
    raise GltfError::UnsupportedMode(prim.mode)
  }
  let pos_idx = match prim.attributes.get("POSITION") {
    Some(i) => i
    None => raise GltfError::MissingAttribute("POSITION")
  }
  let positions = read_accessor_floats(doc, pos_idx, buffers)
  let has_normals = prim.attributes.contains("NORMAL")
  let normals = if has_normals {
    match prim.attributes.get("NORMAL") {
      Some(i) => read_accessor_floats(doc, i, buffers)
      None => []
    }
  } else {
    []
  }
  let has_texcoords = prim.attributes.contains("TEXCOORD_0")
  let texcoords = if has_texcoords {
    match prim.attributes.get("TEXCOORD_0") {
      Some(i) => read_accessor_floats(doc, i, buffers)
      None => []
    }
  } else {
    []
  }
  let vertex_count = positions.length() / 3
  let vertex_data : Array[Double] = []
  for i in 0..<vertex_count {
    let px = positions[i * 3]
    let py = positions[i * 3 + 1]
    let pz = positions[i * 3 + 2]
    let nx = if has_normals && i * 3 + 2 < normals.length() {
      normals[i * 3]
    } else {
      0.0
    }
    let ny = if has_normals && i * 3 + 2 < normals.length() {
      normals[i * 3 + 1]
    } else {
      0.0
    }
    let nz = if has_normals && i * 3 + 2 < normals.length() {
      normals[i * 3 + 2]
    } else {
      0.0
    }
    let u = if has_texcoords && i * 2 + 1 < texcoords.length() {
      texcoords[i * 2]
    } else {
      0.0
    }
    let v = if has_texcoords && i * 2 + 1 < texcoords.length() {
      texcoords[i * 2 + 1]
    } else {
      0.0
    }
    vertex_data.push(px)
    vertex_data.push(py)
    vertex_data.push(pz)
    vertex_data.push(nx)
    vertex_data.push(ny)
    vertex_data.push(nz)
    vertex_data.push(u)
    vertex_data.push(v)
  }
  let indices : Array[Int32] = match prim.indices {
    Some(idx) => read_accessor_indices(doc, idx, buffers)
    None => {
      let arr : Array[Int32] = []
      for i in 0..<vertex_count {
        arr.push(i)
      }
      arr
    }
  }
  if !has_normals {
    compute_flat_normals(vertex_data, indices)
  }
  @mesh3d.Mesh3D::new(vertex_data, indices)
}

///|
fn compute_flat_normals(
  vertex_data : Array[Double],
  indices : Array[Int32],
) -> Unit {
  let tri_count = indices.length() / 3
  for t in 0..<tri_count {
    let i0 = indices[t * 3]
    let i1 = indices[t * 3 + 1]
    let i2 = indices[t * 3 + 2]
    let stride = @mesh3d.vertex3d_stride
    let p0x = vertex_data[i0 * stride]
    let p0y = vertex_data[i0 * stride + 1]
    let p0z = vertex_data[i0 * stride + 2]
    let p1x = vertex_data[i1 * stride]
    let p1y = vertex_data[i1 * stride + 1]
    let p1z = vertex_data[i1 * stride + 2]
    let p2x = vertex_data[i2 * stride]
    let p2y = vertex_data[i2 * stride + 1]
    let p2z = vertex_data[i2 * stride + 2]
    let e1x = p1x - p0x
    let e1y = p1y - p0y
    let e1z = p1z - p0z
    let e2x = p2x - p0x
    let e2y = p2y - p0y
    let e2z = p2z - p0z
    let mut nx = e1y * e2z - e1z * e2y
    let mut ny = e1z * e2x - e1x * e2z
    let mut nz = e1x * e2y - e1y * e2x
    let mag = (nx * nx + ny * ny + nz * nz).sqrt()
    if mag > 1.0e-10 {
      nx = nx / mag
      ny = ny / mag
      nz = nz / mag
    }
    for vi in 0..<3 {
      let idx = indices[t * 3 + vi]
      vertex_data[idx * stride + 3] = nx
      vertex_data[idx * stride + 4] = ny
      vertex_data[idx * stride + 5] = nz
    }
  }
}

///|
fn build_mesh(
  doc : GltfDocument,
  mesh_index : Int32,
  buffers : Array[Bytes],
) -> @mesh3d.Mesh3D raise GltfError {
  let mesh = doc.meshes[mesh_index]
  if mesh.primitives.length() == 1 {
    return build_mesh_from_primitive(doc, mesh.primitives[0], buffers)
  }
  let all_vertex_data : Array[Double] = []
  let all_indices : Array[Int32] = []
  for prim in mesh.primitives {
    let m = build_mesh_from_primitive(doc, prim, buffers)
    let base = all_vertex_data.length() / @mesh3d.vertex3d_stride
    for v in m.vertex_data {
      all_vertex_data.push(v)
    }
    for idx in m.indices {
      all_indices.push(idx + base)
    }
  }
  @mesh3d.Mesh3D::new(all_vertex_data, all_indices)
}
