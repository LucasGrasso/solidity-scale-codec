// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Compact} from "../../../Scale/Compact/Compact.sol";
import {Instruction} from "../Instruction/Instruction.sol";
import {InstructionCodec} from "../Instruction/InstructionCodec.sol";
import {Xcm} from "./Xcm.sol";
import {BytesUtils} from "../../../Utils/BytesUtils.sol";
import {MAX_INSTRUCTIONS_TO_DECODE} from "../Constants.sol";

/// @title SCALE Codec for XCM v5 `Xcm`
/// @notice SCALE-compliant encoder/decoder for the `Xcm` type.
/// @dev SCALE reference: https://docs.polkadot.com/polkadot-protocol/basics/data-encoding
/// @dev XCM v5 reference: https://paritytech.github.io/polkadot-sdk/master/staging_xcm/v5
library XcmCodec {
    error InvalidXcmLength();
    error TooManyInstructions(uint256 count);

    /// @dev From this many instructions on, `encode` writes into a single preallocated buffer.
    ///      Set from the gas benchmarks in `test/benchmarks/Gas.t.sol`.
    uint256 private constant SINGLE_BUFFER_THRESHOLD = 32;

    /// @notice Encodes an `Xcm` into SCALE bytes.
    /// @param xcm The `Xcm` value to encode.
    /// @return SCALE-encoded byte sequence representing `xcm`.
    function encode(Xcm memory xcm) internal pure returns (bytes memory) {
        if (xcm.instructions.length < SINGLE_BUFFER_THRESHOLD) {
            return _encodeByAppending(xcm);
        }
        return _encodeIntoSingleBuffer(xcm);
    }

    /// @dev Copies the result so far for each instruction. The compiler's built-in copy is fast
    ///      enough that this is the cheaper strategy for short programs.
    function _encodeByAppending(
        Xcm memory xcm
    ) private pure returns (bytes memory) {
        bytes memory encoded = Compact.encode(xcm.instructions.length);
        for (uint256 i = 0; i < xcm.instructions.length; ++i) {
            encoded = abi.encodePacked(
                encoded,
                InstructionCodec.encode(xcm.instructions[i])
            );
        }
        return encoded;
    }

    /// @dev Sizes the result first, so that it is allocated and written only once.
    function _encodeIntoSingleBuffer(
        Xcm memory xcm
    ) private pure returns (bytes memory) {
        uint256 length = xcm.instructions.length;
        bytes memory prefix = Compact.encode(length);
        uint256 total = prefix.length;
        for (uint256 i = 0; i < length; ++i) {
            total += 1 + xcm.instructions[i].payload.length;
        }
        bytes memory result = new bytes(total);
        uint256 pos = BytesUtils.write(result, 0, prefix);
        for (uint256 i = 0; i < length; ++i) {
            Instruction memory instruction = xcm.instructions[i];
            result[pos] = bytes1(uint8(instruction.variant));
            pos = BytesUtils.write(result, pos + 1, instruction.payload);
        }
        return result;
    }

    /// @notice Returns the number of bytes that an `Xcm` occupies when SCALE-encoded.
    /// @param data The byte sequence containing encoded `Xcm`.
    /// @param offset The starting index in `data` from which to calculate size.
    /// @return The number of bytes occupied by encoded `Xcm`.
    function encodedSizeAt(
        bytes memory data,
        uint256 offset
    ) internal pure returns (uint256) {
        if (!(offset < data.length)) revert InvalidXcmLength();

        (uint256 count, uint256 prefixSize) = Compact.decodeAt(data, offset);
        uint256 pos = offset + prefixSize;
        uint256 total;

        for (uint256 i = 0; i < count; ++i) {
            (uint256 size, uint256 nested) = InstructionCodec.sizeAndCountAt(
                data,
                pos
            );
            pos += size;
            total += nested;
            _assertInstructionLimit(total);
        }

        return pos - offset;
    }

    /// @notice Decodes an `Xcm` from SCALE bytes starting at the beginning.
    /// @param data The byte sequence containing encoded `Xcm`.
    /// @return xcm The decoded `Xcm` value.
    /// @return bytesRead The number of bytes read.
    function decode(
        bytes memory data
    ) internal pure returns (Xcm memory xcm, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes an `Xcm` from SCALE bytes starting at a given offset.
    /// @param data The byte sequence containing encoded `Xcm`.
    /// @param offset The starting index in `data` from which to decode.
    /// @return xcm The decoded `Xcm` value.
    /// @return bytesRead The number of bytes read.
    function decodeAt(
        bytes memory data,
        uint256 offset
    ) internal pure returns (Xcm memory xcm, uint256 bytesRead) {
        if (!(offset < data.length)) revert InvalidXcmLength();

        (uint256 count, uint256 prefixSize) = Compact.decodeAt(data, offset);
        _assertInstructionLimit(count);
        Instruction[] memory instructions = new Instruction[](count);
        uint256 pos = offset + prefixSize;
        uint256 total;

        for (uint256 i = 0; i < count; ++i) {
            uint256 read;
            uint256 nested;
            (instructions[i], read, nested) = InstructionCodec.decodeAndCountAt(
                data,
                pos
            );
            pos += read;
            total += nested;
            _assertInstructionLimit(total);
        }

        xcm = Xcm({instructions: instructions});
        bytesRead = pos - offset;
    }

    function _assertInstructionLimit(uint256 count) private pure {
        if (count > MAX_INSTRUCTIONS_TO_DECODE) {
            revert TooManyInstructions(count);
        }
    }
}
