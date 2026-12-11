// The libraries in `src/` that generated code calls.
import type { Lib } from "../model/types.ts";

export const lib = (name: string, file: string): Lib => ({ name, file });

export const LIBS = {
  Compact: lib("Compact", "src/Scale/Compact/Compact.sol"),
  Bool: lib("Bool", "src/Scale/Bool/Bool.sol"),
  Bytes: lib("Bytes", "src/Scale/Bytes/Bytes.sol"),
  Address: lib("Address", "src/Scale/Address/Address.sol"),
  UnsignedUtils: lib("UnsignedUtils", "src/Utils/UnsignedUtils.sol"),
  BytesUtils: lib("BytesUtils", "src/Utils/BytesUtils.sol"),
};

/** `U32`, `I64`, ... for a Rust primitive like `u32`, or undefined. */
export function integerLib(
  prim: string,
): { sol: string; lib: Lib; size: number } | undefined {
  const m = /^([ui])(\d+)$/.exec(prim);
  if (!m) return undefined;
  const bits = Number(m[2]);
  const name = `${m[1] === "u" ? "U" : "I"}${bits}`;
  const dir = m[1] === "u" ? "Unsigned" : "Signed";
  return {
    sol: `${m[1] === "u" ? "uint" : "int"}${bits}`,
    lib: lib(name, `src/Scale/${dir}/${name}.sol`),
    size: bits / 8,
  };
}

/** The byte array lengths that have a `BytesN` library. */
const BYTES_N = [2, 4, 8, 16, 32];

/** `Bytes32`, ... for a `[u8; N]`, or undefined. */
export function bytesNLib(
  len: number,
): { sol: string; lib: Lib; size: number } | undefined {
  if (!BYTES_N.includes(len)) return undefined;
  const name = `Bytes${len}`;
  return {
    sol: `bytes${len}`,
    lib: lib(name, `src/Scale/Bytes/${name}.sol`),
    size: len,
  };
}
