// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// The optimized routines use hand-written memory operations. These tests compare each one with a
// deliberately simple implementation, and check that it does not touch neighboring memory.

import {Test} from "forge-std/Test.sol";
import {Compact} from "../src/Scale/Compact/Compact.sol";
import {Bytes} from "../src/Scale/Bytes/Bytes.sol";
import {Address} from "../src/Scale/Address/Address.sol";
import {BytesUtils} from "../src/Utils/BytesUtils.sol";
import {U8Arr} from "../src/Scale/Array/U8Arr.sol";
import {U8} from "../src/Scale/Unsigned/U8.sol";
import {U16Arr} from "../src/Scale/Array/U16Arr.sol";
import {U16} from "../src/Scale/Unsigned/U16.sol";
import {U32Arr} from "../src/Scale/Array/U32Arr.sol";
import {U32} from "../src/Scale/Unsigned/U32.sol";
import {U64Arr} from "../src/Scale/Array/U64Arr.sol";
import {U64} from "../src/Scale/Unsigned/U64.sol";
import {U128Arr} from "../src/Scale/Array/U128Arr.sol";
import {U128} from "../src/Scale/Unsigned/U128.sol";
import {U256Arr} from "../src/Scale/Array/U256Arr.sol";
import {U256} from "../src/Scale/Unsigned/U256.sol";
import {I8Arr} from "../src/Scale/Array/I8Arr.sol";
import {I8} from "../src/Scale/Signed/I8.sol";
import {I16Arr} from "../src/Scale/Array/I16Arr.sol";
import {I16} from "../src/Scale/Signed/I16.sol";
import {I32Arr} from "../src/Scale/Array/I32Arr.sol";
import {I32} from "../src/Scale/Signed/I32.sol";
import {I64Arr} from "../src/Scale/Array/I64Arr.sol";
import {I64} from "../src/Scale/Signed/I64.sol";
import {I128Arr} from "../src/Scale/Array/I128Arr.sol";
import {I128} from "../src/Scale/Signed/I128.sol";
import {I256Arr} from "../src/Scale/Array/I256Arr.sol";
import {I256} from "../src/Scale/Signed/I256.sol";
import {BoolArr} from "../src/Scale/Array/BoolArr.sol";
import {Bool} from "../src/Scale/Bool/Bool.sol";
import {
    Instruction,
    InstructionVariant
} from "../src/Xcm/v5/Instruction/Instruction.sol";
import {InstructionCodec} from "../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {Xcm, fromInstructions} from "../src/Xcm/v5/Xcm/Xcm.sol";
import {XcmCodec} from "../src/Xcm/v5/Xcm/XcmCodec.sol";
import {XcmBuilder} from "../src/Xcm/v5/Xcm/XcmBuilder.sol";

