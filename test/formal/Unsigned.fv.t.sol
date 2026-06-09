// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {U8} from "../../src/Scale/Unsigned/U8.sol";
import {U16} from "../../src/Scale/Unsigned/U16.sol";
import {U32} from "../../src/Scale/Unsigned/U32.sol";
import {U64} from "../../src/Scale/Unsigned/U64.sol";
import {U128} from "../../src/Scale/Unsigned/U128.sol";
import {U256} from "../../src/Scale/Unsigned/U256.sol";

// LittleEndian libraries are verified separately, so we can rely on their correctness here when checking the encoding is LE.
import {LittleEndianU8} from "../../src/LittleEndian/LittleEndianU8.sol";
import {LittleEndianU16} from "../../src/LittleEndian/LittleEndianU16.sol";
import {LittleEndianU32} from "../../src/LittleEndian/LittleEndianU32.sol";
import {LittleEndianU64} from "../../src/LittleEndian/LittleEndianU64.sol";
import {LittleEndianU128} from "../../src/LittleEndian/LittleEndianU128.sol";
import {LittleEndianU256} from "../../src/LittleEndian/LittleEndianU256.sol";

/// @title Unsigned – Formal Verification
/// @dev Properties verified (for each width U8, U16, U32, U64, U128, U256):
///   - Round-trip: decode(encode(x)) == x
///   - Encoding is LE: encode(x) == abi.encodePacked(toLittleEndian(x))
///   - Size consistency: encodedSizeAt(encode(x), 0) == width_bytes
contract UnsignedFvTest is Test {
    // ===== U8 =====

    function check_U8_roundTrip(uint8 x) public pure {
        assertEq(U8.decode(U8.encode(x)), x);
    }

    function check_U8_isLE(uint8 x) public pure {
        bytes memory e = U8.encode(x);
        assertEq(e[0], LittleEndianU8.toLittleEndian(x));
    }

    function check_U8_size(uint8 x) public pure {
        assertEq(U8.encodedSizeAt(U8.encode(x), 0), 1);
    }

    // ===== U16 =====

    function check_U16_roundTrip(uint16 x) public pure {
        assertEq(U16.decode(U16.encode(x)), x);
    }

    function check_U16_isLE(uint16 x) public pure {
        bytes memory e = U16.encode(x);
        bytes memory expected = abi.encodePacked(
            LittleEndianU16.toLittleEndian(x)
        );
        assertEq(e, expected);
    }

    function check_U16_size(uint16 x) public pure {
        assertEq(U16.encodedSizeAt(U16.encode(x), 0), 2);
    }

    // ===== U32 =====

    function check_U32_roundTrip(uint32 x) public pure {
        assertEq(U32.decode(U32.encode(x)), x);
    }

    function check_U32_isLE(uint32 x) public pure {
        bytes memory e = U32.encode(x);
        bytes memory expected = abi.encodePacked(
            LittleEndianU32.toLittleEndian(x)
        );
        assertEq(e, expected);
    }

    function check_U32_size(uint32 x) public pure {
        assertEq(U32.encodedSizeAt(U32.encode(x), 0), 4);
    }

    // ===== U64 =====

    function check_U64_roundTrip(uint64 x) public pure {
        assertEq(U64.decode(U64.encode(x)), x);
    }

    function check_U64_isLE(uint64 x) public pure {
        bytes memory e = U64.encode(x);
        bytes memory expected = abi.encodePacked(
            LittleEndianU64.toLittleEndian(x)
        );
        assertEq(e, expected);
    }

    function check_U64_size(uint64 x) public pure {
        assertEq(U64.encodedSizeAt(U64.encode(x), 0), 8);
    }

    // ===== U128 =====

    function check_U128_roundTrip(uint128 x) public pure {
        assertEq(U128.decode(U128.encode(x)), x);
    }

    function check_U128_isLE(uint128 x) public pure {
        bytes memory e = U128.encode(x);
        bytes memory expected = abi.encodePacked(
            LittleEndianU128.toLittleEndian(x)
        );
        assertEq(e, expected);
    }

    function check_U128_size(uint128 x) public pure {
        assertEq(U128.encodedSizeAt(U128.encode(x), 0), 16);
    }

    // ===== U256 =====

    function check_U256_roundTrip(uint256 x) public pure {
        assertEq(U256.decode(U256.encode(x)), x);
    }

    function check_U256_isLE(uint256 x) public pure {
        bytes memory e = U256.encode(x);
        bytes memory expected = abi.encodePacked(
            LittleEndianU256.toLittleEndian(x)
        );
        assertEq(e, expected);
    }

    function check_U256_size(uint256 x) public pure {
        assertEq(U256.encodedSizeAt(U256.encode(x), 0), 32);
    }
}
