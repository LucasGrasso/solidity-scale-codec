// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Every first byte of every XCM enum. Sizing and decoding must both reject a byte that is not the index
// of a variant (past the last variant, or reserved) with the enum's variant error and that byte. A byte
// that is a variant may fail on the zero bytes after it, but not with that error.

import {Test} from "forge-std/Test.sol";
import {AssetFilterCodec} from "../../src/Xcm/v5/AssetFilter/AssetFilterCodec.sol";
import {AssetInstanceCodec} from "../../src/Xcm/v5/AssetInstance/AssetInstanceCodec.sol";
import {AssetTransferFilterCodec} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilterCodec.sol";
import {BodyIdCodec} from "../../src/Xcm/v5/BodyId/BodyIdCodec.sol";
import {BodyPartCodec} from "../../src/Xcm/v5/BodyPart/BodyPartCodec.sol";
import {FungibilityCodec} from "../../src/Xcm/v5/Fungibility/FungibilityCodec.sol";
import {HintCodec} from "../../src/Xcm/v5/Hint/HintCodec.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {JunctionCodec} from "../../src/Xcm/v5/Junction/JunctionCodec.sol";
import {NetworkIdCodec} from "../../src/Xcm/v5/NetworkId/NetworkIdCodec.sol";
import {OriginKindCodec} from "../../src/Xcm/v5/OriginKind/OriginKindCodec.sol";
import {ResponseCodec} from "../../src/Xcm/v5/Response/ResponseCodec.sol";
import {WeightLimitCodec} from "../../src/Xcm/v5/WeightLimit/WeightLimitCodec.sol";
import {WildAssetCodec} from "../../src/Xcm/v5/WildAsset/WildAssetCodec.sol";
import {WildFungibilityCodec} from "../../src/Xcm/v5/WildFungibility/WildFungibilityCodec.sol";
import {XcmErrorCodec} from "../../src/Xcm/v5/XcmError/XcmErrorCodec.sol";
import {MaybeErrorCodeCodec} from "../../src/Xcm/v3/MaybeErrorCode/MaybeErrorCodeCodec.sol";
import {JunctionsCodec} from "../../src/Xcm/v5/Junctions/JunctionsCodec.sol";

