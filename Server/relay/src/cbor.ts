// Just enough CBOR to read App Attest attestation and assertion objects: maps, arrays,
// byte and text strings, and small integers.

export type CborValue = number | string | Uint8Array | CborValue[] | Map<CborValue, CborValue> | boolean | null;

export function decodeCbor(bytes: Uint8Array): CborValue {
  const [value, end] = readAt(bytes, 0, 0);
  if (end !== bytes.length) throw new Error("cbor: trailing bytes");
  return value;
}

function readAt(bytes: Uint8Array, start: number, depth: number): [CborValue, number] {
  if (depth > 16) throw new Error("cbor: too deep");
  if (start >= bytes.length) throw new Error("cbor: truncated");
  const head = bytes[start];
  const major = head >> 5;
  const info = head & 0x1f;
  let offset = start + 1;
  let n: number;
  if (info < 24) {
    n = info;
  } else if (info <= 27) {
    const size = 1 << (info - 24);
    if (offset + size > bytes.length) throw new Error("cbor: truncated");
    n = 0;
    for (let i = 0; i < size; i++) n = n * 256 + bytes[offset + i];
    offset += size;
  } else {
    throw new Error("cbor: indefinite lengths not supported");
  }
  switch (major) {
    case 0:
      return [n, offset];
    case 1:
      return [-1 - n, offset];
    case 2:
    case 3: {
      if (offset + n > bytes.length) throw new Error("cbor: truncated");
      const slice = bytes.subarray(offset, offset + n);
      return [major === 2 ? slice : new TextDecoder().decode(slice), offset + n];
    }
    case 4: {
      const items: CborValue[] = [];
      for (let i = 0; i < n; i++) {
        const [item, next] = readAt(bytes, offset, depth + 1);
        items.push(item);
        offset = next;
      }
      return [items, offset];
    }
    case 5: {
      const map = new Map<CborValue, CborValue>();
      for (let i = 0; i < n; i++) {
        const [key, afterKey] = readAt(bytes, offset, depth + 1);
        const [value, afterValue] = readAt(bytes, afterKey, depth + 1);
        map.set(key, value);
        offset = afterValue;
      }
      return [map, offset];
    }
    case 7:
      if (info === 20) return [false, offset];
      if (info === 21) return [true, offset];
      if (info === 22) return [null, offset];
      throw new Error("cbor: unsupported simple value");
    default:
      throw new Error("cbor: tags not supported");
  }
}

export function field(value: CborValue, key: string): CborValue | undefined {
  return value instanceof Map ? value.get(key) : undefined;
}
