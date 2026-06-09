// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Bytes} from "../../src/Scale/Bytes/Bytes.sol";
import {Bytes2} from "../../src/Scale/Bytes/Bytes2.sol";
import {Bytes4} from "../../src/Scale/Bytes/Bytes4.sol";
import {Bytes8} from "../../src/Scale/Bytes/Bytes8.sol";
import {Bytes16} from "../../src/Scale/Bytes/Bytes16.sol";
import {Bytes32} from "../../src/Scale/Bytes/Bytes32.sol";
import {Compact} from "../../src/Scale/Compact/Compact.sol";

/// @title Bytes/BytesN – Formal Verification
/// @dev Properties verified:
///   BytesN (fixed): round-trip, raw encoding (no transform), size consistency
///   Bytes (variable): round-trip, compact-prefixed length, size consistency
contract BytesFvTest is Test {
    // ===== Bytes2 =====

    function check_Bytes2_roundTrip(bytes2 x) public pure {
        assertEq(Bytes2.decode(Bytes2.encode(x)), x);
    }

    function check_Bytes2_rawEncoding(bytes2 x) public pure {
        assertEq(Bytes2.encode(x), abi.encodePacked(x));
    }

    function check_Bytes2_size(bytes2 x) public pure {
        assertEq(Bytes2.encodedSizeAt(Bytes2.encode(x), 0), 2);
    }

    // ===== Bytes4 =====

    function check_Bytes4_roundTrip(bytes4 x) public pure {
        assertEq(Bytes4.decode(Bytes4.encode(x)), x);
    }

    function check_Bytes4_rawEncoding(bytes4 x) public pure {
        assertEq(Bytes4.encode(x), abi.encodePacked(x));
    }

    function check_Bytes4_size(bytes4 x) public pure {
        assertEq(Bytes4.encodedSizeAt(Bytes4.encode(x), 0), 4);
    }

    // ===== Bytes8 =====

    function check_Bytes8_roundTrip(bytes8 x) public pure {
        assertEq(Bytes8.decode(Bytes8.encode(x)), x);
    }

    function check_Bytes8_rawEncoding(bytes8 x) public pure {
        assertEq(Bytes8.encode(x), abi.encodePacked(x));
    }

    function check_Bytes8_size(bytes8 x) public pure {
        assertEq(Bytes8.encodedSizeAt(Bytes8.encode(x), 0), 8);
    }

    // ===== Bytes16 =====

    function check_Bytes16_roundTrip(bytes16 x) public pure {
        assertEq(Bytes16.decode(Bytes16.encode(x)), x);
    }

    function check_Bytes16_rawEncoding(bytes16 x) public pure {
        assertEq(Bytes16.encode(x), abi.encodePacked(x));
    }

    function check_Bytes16_size(bytes16 x) public pure {
        assertEq(Bytes16.encodedSizeAt(Bytes16.encode(x), 0), 16);
    }

    // ===== Bytes32 =====

    function check_Bytes32_roundTrip(bytes32 x) public pure {
        assertEq(Bytes32.decode(Bytes32.encode(x)), x);
    }

    function check_Bytes32_rawEncoding(bytes32 x) public pure {
        assertEq(Bytes32.encode(x), abi.encodePacked(x));
    }

    function check_Bytes32_size(bytes32 x) public pure {
        assertEq(Bytes32.encodedSizeAt(Bytes32.encode(x), 0), 32);
    }

    // ===== Bytes (variable-length, bounded to 8 bytes for tractability) =====

    function check_Bytes_roundTrip_8(bytes8 raw) public pure {
        bytes memory input = abi.encodePacked(raw);
        bytes memory encoded = Bytes.encode(input);
        (bytes memory decoded, ) = Bytes.decode(encoded);

        assertEq(decoded.length, input.length);
        for (uint256 i = 0; i < 8; i++) {
            assertEq(decoded[i], input[i]);
        }
    }

    function check_Bytes_compactPrefix_8(bytes8 raw) public pure {
        bytes memory input = abi.encodePacked(raw);
        bytes memory encoded = Bytes.encode(input);
        (uint256 decodedLen, ) = Compact.decode(encoded);
        assertEq(decodedLen, 8);
    }

    function check_Bytes_size_8(bytes8 raw) public pure {
        bytes memory input = abi.encodePacked(raw);
        bytes memory encoded = Bytes.encode(input);
        assertEq(Bytes.encodedSizeAt(encoded, 0), encoded.length);
    }
}
