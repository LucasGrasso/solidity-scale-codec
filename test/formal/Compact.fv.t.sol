// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Compact} from "../../src/Scale/Compact/Compact.sol";

/// @title Compact – Formal Verification
/// @dev Properties verified:
///   - Round-trip: decode(encode(x)) == x (per mode)
///   - Mode selection: correct mode bits for value range
///   - Canonicality: smallest valid mode is always used
///   - Size consistency: encodedSizeAt(encode(x), 0) == encode(x).length
contract CompactFvTest is Test {
    // ===== Single-byte mode (0 ≤ n < 2^6) =====

    function check_single_roundTrip(uint256 x) public pure {
        vm.assume(x < 64);
        (uint256 decoded, ) = Compact.decode(Compact.encode(x));
        assertEq(decoded, x);
    }

    function check_single_modeBits(uint256 x) public pure {
        vm.assume(x < 64);
        bytes memory e = Compact.encode(x);
        assertEq(e.length, 1);
        assertEq(uint8(e[0]) & 0x03, 0x00);
    }

    function check_single_size(uint256 x) public pure {
        vm.assume(x < 64);
        bytes memory e = Compact.encode(x);
        assertEq(Compact.encodedSizeAt(e, 0), e.length);
    }

    // ===== Two-byte mode (2^6 ≤ n < 2^14) =====

    function check_two_roundTrip(uint256 x) public pure {
        vm.assume(x >= 64 && x < 16384);
        (uint256 decoded, ) = Compact.decode(Compact.encode(x));
        assertEq(decoded, x);
    }

    function check_two_modeBits(uint256 x) public pure {
        vm.assume(x >= 64 && x < 16384);
        bytes memory e = Compact.encode(x);
        assertEq(e.length, 2);
        assertEq(uint8(e[0]) & 0x03, 0x01);
    }

    function check_two_size(uint256 x) public pure {
        vm.assume(x >= 64 && x < 16384);
        bytes memory e = Compact.encode(x);
        assertEq(Compact.encodedSizeAt(e, 0), e.length);
    }

    // ===== Four-byte mode (2^14 ≤ n < 2^30) =====

    function check_four_roundTrip(uint256 x) public pure {
        vm.assume(x >= 16384 && x < 1073741824);
        (uint256 decoded, ) = Compact.decode(Compact.encode(x));
        assertEq(decoded, x);
    }

    function check_four_modeBits(uint256 x) public pure {
        vm.assume(x >= 16384 && x < 1073741824);
        bytes memory e = Compact.encode(x);
        assertEq(e.length, 4);
        assertEq(uint8(e[0]) & 0x03, 0x02);
    }

    function check_four_size(uint256 x) public pure {
        vm.assume(x >= 16384 && x < 1073741824);
        bytes memory e = Compact.encode(x);
        assertEq(Compact.encodedSizeAt(e, 0), e.length);
    }

    // ===== Big-integer mode (n ≥ 2^30) =====

    function check_big_roundTrip(uint256 x) public pure {
        vm.assume(x >= 1073741824);
        (uint256 decoded, ) = Compact.decode(Compact.encode(x));
        assertEq(decoded, x);
    }

    function check_big_modeBits(uint256 x) public pure {
        vm.assume(x >= 1073741824);
        bytes memory e = Compact.encode(x);

        uint8 m = 0;
        uint256 tmp = x;
        while (tmp > 0) {
            tmp >>= 8;
            m++;
        }
        if (m < 4) m = 4;

        assertEq(e.length, 1 + uint256(m));
        assertEq(uint8(e[0]), uint8(((m - 4) << 2) | 0x03));
    }

    function check_big_size(uint256 x) public pure {
        vm.assume(x >= 1073741824);
        bytes memory e = Compact.encode(x);
        assertEq(Compact.encodedSizeAt(e, 0), e.length);
    }
}
