// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Bool} from "../../src/Scale/Bool/Bool.sol";

/// @title Bool – Formal Verification
/// @dev Properties verified:
///   - Round-trip: decode(encode(x)) == x
///   - Encoding value: encode(false) == 0x00, encode(true) == 0x01
///   - Size consistency: encodedSizeAt(encode(x), 0) == 1
contract BoolFvTest is Test {
    function check_roundTrip(bool x) public pure {
        assertEq(Bool.decode(Bool.encode(x)), x);
    }

    function check_encodingValue(bool x) public pure {
        bytes memory encoded = Bool.encode(x);
        assertEq(encoded.length, 1);
        assertEq(uint8(encoded[0]), x ? 1 : 0);
    }

    function check_sizeConsistency(bool x) public pure {
        bytes memory encoded = Bool.encode(x);
        assertEq(Bool.encodedSizeAt(encoded, 0), 1);
    }
}
