// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Compact} from "../Compact/Compact.sol";
import {U32} from "../Unsigned/U32.sol";
import {LittleEndianU32} from "../../LittleEndian/LittleEndianU32.sol";

/// @title Scale Codec for the `uint32[]` type.
/// @notice SCALE-compliant encoder/decoder for the `uint32[]` type.
/// @dev SCALE reference: https://docs.polkadot.com/polkadot-protocol/basics/data-encoding
library U32Arr {
    error InvalidU32ArrLength();

    /// @notice Encodes an `uint32[]` into SCALE format.
    /// @param arr The array of `uint32` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(uint32[] memory arr) internal pure returns (bytes memory) {
        bytes memory prefix = Compact.encode(arr.length);
        uint256 prefixLength = prefix.length;
        uint256 total = prefixLength + arr.length * 4;
        // One spare word, so that storing the last element as a whole word stays in bounds.
        bytes memory result = new bytes(total + 32);
        assembly ("memory-safe") {
            // The prefix is at most 33 bytes. Elements overwrite anything copied past its end.
            mstore(add(result, 32), mload(add(prefix, 32)))
            mstore(result, total)
        }
        uint256 pos = prefixLength;
        for (uint256 i = 0; i < arr.length; ++i) {
            bytes32 element = bytes32(U32.toLittleEndian(arr[i]));
            assembly ("memory-safe") {
                mstore(add(add(result, 32), pos), element)
            }
            pos += 4;
        }
        return result;
    }

    /// @notice Returns the number of bytes that a `uint32[]` would occupy when SCALE-encoded.
    /// @param data The byte sequence containing the encoded `uint32[]`.
    /// @param offset The starting index in `data` from which to calculate the encoded size of the `uint32[]`.
    /// @return The number of bytes that the `uint32[]` would occupy when SCALE-encoded.
    function encodedSizeAt(
        bytes memory data,
        uint256 offset
    ) internal pure returns (uint256) {
        (uint256 count, uint256 prefixSize) = Compact.decodeAt(data, offset);
        uint256 totalSize = prefixSize + (count * 4);
        if (offset + totalSize > data.length) revert InvalidU32ArrLength();
        return totalSize;
    }

    /// @notice Decodes an `uint32[]` from SCALE format.
    /// @param data The SCALE-encoded byte sequence.
    /// @return arr The decoded array of `uint32`.
    /// @return bytesRead The total number of bytes read during decoding.
    function decode(
        bytes memory data
    ) internal pure returns (uint32[] memory arr, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes an `uint32[]` from SCALE format at the specified offset.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return arr The decoded array of `uint32`.
    /// @return bytesRead The total number of bytes read during decoding.
    function decodeAt(
        bytes memory data,
        uint256 offset
    ) internal pure returns (uint32[] memory arr, uint256 bytesRead) {
        (uint256 length, uint256 compactBytes) = Compact.decodeAt(data, offset);
        uint256 pos = offset + compactBytes;

        if (pos + (length * 4) > data.length) revert InvalidU32ArrLength();

        arr = new uint32[](length);
        // The bounds of the whole array are checked above.
        for (uint256 i = 0; i < length; ++i) {
            arr[i] = LittleEndianU32.fromLittleEndian(data, pos);
            pos += 4;
        }

        bytesRead = pos - offset;
    }
}