contract VariantHarness {
    function sizeAssetFilter(
        bytes memory data
    ) external pure returns (uint256) {
        return AssetFilterCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetFilter(bytes memory data) external pure {
        AssetFilterCodec.decode(data);
    }

    function sizeAssetInstance(
        bytes memory data
    ) external pure returns (uint256) {
        return AssetInstanceCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetInstance(bytes memory data) external pure {
        AssetInstanceCodec.decode(data);
    }

    function sizeAssetTransferFilter(
        bytes memory data
    ) external pure returns (uint256) {
        return AssetTransferFilterCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetTransferFilter(bytes memory data) external pure {
        AssetTransferFilterCodec.decode(data);
    }

    function sizeBodyId(bytes memory data) external pure returns (uint256) {
        return BodyIdCodec.encodedSizeAt(data, 0);
    }

    function decodeBodyId(bytes memory data) external pure {
        BodyIdCodec.decode(data);
    }

    function sizeBodyPart(bytes memory data) external pure returns (uint256) {
        return BodyPartCodec.encodedSizeAt(data, 0);
    }

    function decodeBodyPart(bytes memory data) external pure {
        BodyPartCodec.decode(data);
    }

    function sizeFungibility(
        bytes memory data
    ) external pure returns (uint256) {
        return FungibilityCodec.encodedSizeAt(data, 0);
    }

    function decodeFungibility(bytes memory data) external pure {
        FungibilityCodec.decode(data);
    }

    function sizeHint(bytes memory data) external pure returns (uint256) {
        return HintCodec.encodedSizeAt(data, 0);
    }

    function decodeHint(bytes memory data) external pure {
        HintCodec.decode(data);
    }

    function sizeInstruction(
        bytes memory data
    ) external pure returns (uint256) {
        return InstructionCodec.encodedSizeAt(data, 0);
    }

    function decodeInstruction(bytes memory data) external pure {
        InstructionCodec.decode(data);
    }

    function sizeJunction(bytes memory data) external pure returns (uint256) {
        return JunctionCodec.encodedSizeAt(data, 0);
    }

    function decodeJunction(bytes memory data) external pure {
        JunctionCodec.decode(data);
    }

    function sizeNetworkId(bytes memory data) external pure returns (uint256) {
        return NetworkIdCodec.encodedSizeAt(data, 0);
    }

    function decodeNetworkId(bytes memory data) external pure {
        NetworkIdCodec.decode(data);
    }

    function sizeOriginKind(bytes memory data) external pure returns (uint256) {
        return OriginKindCodec.encodedSizeAt(data, 0);
    }

    function decodeOriginKind(bytes memory data) external pure {
        OriginKindCodec.decode(data);
    }

    function sizeResponse(bytes memory data) external pure returns (uint256) {
        return ResponseCodec.encodedSizeAt(data, 0);
    }

    function decodeResponse(bytes memory data) external pure {
        ResponseCodec.decode(data);
    }

    function sizeWeightLimit(
        bytes memory data
    ) external pure returns (uint256) {
        return WeightLimitCodec.encodedSizeAt(data, 0);
    }

    function decodeWeightLimit(bytes memory data) external pure {
        WeightLimitCodec.decode(data);
    }

    function sizeWildAsset(bytes memory data) external pure returns (uint256) {
        return WildAssetCodec.encodedSizeAt(data, 0);
    }

    function decodeWildAsset(bytes memory data) external pure {
        WildAssetCodec.decode(data);
    }

    function sizeWildFungibility(
        bytes memory data
    ) external pure returns (uint256) {
        return WildFungibilityCodec.encodedSizeAt(data, 0);
    }

    function decodeWildFungibility(bytes memory data) external pure {
        WildFungibilityCodec.decode(data);
    }

    function sizeXcmError(bytes memory data) external pure returns (uint256) {
        return XcmErrorCodec.encodedSizeAt(data, 0);
    }

    function decodeXcmError(bytes memory data) external pure {
        XcmErrorCodec.decode(data);
    }

    function sizeMaybeErrorCode(
        bytes memory data
    ) external pure returns (uint256) {
        return MaybeErrorCodeCodec.encodedSizeAt(data, 0);
    }

    function decodeMaybeErrorCode(bytes memory data) external pure {
        MaybeErrorCodeCodec.decode(data);
    }

    function sizeJunctions(bytes memory data) external pure returns (uint256) {
        return JunctionsCodec.encodedSizeAt(data, 0);
    }

    function decodeJunctions(bytes memory data) external pure {
        JunctionsCodec.decode(data);
    }
}

contract VariantRejectionTest is Test {
    VariantHarness private harness;

    function setUp() public {
        harness = new VariantHarness();
    }

    /// 2 indices.
    function testAssetFilterRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeAssetFilter,
                harness.decodeAssetFilter,
                b,
                b < 2,
                AssetFilterCodec.InvalidAssetFilterVariant.selector
            );
        }
    }

    /// 6 indices.
    function testAssetInstanceRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeAssetInstance,
                harness.decodeAssetInstance,
                b,
                b < 6,
                AssetInstanceCodec.InvalidAssetInstanceVariant.selector
            );
        }
    }

    /// 3 indices.
    function testAssetTransferFilterRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeAssetTransferFilter,
                harness.decodeAssetTransferFilter,
                b,
                b < 3,
                AssetTransferFilterCodec
                    .InvalidAssetTransferFilterVariant
                    .selector
            );
        }
    }

    /// 10 indices.
    function testBodyIdRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeBodyId,
                harness.decodeBodyId,
                b,
                b < 10,
                BodyIdCodec.InvalidBodyIdVariant.selector
            );
        }
    }

    /// 5 indices.
    function testBodyPartRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeBodyPart,
                harness.decodeBodyPart,
                b,
                b < 5,
                BodyPartCodec.InvalidBodyPartVariant.selector
            );
        }
    }

    /// 2 indices.
    function testFungibilityRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeFungibility,
                harness.decodeFungibility,
                b,
                b < 2,
                FungibilityCodec.InvalidFungibilityVariant.selector
            );
        }
    }

    /// 1 indices.
    function testHintRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeHint,
                harness.decodeHint,
                b,
                b < 1,
                HintCodec.InvalidHintVariant.selector
            );
        }
    }

    /// 52 indices.
    function testInstructionRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeInstruction,
                harness.decodeInstruction,
                b,
                b < 52,
                InstructionCodec.InvalidInstructionVariant.selector
            );
        }
    }

    /// 10 indices.
    function testJunctionRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeJunction,
                harness.decodeJunction,
                b,
                b < 10,
                JunctionCodec.InvalidJunctionVariant.selector
            );
        }
    }

    /// 11 indices. Indices 4, 5, 6 are reserved.
    function testNetworkIdRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeNetworkId,
                harness.decodeNetworkId,
                b,
                b < 11 && b != 4 && b != 5 && b != 6,
                NetworkIdCodec.InvalidNetworkIdVariant.selector
            );
        }
    }

    /// 4 indices.
    function testOriginKindRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeOriginKind,
                harness.decodeOriginKind,
                b,
                b < 4,
                OriginKindCodec.InvalidOriginKindVariant.selector
            );
        }
    }

    /// 6 indices.
    function testResponseRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeResponse,
                harness.decodeResponse,
                b,
                b < 6,
                ResponseCodec.InvalidResponseVariant.selector
            );
        }
    }

    /// 2 indices.
    function testWeightLimitRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeWeightLimit,
                harness.decodeWeightLimit,
                b,
                b < 2,
                WeightLimitCodec.InvalidWeightLimitVariant.selector
            );
        }
    }

    /// 4 indices.
    function testWildAssetRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeWildAsset,
                harness.decodeWildAsset,
                b,
                b < 4,
                WildAssetCodec.InvalidWildAssetVariant.selector
            );
        }
    }

    /// 2 indices.
    function testWildFungibilityRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeWildFungibility,
                harness.decodeWildFungibility,
                b,
                b < 2,
                WildFungibilityCodec.InvalidWildFungibilityVariant.selector
            );
        }
    }

    /// 41 indices.
    function testXcmErrorRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeXcmError,
                harness.decodeXcmError,
                b,
                b < 41,
                XcmErrorCodec.InvalidXcmErrorVariant.selector
            );
        }
    }

    /// 3 indices.
    function testMaybeErrorCodeRejectsEveryOtherVariant() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeMaybeErrorCode,
                harness.decodeMaybeErrorCode,
                b,
                b < 3,
                MaybeErrorCodeCodec.InvalidMaybeErrorCodeVariant.selector
            );
        }
    }

    /// `Here` and `X1` to `X8`.
    function testJunctionsRejectsEveryOtherCount() public view {
        for (uint256 b = 0; b < 256; ++b) {
            _check(
                harness.sizeJunctions,
                harness.decodeJunctions,
                b,
                b <= 8,
                JunctionsCodec.InvalidJunctionsCount.selector
            );
        }
    }

    function _check(
        function(bytes memory) external pure returns (uint256) size,
        function(bytes memory) external pure decode,
        uint256 b,
        bool valid,
        bytes4 selector
    ) private view {
        // A variant byte, then zeros for whatever payload it has.
        bytes memory data = bytes.concat(bytes1(uint8(b)), new bytes(80));
        bytes memory expected = abi.encodeWithSelector(selector, b);
        (bool sized, bytes memory sizeResult) = address(size.address)
            .staticcall(abi.encodeCall(size, (data)));
        (bool decoded, bytes memory decodeResult) = address(decode.address)
            .staticcall(abi.encodeCall(decode, (data)));
        string memory context = string.concat("byte ", vm.toString(b));
        if (valid) {
            assertTrue(sized || bytes4(sizeResult) != selector, context);
            assertTrue(decoded || bytes4(decodeResult) != selector, context);
        } else {
            assertFalse(sized, context);
            assertFalse(decoded, context);
            assertEq(sizeResult, expected, context);
            assertEq(decodeResult, expected, context);
        }
    }
}
