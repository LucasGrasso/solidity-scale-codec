// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {LittleEndianU8} from "../../src/LittleEndian/LittleEndianU8.sol";
import {LittleEndianU16} from "../../src/LittleEndian/LittleEndianU16.sol";
import {LittleEndianU32} from "../../src/LittleEndian/LittleEndianU32.sol";
import {LittleEndianU64} from "../../src/LittleEndian/LittleEndianU64.sol";
import {LittleEndianU128} from "../../src/LittleEndian/LittleEndianU128.sol";
import {LittleEndianU256} from "../../src/LittleEndian/LittleEndianU256.sol";

/// @title LittleEndian – Formal Verification
/// @dev Properties verified (for each width U8, U16, U32, U64, U128, U256):
///   - Round-trip: fromLE(toLE(x)) == x
///   - Byte order: byte[i] == (x >> (8*i)) & 0xFF (LSB first per LE definition)
contract LittleEndianFvTest is Test {
    // ===== U8 =====

    function check_roundTrip_U8(uint8 x) public pure {
        bytes memory packed = abi.encodePacked(
            LittleEndianU8.toLittleEndian(x)
        );
        assertEq(LittleEndianU8.fromLittleEndian(packed, 0), x);
    }

    function check_identity_U8(uint8 x) public pure {
        assertEq(uint8(LittleEndianU8.toLittleEndian(x)), x);
    }

    // ===== U16 =====

    function check_roundTrip_U16(uint16 x) public pure {
        bytes memory packed = abi.encodePacked(
            LittleEndianU16.toLittleEndian(x)
        );
        assertEq(LittleEndianU16.fromLittleEndian(packed, 0), x);
    }

    function check_byteOrder_U16(uint16 x) public pure {
        bytes2 le = LittleEndianU16.toLittleEndian(x);
        assertEq(uint8(le[0]), uint8(x & 0xFF));
        assertEq(uint8(le[1]), uint8((x >> 8) & 0xFF));
    }

    // ===== U32 =====

    function check_roundTrip_U32(uint32 x) public pure {
        bytes memory packed = abi.encodePacked(
            LittleEndianU32.toLittleEndian(x)
        );
        assertEq(LittleEndianU32.fromLittleEndian(packed, 0), x);
    }

    function check_byteOrder_U32(uint32 x) public pure {
        bytes4 le = LittleEndianU32.toLittleEndian(x);
        assertEq(uint8(le[0]), uint8(x & 0xFF));
        assertEq(uint8(le[1]), uint8((x >> 8) & 0xFF));
        assertEq(uint8(le[2]), uint8((x >> 16) & 0xFF));
        assertEq(uint8(le[3]), uint8((x >> 24) & 0xFF));
    }

    // ===== U64 =====

    function check_roundTrip_U64(uint64 x) public pure {
        bytes memory packed = abi.encodePacked(
            LittleEndianU64.toLittleEndian(x)
        );
        assertEq(LittleEndianU64.fromLittleEndian(packed, 0), x);
    }

    function check_byteOrder_U64(uint64 x) public pure {
        bytes8 le = LittleEndianU64.toLittleEndian(x);
        for (uint256 i = 0; i < 8; i++) {
            assertEq(uint8(le[i]), uint8(uint64(x >> (8 * i)) & 0xFF));
        }
    }

    // ===== U128 =====

    function check_roundTrip_U128(uint128 x) public pure {
        bytes memory packed = abi.encodePacked(
            LittleEndianU128.toLittleEndian(x)
        );
        assertEq(LittleEndianU128.fromLittleEndian(packed, 0), x);
    }

    function check_byteOrder_U128(uint128 x) public pure {
        bytes16 le = LittleEndianU128.toLittleEndian(x);
        for (uint256 i = 0; i < 16; i++) {
            assertEq(uint8(le[i]), uint8(uint128(x >> (8 * i)) & 0xFF));
        }
    }

    // ===== U256 =====

    function check_roundTrip_U256(uint256 x) public pure {
        bytes memory packed = abi.encodePacked(
            LittleEndianU256.toLittleEndian(x)
        );
        assertEq(LittleEndianU256.fromLittleEndian(packed, 0), x);
    }

    function check_byteOrder_U256(uint256 x) public pure {
        bytes32 le = LittleEndianU256.toLittleEndian(x);
        for (uint256 i = 0; i < 32; i++) {
            assertEq(uint8(le[i]), uint8((x >> (8 * i)) & 0xFF));
        }
    }
}
