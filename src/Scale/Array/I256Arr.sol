// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Compact} from "../Compact/Compact.sol";
import {I256} from "../Signed/I256.sol";
import {LittleEndianU256} from "../../LittleEndian/LittleEndianU256.sol";

/// @title Scale Codec for the `int256[]` type.
/// @notice SCALE-compliant encoder/decoder for the `int256[]` type.
/// @dev SCALE reference: https://docs.polkadot.com/polkadot-protocol/basics/data-encoding
library I256Arr {
    error InvalidI256ArrLength();

    /// @notice Encodes an `int256[]` into SCALE format.
    /// @param arr The array of `int256` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(int256[] memory arr) internal pure returns (bytes memory) {
        bytes memory prefix = Compact.encode(arr.length);
        uint256 prefixLength = prefix.length;
        uint256 total = prefixLength + arr.length * 32;
        // One spare word, so that storing the last element as a whole word stays in bounds.
        bytes memory result = new bytes(total + 32);
        assembly ("memory-safe") {
            // The prefix is at most 33 bytes. Elements overwrite anything copied past its end.
            mstore(add(result, 32), mload(add(prefix, 32)))
            mstore(result, total)
        }
        uint256 pos = prefixLength;
        for (uint256 i = 0; i < arr.length; ++i) {
            bytes32 element = bytes32(I256.toLittleEndian(arr[i]));
            assembly ("memory-safe") {
                mstore(add(add(result, 32), pos), element)
            }
            pos += 32;
        }
        return result;
    }

    /// @notice Returns the number of bytes that a `int256[]` would occupy when SCALE-encoded.
    /// @param data The byte sequence containing the encoded `int256[]`.
    /// @param offset The starting index in `data` from which to calculate the encoded size of the `int256[]`.
    /// @return The number of bytes that the `int256[]` would occupy when SCALE-encoded.
    function encodedSizeAt(
        bytes memory data,
        uint256 offset
    ) internal pure returns (uint256) {
        (uint256 count, uint256 prefixSize) = Compact.decodeAt(data, offset);
        uint256 totalSize = prefixSize + (count * 32);
        if (offset + totalSize > data.length) revert InvalidI256ArrLength();
        return totalSize;
    }

    /// @notice Decodes an `int256[]` from SCALE format.
    /// @param data The SCALE-encoded byte sequence.
    /// @return arr The decoded array of `int256`.
    /// @return bytesRead The total number of bytes read during decoding.
    function decode(
        bytes memory data
    ) internal pure returns (int256[] memory arr, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes an `int256[]` from SCALE format at the specified offset.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return arr The decoded array of `int256`.
    /// @return bytesRead The total number of bytes read during decoding.
    function decodeAt(
        bytes memory data,
        uint256 offset
    ) internal pure returns (int256[] memory arr, uint256 bytesRead) {
        (uint256 length, uint256 compactBytes) = Compact.decodeAt(data, offset);
        uint256 pos = offset + compactBytes;

        if (pos + (length * 32) > data.length) revert InvalidI256ArrLength();

        arr = new int256[](length);
        // The bounds of the whole array are checked above.
        for (uint256 i = 0; i < length; ++i) {
            arr[i] = int256(LittleEndianU256.fromLittleEndian(data, pos));
            pos += 32;
        }

        bytesRead = pos - offset;
    }
}
