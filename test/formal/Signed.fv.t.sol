// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {I8} from "../../src/Scale/Signed/I8.sol";
import {I16} from "../../src/Scale/Signed/I16.sol";
import {I32} from "../../src/Scale/Signed/I32.sol";
import {I64} from "../../src/Scale/Signed/I64.sol";
import {I128} from "../../src/Scale/Signed/I128.sol";
import {I256} from "../../src/Scale/Signed/I256.sol";
import {U8} from "../../src/Scale/Unsigned/U8.sol";
import {U16} from "../../src/Scale/Unsigned/U16.sol";
import {U32} from "../../src/Scale/Unsigned/U32.sol";
import {U64} from "../../src/Scale/Unsigned/U64.sol";
import {U128} from "../../src/Scale/Unsigned/U128.sol";
import {U256} from "../../src/Scale/Unsigned/U256.sol";

/// @title Signed – Formal Verification
/// @dev Properties verified (for each width I8, I16, I32, I64, I128, I256):
///   - Round-trip: decode(encode(x)) == x
///   - Two's complement LE: encode(intN) == encode(uint(intN)) (bit-identical)
///   - Size consistency: encodedSizeAt(encode(x), 0) == width_bytes
contract SignedFvTest is Test {
    // ===== I8 =====

    function check_I8_roundTrip(int8 x) public pure {
        assertEq(I8.decode(I8.encode(x)), x);
    }

    function check_I8_twosComplement(int8 x) public pure {
        assertEq(I8.encode(x), U8.encode(uint8(x)));
    }

    function check_I8_size(int8 x) public pure {
        assertEq(I8.encodedSizeAt(I8.encode(x), 0), 1);
    }

    // ===== I16 =====

    function check_I16_roundTrip(int16 x) public pure {
        assertEq(I16.decode(I16.encode(x)), x);
    }

    function check_I16_twosComplement(int16 x) public pure {
        assertEq(I16.encode(x), U16.encode(uint16(x)));
    }

    function check_I16_size(int16 x) public pure {
        assertEq(I16.encodedSizeAt(I16.encode(x), 0), 2);
    }

    // ===== I32 =====

    function check_I32_roundTrip(int32 x) public pure {
        assertEq(I32.decode(I32.encode(x)), x);
    }

    function check_I32_twosComplement(int32 x) public pure {
        assertEq(I32.encode(x), U32.encode(uint32(x)));
    }

    function check_I32_size(int32 x) public pure {
        assertEq(I32.encodedSizeAt(I32.encode(x), 0), 4);
    }

    // ===== I64 =====

    function check_I64_roundTrip(int64 x) public pure {
        assertEq(I64.decode(I64.encode(x)), x);
    }

    function check_I64_twosComplement(int64 x) public pure {
        assertEq(I64.encode(x), U64.encode(uint64(x)));
    }

    function check_I64_size(int64 x) public pure {
        assertEq(I64.encodedSizeAt(I64.encode(x), 0), 8);
    }

    // ===== I128 =====

    function check_I128_roundTrip(int128 x) public pure {
        assertEq(I128.decode(I128.encode(x)), x);
    }

    function check_I128_twosComplement(int128 x) public pure {
        assertEq(I128.encode(x), U128.encode(uint128(x)));
    }

    function check_I128_size(int128 x) public pure {
        assertEq(I128.encodedSizeAt(I128.encode(x), 0), 16);
    }

    // ===== I256 =====

    function check_I256_roundTrip(int256 x) public pure {
        assertEq(I256.decode(I256.encode(x)), x);
    }

    function check_I256_twosComplement(int256 x) public pure {
        assertEq(I256.encode(x), U256.encode(uint256(x)));
    }

    function check_I256_size(int256 x) public pure {
        assertEq(I256.encodedSizeAt(I256.encode(x), 0), 32);
    }
}
