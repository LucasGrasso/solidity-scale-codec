// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {U8Arr} from "../../src/Scale/Array/U8Arr.sol";
import {U16Arr} from "../../src/Scale/Array/U16Arr.sol";
import {U32Arr} from "../../src/Scale/Array/U32Arr.sol";
import {U64Arr} from "../../src/Scale/Array/U64Arr.sol";
import {U128Arr} from "../../src/Scale/Array/U128Arr.sol";
import {U256Arr} from "../../src/Scale/Array/U256Arr.sol";
import {I8Arr} from "../../src/Scale/Array/I8Arr.sol";
import {I16Arr} from "../../src/Scale/Array/I16Arr.sol";
import {I32Arr} from "../../src/Scale/Array/I32Arr.sol";
import {I64Arr} from "../../src/Scale/Array/I64Arr.sol";
import {I128Arr} from "../../src/Scale/Array/I128Arr.sol";
import {I256Arr} from "../../src/Scale/Array/I256Arr.sol";
import {BoolArr} from "../../src/Scale/Array/BoolArr.sol";
import {Compact} from "../../src/Scale/Compact/Compact.sol";

/// @title Array – Formal Verification
/// @dev Properties verified (bounded to 2-element arrays):
///   - Round-trip: decode(encode(arr)) == arr
///   - Compact length prefix: first bytes encode array length (checked for U8Arr as representative)
///   - Size consistency: encodedSizeAt(encode(arr), 0) == encode(arr).length
contract ArrayFvTest is Test {
    // ===== U8Arr =====

    function check_U8Arr_roundTrip(uint8 a, uint8 b) public pure {
        uint8[] memory arr = new uint8[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U8Arr.encode(arr);
        (uint8[] memory decoded, ) = U8Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_U8Arr_compactPrefix(uint8 a, uint8 b) public pure {
        uint8[] memory arr = new uint8[](2);
        arr[0] = a;
        arr[1] = b;
        (uint256 length, ) = Compact.decode(U8Arr.encode(arr));
        assertEq(length, 2);
    }

    function check_U8Arr_size(uint8 a, uint8 b) public pure {
        uint8[] memory arr = new uint8[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U8Arr.encode(arr);
        assertEq(U8Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== U16Arr =====

    function check_U16Arr_roundTrip(uint16 a, uint16 b) public pure {
        uint16[] memory arr = new uint16[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U16Arr.encode(arr);
        (uint16[] memory decoded, ) = U16Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_U16Arr_size(uint16 a, uint16 b) public pure {
        uint16[] memory arr = new uint16[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U16Arr.encode(arr);
        assertEq(U16Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== U32Arr =====

    function check_U32Arr_roundTrip(uint32 a, uint32 b) public pure {
        uint32[] memory arr = new uint32[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U32Arr.encode(arr);
        (uint32[] memory decoded, ) = U32Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_U32Arr_size(uint32 a, uint32 b) public pure {
        uint32[] memory arr = new uint32[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U32Arr.encode(arr);
        assertEq(U32Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== U64Arr =====

    function check_U64Arr_roundTrip(uint64 a, uint64 b) public pure {
        uint64[] memory arr = new uint64[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U64Arr.encode(arr);
        (uint64[] memory decoded, ) = U64Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_U64Arr_size(uint64 a, uint64 b) public pure {
        uint64[] memory arr = new uint64[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U64Arr.encode(arr);
        assertEq(U64Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== U128Arr =====

    function check_U128Arr_roundTrip(uint128 a, uint128 b) public pure {
        uint128[] memory arr = new uint128[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U128Arr.encode(arr);
        (uint128[] memory decoded, ) = U128Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_U128Arr_size(uint128 a, uint128 b) public pure {
        uint128[] memory arr = new uint128[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U128Arr.encode(arr);
        assertEq(U128Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== U256Arr =====

    function check_U256Arr_roundTrip(uint256 a, uint256 b) public pure {
        uint256[] memory arr = new uint256[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U256Arr.encode(arr);
        (uint256[] memory decoded, ) = U256Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_U256Arr_size(uint256 a, uint256 b) public pure {
        uint256[] memory arr = new uint256[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = U256Arr.encode(arr);
        assertEq(U256Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== I8Arr =====

    function check_I8Arr_roundTrip(int8 a, int8 b) public pure {
        int8[] memory arr = new int8[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I8Arr.encode(arr);
        (int8[] memory decoded, ) = I8Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_I8Arr_size(int8 a, int8 b) public pure {
        int8[] memory arr = new int8[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I8Arr.encode(arr);
        assertEq(I8Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== I16Arr =====

    function check_I16Arr_roundTrip(int16 a, int16 b) public pure {
        int16[] memory arr = new int16[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I16Arr.encode(arr);
        (int16[] memory decoded, ) = I16Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_I16Arr_size(int16 a, int16 b) public pure {
        int16[] memory arr = new int16[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I16Arr.encode(arr);
        assertEq(I16Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== I32Arr =====

    function check_I32Arr_roundTrip(int32 a, int32 b) public pure {
        int32[] memory arr = new int32[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I32Arr.encode(arr);
        (int32[] memory decoded, ) = I32Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_I32Arr_size(int32 a, int32 b) public pure {
        int32[] memory arr = new int32[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I32Arr.encode(arr);
        assertEq(I32Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== I64Arr =====

    function check_I64Arr_roundTrip(int64 a, int64 b) public pure {
        int64[] memory arr = new int64[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I64Arr.encode(arr);
        (int64[] memory decoded, ) = I64Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_I64Arr_size(int64 a, int64 b) public pure {
        int64[] memory arr = new int64[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I64Arr.encode(arr);
        assertEq(I64Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== I128Arr =====

    function check_I128Arr_roundTrip(int128 a, int128 b) public pure {
        int128[] memory arr = new int128[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I128Arr.encode(arr);
        (int128[] memory decoded, ) = I128Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_I128Arr_size(int128 a, int128 b) public pure {
        int128[] memory arr = new int128[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I128Arr.encode(arr);
        assertEq(I128Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== I256Arr =====

    function check_I256Arr_roundTrip(int256 a, int256 b) public pure {
        int256[] memory arr = new int256[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I256Arr.encode(arr);
        (int256[] memory decoded, ) = I256Arr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_I256Arr_size(int256 a, int256 b) public pure {
        int256[] memory arr = new int256[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = I256Arr.encode(arr);
        assertEq(I256Arr.encodedSizeAt(encoded, 0), encoded.length);
    }

    // ===== BoolArr =====

    function check_BoolArr_roundTrip(bool a, bool b) public pure {
        bool[] memory arr = new bool[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = BoolArr.encode(arr);
        (bool[] memory decoded, ) = BoolArr.decode(encoded);
        assertEq(decoded[0], a);
        assertEq(decoded[1], b);
    }

    function check_BoolArr_size(bool a, bool b) public pure {
        bool[] memory arr = new bool[](2);
        arr[0] = a;
        arr[1] = b;
        bytes memory encoded = BoolArr.encode(arr);
        assertEq(BoolArr.encodedSizeAt(encoded, 0), encoded.length);
    }
}
