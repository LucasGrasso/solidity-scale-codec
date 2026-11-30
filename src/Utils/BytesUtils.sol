// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

/// @title BytesUtils
/// @notice Utility functions for working with byte arrays, such as copying segments of bytes.
library BytesUtils {
    error InvalidBounds();

    /// @notice Copies a segment of bytes from a source byte array.
    /// @param src The source byte array from which to copy.
    /// @param from The starting index in the source array from which to begin copying.
    /// @param count The number of bytes to copy from the source array.
    function copy(
        bytes memory src,
        uint256 from,
        uint256 count
    ) internal pure returns (bytes memory) {
        if (src.length < from + count) {
            revert InvalidBounds();
        }
        bytes memory result = new bytes(count);
        uint256 dest;
        uint256 start;
        assembly ("memory-safe") {
            dest := add(result, 32)
            start := add(add(src, 32), from)
        }
        _copyMemory(dest, start, count);
        return result;
    }

    /// @notice Writes all of `src` into `dest`, starting at `at`.
    /// @param dest The byte array to write into.
    /// @param at The position in `dest` of the first byte written.
    /// @param src The bytes to write. It must not overlap the written region of `dest`.
    /// @return end The position in `dest` just past the last byte written.
    function write(
        bytes memory dest,
        uint256 at,
        bytes memory src
    ) internal pure returns (uint256 end) {
        end = at + src.length;
        if (dest.length < end) {
            revert InvalidBounds();
        }
        uint256 target;
        uint256 start;
        assembly ("memory-safe") {
            target := add(add(dest, 32), at)
            start := add(src, 32)
        }
        _copyMemory(target, start, src.length);
    }

    /// @dev Copies exactly `length` bytes of memory, a word at a time. The regions must not overlap.
    ///      Callers must ensure that both regions lie within their byte arrays.
    ///      Uses `mload`/`mstore` instead of `mcopy`, so it also compiles for pre-Cancun EVM versions.
    function _copyMemory(
        uint256 dest,
        uint256 src,
        uint256 length
    ) private pure {
        assembly ("memory-safe") {
            for {} gt(length, 31) {
                length := sub(length, 32)
            } {
                mstore(dest, mload(src))
                dest := add(dest, 32)
                src := add(src, 32)
            }
            if length {
                // Keep the bytes of the last destination word that lie past the region.
                let keep := shr(mul(length, 8), not(0))
                mstore(
                    dest,
                    or(and(mload(src), not(keep)), and(mload(dest), keep))
                )
            }
        }
    }
}