contract PerformanceEquivalenceTest is Test {
    using XcmBuilder for Xcm;

    bytes32 private constant SENTINEL = keccak256("sentinel");

    /// @dev Checks the result, then that allocating and filling new memory leaves it intact,
    ///      and that the new allocation is not disturbed by anything either.
    function _assertIsolated(
        bytes memory actual,
        bytes memory expected
    ) private pure {
        assertEq(actual, expected);
        bytes32 before = keccak256(actual);
        bytes32[] memory after_ = new bytes32[](4);
        for (uint256 i = 0; i < after_.length; ++i) {
            after_[i] = SENTINEL;
        }
        assertEq(keccak256(actual), before);
        for (uint256 i = 0; i < after_.length; ++i) {
            assertEq(after_[i], SENTINEL);
        }
    }

    function _slice(
        bytes memory src,
        uint256 from,
        uint256 count
    ) private pure returns (bytes memory out) {
        out = new bytes(count);
        for (uint256 i = 0; i < count; ++i) {
            out[i] = src[from + i];
        }
    }

    function _pattern(
        uint256 length,
        uint256 salt
    ) private pure returns (bytes memory out) {
        out = new bytes(length);
        for (uint256 i = 0; i < length; ++i) {
            out[i] = bytes1(uint8(uint256(keccak256(abi.encode(salt, i)))));
        }
    }

    // ===== Copies =====

    function testFuzz_CopyMatchesReference(
        bytes memory src,
        uint256 from,
        uint256 count
    ) public pure {
        from = bound(from, 0, src.length);
        count = bound(count, 0, src.length - from);
        bytes32 before = keccak256(src);
        _assertIsolated(
            BytesUtils.copy(src, from, count),
            _slice(src, from, count)
        );
        assertEq(keccak256(src), before);
    }

    // Every length and alignment around word boundaries.
    function testCopyAtWordBoundaries() public pure {
        bytes memory src = _pattern(100, 1);
        for (uint256 from = 0; from <= 33; ++from) {
            for (uint256 count = 0; count <= 66; ++count) {
                assertEq(
                    BytesUtils.copy(src, from, count),
                    _slice(src, from, count)
                );
            }
        }
    }

    function testFuzz_WriteOnlyChangesItsRegion(
        bytes memory src,
        uint8 before,
        uint8 afterwards
    ) public pure {
        bytes memory dest = _pattern(
            uint256(before) + src.length + afterwards,
            2
        );
        bytes memory expected = bytes.concat(
            _slice(dest, 0, before),
            src,
            _slice(dest, uint256(before) + src.length, afterwards)
        );
        assertEq(
            BytesUtils.write(dest, before, src),
            uint256(before) + src.length
        );
        _assertIsolated(dest, expected);
    }

    function writeExternal(
        uint256 size,
        uint256 at,
        bytes memory src
    ) external pure {
        BytesUtils.write(new bytes(size), at, src);
    }

    function testWriteRejectsOutOfBounds() public {
        vm.expectRevert(BytesUtils.InvalidBounds.selector);
        this.writeExternal(4, 2, hex"010203");
    }

    function testFuzz_BytesDecodeAt(
        bytes memory value,
        bytes memory head,
        bytes memory tail
    ) public pure {
        bytes memory data = bytes.concat(head, Bytes.encode(value), tail);
        (bytes memory decoded, uint256 bytesRead) = Bytes.decodeAt(
            data,
            head.length
        );
        assertEq(bytesRead, data.length - head.length - tail.length);
        _assertIsolated(decoded, value);
    }

    function testFuzz_AddressDecodeAt(
        address value,
        bytes memory head,
        bytes memory tail
    ) public pure {
        bytes memory data = bytes.concat(head, abi.encodePacked(value), tail);
        assertEq(Address.decodeAt(data, head.length), value);
    }

    function testFuzz_CompactBigIntMatchesReference(uint256 value) public pure {
        value = bound(value, 1 << 30, type(uint256).max);
        bytes memory payload;
        for (uint256 rest = value; rest != 0; rest >>= 8) {
            payload = bytes.concat(payload, bytes1(uint8(rest)));
        }
        bytes1 header = bytes1(uint8(((payload.length - 4) << 2) | 3));
        _assertIsolated(Compact.encode(value), bytes.concat(header, payload));
    }

    // ===== Arrays =====

    function testFuzz_U8ArrMatchesReference(uint8[] memory items) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, U8.encode(items[i]));
        }
        _assertIsolated(U8Arr.encode(items), expected);
    }

    function testFuzz_U16ArrMatchesReference(
        uint16[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, U16.encode(items[i]));
        }
        _assertIsolated(U16Arr.encode(items), expected);
    }

    function testFuzz_U32ArrMatchesReference(
        uint32[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, U32.encode(items[i]));
        }
        _assertIsolated(U32Arr.encode(items), expected);
    }

    function testFuzz_U64ArrMatchesReference(
        uint64[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, U64.encode(items[i]));
        }
        _assertIsolated(U64Arr.encode(items), expected);
    }

    function testFuzz_U128ArrMatchesReference(
        uint128[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, U128.encode(items[i]));
        }
        _assertIsolated(U128Arr.encode(items), expected);
    }

    function testFuzz_U256ArrMatchesReference(
        uint256[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, U256.encode(items[i]));
        }
        _assertIsolated(U256Arr.encode(items), expected);
    }

    function testFuzz_I8ArrMatchesReference(int8[] memory items) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, I8.encode(items[i]));
        }
        _assertIsolated(I8Arr.encode(items), expected);
    }

    function testFuzz_I16ArrMatchesReference(int16[] memory items) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, I16.encode(items[i]));
        }
        _assertIsolated(I16Arr.encode(items), expected);
    }

    function testFuzz_I32ArrMatchesReference(int32[] memory items) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, I32.encode(items[i]));
        }
        _assertIsolated(I32Arr.encode(items), expected);
    }

    function testFuzz_I64ArrMatchesReference(int64[] memory items) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, I64.encode(items[i]));
        }
        _assertIsolated(I64Arr.encode(items), expected);
    }

    function testFuzz_I128ArrMatchesReference(
        int128[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, I128.encode(items[i]));
        }
        _assertIsolated(I128Arr.encode(items), expected);
    }

    function testFuzz_I256ArrMatchesReference(
        int256[] memory items
    ) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, I256.encode(items[i]));
        }
        _assertIsolated(I256Arr.encode(items), expected);
    }

    function testFuzz_BoolArrMatchesReference(bool[] memory items) public pure {
        bytes memory expected = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            expected = bytes.concat(expected, Bool.encode(items[i]));
        }
        _assertIsolated(BoolArr.encode(items), expected);
    }

    // ===== XCM =====

    // Payloads of varied lengths. `encode` does not interpret them.
    function _instructions(
        uint256 count,
        uint256 salt
    ) private pure returns (Instruction[] memory out) {
        out = new Instruction[](count);
        for (uint256 i = 0; i < count; ++i) {
            out[i] = Instruction({
                variant: InstructionVariant(
                    uint256(keccak256(abi.encode(salt, i))) % 52
                ),
                payload: _pattern(
                    uint256(keccak256(abi.encode(i, salt))) % 70,
                    i
                )
            });
        }
    }

    function _checkXcmEncode(uint256 count, uint256 salt) private pure {
        Instruction[] memory instructions = _instructions(count, salt);
        bytes memory expected = Compact.encode(count);
        for (uint256 i = 0; i < count; ++i) {
            expected = bytes.concat(
                expected,
                InstructionCodec.encode(instructions[i])
            );
        }
        _assertIsolated(
            XcmCodec.encode(fromInstructions(instructions)),
            expected
        );
    }

    // Covers both encoding strategies, on each side of the threshold between them.
    function testXcmEncodeAroundThreshold() public pure {
        uint256[8] memory counts = [uint256(0), 1, 31, 32, 33, 63, 64, 100];
        for (uint256 i = 0; i < counts.length; ++i) {
            _checkXcmEncode(counts[i], i);
        }
    }

    function testFuzz_XcmEncodeMatchesReference(
        uint8 count,
        uint256 salt
    ) public pure {
        _checkXcmEncode(bound(count, 0, 80), salt);
    }

    function testBuilderAppendsInOrderAndKeepsEarlierPrograms() public pure {
        Xcm memory base = XcmBuilder.create().clearOrigin().clearError();
        bytes memory baseBefore = XcmCodec.encode(base);

        // Two programs branching off the same base must not affect it or each other.
        Xcm memory first = base.refundSurplus();
        Xcm memory second = base.clearTopic();

        assertEq(XcmCodec.encode(base), baseBefore);
        assertEq(baseBefore, hex"080a17");
        assertEq(XcmCodec.encode(first), hex"0c0a1714");
        assertEq(XcmCodec.encode(second), hex"0c0a172d");
    }
}
