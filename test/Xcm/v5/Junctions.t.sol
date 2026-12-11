// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {
    Junction,
    parachain,
    onlyChild,
    generalIndex,
    globalConsensus,
    palletInstance,
    generalKey,
    ParachainParams,
    GeneralIndexParams,
    GlobalConsensusParams,
    PalletInstanceParams,
    GeneralKeyParams
} from "../../../src/Xcm/v5/Junction/Junction.sol";
import {polkadot} from "../../../src/Xcm/v5/NetworkId/NetworkId.sol";
import {
    Junctions,
    here,
    fromJunction,
    fromJunctionArr
} from "../../../src/Xcm/v5/Junctions/Junctions.sol";
import {JunctionsCodec as Codec} from "../../../src/Xcm/v5/Junctions/JunctionsCodec.sol";
import {Test} from "forge-std/Test.sol";
import {LittleEndianU8} from "../../../src/LittleEndian/LittleEndianU8.sol";

contract JunctionsWrapper {
    function decode(
        bytes memory data
    ) external pure returns (Junctions memory junctions) {
        (junctions, ) = Codec.decode(data);
    }

    function makeFromJunctionArray(
        uint256 count
    ) external pure returns (Junctions memory) {
        Junction[] memory junctions = new Junction[](count);
        return fromJunctionArr(junctions);
    }
}

contract JunctionsTest is Test {
    JunctionsWrapper private wrapper;

    function setUp() public {
        wrapper = new JunctionsWrapper();
    }

    function _assertRoundTrip(
        Junctions memory value,
        bytes memory expected
    ) internal view {
        assertEq(Codec.encode(value), expected);
        assertEq(
            keccak256(abi.encode(wrapper.decode(expected))),
            keccak256(abi.encode(value))
        );
    }

    function testEncodeDecodeHere() public view {
        _assertRoundTrip(here(), hex"00");
    }

    function testEncodeDecodeX1() public view {
        _assertRoundTrip(
            fromJunction(parachain(ParachainParams({parachainId: 1000}))),
            hex"0100a10f"
        );
    }

    function testEncodeDecodeX2() public view {
        Junction[] memory junctions = new Junction[](2);
        junctions[0] = parachain(ParachainParams({parachainId: 1000}));
        junctions[1] = onlyChild();
        _assertRoundTrip(fromJunctionArr(junctions), hex"0200a10f07");
    }

    function testEncodeDecodeX3() public view {
        Junction[] memory junctions = new Junction[](3);
        junctions[0] = parachain(ParachainParams({parachainId: 1000}));
        junctions[1] = onlyChild();
        junctions[2] = generalIndex(GeneralIndexParams({index: 7}));
        _assertRoundTrip(fromJunctionArr(junctions), hex"0300a10f07051c");
    }

    /// The first `count` junctions of `junctions_x8` in `rust-encoder/output.txt`.
    function _prefix(uint256 count) private pure returns (Junctions memory) {
        Junction[] memory all = new Junction[](8);
        all[0] = parachain(ParachainParams({parachainId: 1000}));
        all[1] = onlyChild();
        all[2] = generalIndex(GeneralIndexParams({index: 7}));
        all[3] = globalConsensus(GlobalConsensusParams({network: polkadot()}));
        all[4] = palletInstance(PalletInstanceParams({instance: 1}));
        all[5] = onlyChild();
        all[6] = parachain(ParachainParams({parachainId: 2000}));
        all[7] = generalKey(
            GeneralKeyParams({
                length: 2,
                key: hex"5566aabbccdd1122334455667788000000000000000000000000000000000000"
            })
        );
        Junction[] memory junctions = new Junction[](count);
        for (uint256 i = 0; i < count; ++i) junctions[i] = all[i];
        return fromJunctionArr(junctions);
    }

    function testEncodeDecodeX4() public view {
        _assertRoundTrip(_prefix(4), hex"0400a10f07051c0902");
    }

    function testEncodeDecodeX5() public view {
        _assertRoundTrip(_prefix(5), hex"0500a10f07051c09020401");
    }

    function testEncodeDecodeX6() public view {
        _assertRoundTrip(_prefix(6), hex"0600a10f07051c0902040107");
    }

    function testEncodeDecodeX7() public view {
        _assertRoundTrip(_prefix(7), hex"0700a10f07051c090204010700411f");
    }

    function testEncodeDecodeX8() public view {
        _assertRoundTrip(
            _prefix(8),
            hex"0800a10f07051c090204010700411f06025566aabbccdd1122334455667788000000000000000000000000000000000000"
        );
    }

    function testDecodeRevertsOnInvalidCount() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                Codec.InvalidJunctionsCount.selector,
                uint8(9)
            )
        );
        wrapper.decode(hex"09");
    }

    function testDecodeRevertsOnTruncatedInnerPayload() public {
        vm.expectRevert(LittleEndianU8.OffsetOutOfBounds.selector);
        wrapper.decode(hex"0100");
    }

    function testFactoryRevertsOnTooManyJunctions() public {
        vm.expectRevert(
            abi.encodeWithSelector(Codec.InvalidJunctionsCount.selector, 9)
        );
        wrapper.makeFromJunctionArray(9);
    }
}
