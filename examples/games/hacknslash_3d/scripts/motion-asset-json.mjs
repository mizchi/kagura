// Math.sin and friends differ in the last bits between JS engines, so an
// unrounded export changes on every machine. Seven decimals (0.1 µm) is as fine
// as the Float32 buffers that receive these values.
const scale = 1e7;
// Timing stays exact: frame n is n / 60, which every engine computes alike.
const exact = new Set(["times", "time", "duration"]);

function rounded(value, key) {
  if (exact.has(key)) return value;
  if (typeof value === "number") return Math.round(value * scale) / scale;
  if (Array.isArray(value)) return value.map((item) => rounded(item));
  if (value && typeof value === "object") {
    return Object.fromEntries(
      Object.entries(value).map(([name, item]) => [name, rounded(item, name)]),
    );
  }
  return value;
}

/** The same motion asset gives the same text on every machine. */
export const roundMotionAsset = (asset) => rounded(asset);
