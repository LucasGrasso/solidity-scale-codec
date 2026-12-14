// Function skeletons and natspec that every codec shares.
import type { Model } from "../model/types.ts";
import { lowerFirst } from "../solidity/names.ts";

/** Natspec of `encodedSizeAt`. */
export function sizeFnDocs(m: Model): string {
  const name = m.cfg.name;
  return `/// @notice Returns the number of bytes that the \`${name}\` at \`offset\` occupies, validating it.
    /// @param data The byte sequence containing the encoded \`${name}\`.
    /// @param offset The starting index in \`data\`.
    /// @return The number of bytes that the \`${name}\` occupies.`;
}

/** `decode` and `decodeAt`, with `body` as the body of `decodeAt`. */
export function decodeFns(m: Model, body: string): string {
  const name = m.cfg.name;
  const v = lowerFirst(name);
  const t = m.repr === "plain" ? name : `${name} memory`;
  return `/// @notice Decodes a \`${name}\` from the start of \`data\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @return ${v} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decode(bytes memory data) internal pure returns (${t} ${v}, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes a \`${name}\` at \`offset\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return ${v} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decodeAt(bytes memory data, uint256 offset) internal pure returns (${t} ${v}, uint256 bytesRead) {
        ${body}
    }`;
}
