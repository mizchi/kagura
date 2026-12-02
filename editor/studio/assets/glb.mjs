/** Read the GLB v2 container from a Uint8Array, preserving its byte offset. */
export function unpackGLB(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (
    bytes.length < 20 ||
    view.getUint32(0, true) !== 0x46546c67 ||
    view.getUint32(4, true) !== 2 ||
    view.getUint32(8, true) !== bytes.length
  )
    throw Error('Invalid GLB header/version/length');
  let json, binary;
  for (let offset = 12; offset < bytes.length; ) {
    if (offset + 8 > bytes.length) throw Error('Truncated GLB chunk');
    const size = view.getUint32(offset, true),
      type = view.getUint32(offset + 4, true);
    if (size % 4 || offset + 8 + size > bytes.length) throw Error('Invalid GLB chunk length');
    const chunk = bytes.subarray(offset + 8, offset + 8 + size);
    if (offset === 12 && type !== 0x4e4f534a) throw Error('GLB must start with JSON');
    if (type === 0x4e4f534a) {
      if (json !== undefined) throw Error('Duplicate GLB JSON');
      json = new TextDecoder().decode(chunk);
    } else if (type === 0x004e4942) {
      if (binary) throw Error('Duplicate GLB binary buffer');
      binary = chunk;
    }
    offset += 8 + size;
  }
  return { json, binary };
}
