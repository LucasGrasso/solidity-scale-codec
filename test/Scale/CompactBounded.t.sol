// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Compact} from "../../src/Scale/Compact/Compact.sol";
import {UnsignedUtils} from "../../src/Utils/UnsignedUtils.sol";

contract Harness {
    function bounded(
        bytes memory d,
        uint256 o,
        uint256 m
    ) external pure returns (uint256) {
        return Compact.encodedSizeAtBounded(d, o, m);
    }

    function reference_(
        bytes memory d,
        uint256 o,
        uint256 m
    ) external pure returns (uint256 n) {
        uint256 v;
        (v, n) = Compact.decodeAt(d, o);
        uint256 max = type(uint256).max >> (256 - m * 8);
        if (v > max) revert UnsignedUtils.NumberTooLarge(v, max);
    }
}

/// encodedSizeAtBounded must agree with decodeAt + range check, including the revert data.
contract CompactBoundedTest is Test {
    Harness h = new Harness();

    function _check(bytes memory d, uint256 o, uint256 m) internal view {
        (bool ok1, bytes memory r1) = address(h).staticcall(
            abi.encodeCall(Harness.bounded, (d, o, m))
        );
        (bool ok2, bytes memory r2) = address(h).staticcall(
            abi.encodeCall(Harness.reference_, (d, o, m))
        );
        assertEq(ok1, ok2);
        assertEq(r1, r2);
    }

    function testFuzz_Bounded(bytes memory d, uint8 o, uint8 sel) public view {
        uint256 m = [uint256(4), 8, 16, 32][sel % 4];
        _check(d, d.length == 0 ? 0 : o % (d.length + 1), m);
    }

    function testFuzz_BoundedValid(
        uint256 v,
        uint8 sel,
        uint8 trunc
    ) public view {
        uint256 m = [uint256(4), 8, 16, 32][sel % 4];
        bytes memory e = Compact.encode(v);
        _check(e, 0, m);
        assembly {
            mstore(e, mod(trunc, add(mload(e), 1)))
        }
        _check(e, 0, m);
    }

    function testFuzz_BoundedHeader(
        uint8 header,
        bytes32 rest,
        uint8 len
    ) public view {
        bytes memory d = abi.encodePacked(header, rest, rest);
        assembly {
            mstore(d, add(1, mod(len, 65)))
        }
        _check(d, 0, 4);
        _check(d, 0, 8);
        _check(d, 0, 16);
        _check(d, 0, 32);
    }
}
