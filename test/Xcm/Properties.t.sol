// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Properties of every XCM codec on any input, fuzzed:
//   - sizing and decoding accept the same inputs, and reject the others with the same error, which is
//     a custom error: never a panic or an empty revert;
//   - sizing returns the number of bytes that decoding reads; and
//   - whatever decoding accepts encodes back to the bytes it read: the encoding is canonical.
// Random bytes rarely get past the first field, so the types with reference values in
// `test/fixtures/xcm_random.json` are also fuzzed with those values, each changed in one place: a
// byte replaced, the value cut short, or a byte inserted.

import {Test} from "forge-std/Test.sol";
import {BytesUtils} from "../../src/Utils/BytesUtils.sol";
import {Instruction} from "../../src/Xcm/v5/Instruction/Instruction.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {Xcm} from "../../src/Xcm/v5/Xcm/Xcm.sol";
import {XcmCodec} from "../../src/Xcm/v5/Xcm/XcmCodec.sol";
import {Junction} from "../../src/Xcm/v5/Junction/Junction.sol";
import {JunctionCodec} from "../../src/Xcm/v5/Junction/JunctionCodec.sol";
import {NetworkId} from "../../src/Xcm/v5/NetworkId/NetworkId.sol";
import {NetworkIdCodec} from "../../src/Xcm/v5/NetworkId/NetworkIdCodec.sol";
import {Response} from "../../src/Xcm/v5/Response/Response.sol";
import {ResponseCodec} from "../../src/Xcm/v5/Response/ResponseCodec.sol";
import {Assets} from "../../src/Xcm/v5/Assets/Assets.sol";
import {AssetsCodec} from "../../src/Xcm/v5/Assets/AssetsCodec.sol";
import {XcmError} from "../../src/Xcm/v5/XcmError/XcmError.sol";
import {XcmErrorCodec} from "../../src/Xcm/v5/XcmError/XcmErrorCodec.sol";
import {AssetInstance} from "../../src/Xcm/v5/AssetInstance/AssetInstance.sol";
import {AssetInstanceCodec} from "../../src/Xcm/v5/AssetInstance/AssetInstanceCodec.sol";
import {Fungibility} from "../../src/Xcm/v5/Fungibility/Fungibility.sol";
import {FungibilityCodec} from "../../src/Xcm/v5/Fungibility/FungibilityCodec.sol";
import {WildAsset} from "../../src/Xcm/v5/WildAsset/WildAsset.sol";
import {WildAssetCodec} from "../../src/Xcm/v5/WildAsset/WildAssetCodec.sol";
import {AssetFilter} from "../../src/Xcm/v5/AssetFilter/AssetFilter.sol";
import {AssetFilterCodec} from "../../src/Xcm/v5/AssetFilter/AssetFilterCodec.sol";
import {AssetTransferFilter} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilter.sol";
import {AssetTransferFilterCodec} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilterCodec.sol";
import {BodyId} from "../../src/Xcm/v5/BodyId/BodyId.sol";
import {BodyIdCodec} from "../../src/Xcm/v5/BodyId/BodyIdCodec.sol";
import {BodyPart} from "../../src/Xcm/v5/BodyPart/BodyPart.sol";
import {BodyPartCodec} from "../../src/Xcm/v5/BodyPart/BodyPartCodec.sol";
import {Hint} from "../../src/Xcm/v5/Hint/Hint.sol";
import {HintCodec} from "../../src/Xcm/v5/Hint/HintCodec.sol";
import {WeightLimit} from "../../src/Xcm/v5/WeightLimit/WeightLimit.sol";
import {WeightLimitCodec} from "../../src/Xcm/v5/WeightLimit/WeightLimitCodec.sol";
import {Asset} from "../../src/Xcm/v5/Asset/Asset.sol";
import {AssetCodec} from "../../src/Xcm/v5/Asset/AssetCodec.sol";
import {AssetId} from "../../src/Xcm/v5/AssetId/AssetId.sol";
import {AssetIdCodec} from "../../src/Xcm/v5/AssetId/AssetIdCodec.sol";
import {Location} from "../../src/Xcm/v5/Location/Location.sol";
import {LocationCodec} from "../../src/Xcm/v5/Location/LocationCodec.sol";
import {Junctions} from "../../src/Xcm/v5/Junctions/Junctions.sol";
import {JunctionsCodec} from "../../src/Xcm/v5/Junctions/JunctionsCodec.sol";
import {Weight} from "../../src/Xcm/v5/Weight/Weight.sol";
import {WeightCodec} from "../../src/Xcm/v5/Weight/WeightCodec.sol";
import {QueryResponseInfo} from "../../src/Xcm/v5/QueryResponseInfo/QueryResponseInfo.sol";
import {QueryResponseInfoCodec} from "../../src/Xcm/v5/QueryResponseInfo/QueryResponseInfoCodec.sol";
import {PalletInfo} from "../../src/Xcm/v5/PalletInfo/PalletInfo.sol";
import {PalletInfoCodec} from "../../src/Xcm/v5/PalletInfo/PalletInfoCodec.sol";
import {OriginKind} from "../../src/Xcm/v5/OriginKind/OriginKind.sol";
import {OriginKindCodec} from "../../src/Xcm/v5/OriginKind/OriginKindCodec.sol";
import {WildFungibility} from "../../src/Xcm/v5/WildFungibility/WildFungibility.sol";
import {WildFungibilityCodec} from "../../src/Xcm/v5/WildFungibility/WildFungibilityCodec.sol";
import {MaybeErrorCode} from "../../src/Xcm/v3/MaybeErrorCode/MaybeErrorCode.sol";
import {MaybeErrorCodeCodec} from "../../src/Xcm/v3/MaybeErrorCode/MaybeErrorCodeCodec.sol";

contract PropertiesHarness {
    function sizeInstruction(
        bytes memory data
    ) external pure returns (uint256) {
        return InstructionCodec.encodedSizeAt(data, 0);
    }

    function decodeInstruction(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Instruction memory value, uint256 bytesRead) = InstructionCodec.decode(
            data
        );
        return (InstructionCodec.encode(value), bytesRead);
    }

    function sizeXcm(bytes memory data) external pure returns (uint256) {
        return XcmCodec.encodedSizeAt(data, 0);
    }

    function decodeXcm(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Xcm memory value, uint256 bytesRead) = XcmCodec.decode(data);
        return (XcmCodec.encode(value), bytesRead);
    }

    function sizeJunction(bytes memory data) external pure returns (uint256) {
        return JunctionCodec.encodedSizeAt(data, 0);
    }

    function decodeJunction(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Junction memory value, uint256 bytesRead) = JunctionCodec.decode(data);
        return (JunctionCodec.encode(value), bytesRead);
    }

    function sizeNetworkId(bytes memory data) external pure returns (uint256) {
        return NetworkIdCodec.encodedSizeAt(data, 0);
    }

    function decodeNetworkId(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (NetworkId memory value, uint256 bytesRead) = NetworkIdCodec.decode(
            data
        );
        return (NetworkIdCodec.encode(value), bytesRead);
    }

    function sizeResponse(bytes memory data) external pure returns (uint256) {
        return ResponseCodec.encodedSizeAt(data, 0);
    }

    function decodeResponse(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Response memory value, uint256 bytesRead) = ResponseCodec.decode(data);
        return (ResponseCodec.encode(value), bytesRead);
    }

    function sizeAssets(bytes memory data) external pure returns (uint256) {
        return AssetsCodec.encodedSizeAt(data, 0);
    }

    function decodeAssets(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Assets memory value, uint256 bytesRead) = AssetsCodec.decode(data);
        return (AssetsCodec.encode(value), bytesRead);
    }

    function sizeXcmError(bytes memory data) external pure returns (uint256) {
        return XcmErrorCodec.encodedSizeAt(data, 0);
    }

    function decodeXcmError(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (XcmError memory value, uint256 bytesRead) = XcmErrorCodec.decode(data);
        return (XcmErrorCodec.encode(value), bytesRead);
    }

    function sizeAssetInstance(
        bytes memory data
    ) external pure returns (uint256) {
        return AssetInstanceCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetInstance(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (AssetInstance memory value, uint256 bytesRead) = AssetInstanceCodec
            .decode(data);
        return (AssetInstanceCodec.encode(value), bytesRead);
    }

    function sizeFungibility(
        bytes memory data
    ) external pure returns (uint256) {
        return FungibilityCodec.encodedSizeAt(data, 0);
    }

    function decodeFungibility(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Fungibility memory value, uint256 bytesRead) = FungibilityCodec.decode(
            data
        );
        return (FungibilityCodec.encode(value), bytesRead);
    }

    function sizeWildAsset(bytes memory data) external pure returns (uint256) {
        return WildAssetCodec.encodedSizeAt(data, 0);
    }

    function decodeWildAsset(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (WildAsset memory value, uint256 bytesRead) = WildAssetCodec.decode(
            data
        );
        return (WildAssetCodec.encode(value), bytesRead);
    }

    function sizeAssetFilter(
        bytes memory data
    ) external pure returns (uint256) {
        return AssetFilterCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetFilter(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (AssetFilter memory value, uint256 bytesRead) = AssetFilterCodec.decode(
            data
        );
        return (AssetFilterCodec.encode(value), bytesRead);
    }

    function sizeAssetTransferFilter(
        bytes memory data
    ) external pure returns (uint256) {
        return AssetTransferFilterCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetTransferFilter(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (
            AssetTransferFilter memory value,
            uint256 bytesRead
        ) = AssetTransferFilterCodec.decode(data);
        return (AssetTransferFilterCodec.encode(value), bytesRead);
    }

    function sizeBodyId(bytes memory data) external pure returns (uint256) {
        return BodyIdCodec.encodedSizeAt(data, 0);
    }

    function decodeBodyId(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (BodyId memory value, uint256 bytesRead) = BodyIdCodec.decode(data);
        return (BodyIdCodec.encode(value), bytesRead);
    }

    function sizeBodyPart(bytes memory data) external pure returns (uint256) {
        return BodyPartCodec.encodedSizeAt(data, 0);
    }

    function decodeBodyPart(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (BodyPart memory value, uint256 bytesRead) = BodyPartCodec.decode(data);
        return (BodyPartCodec.encode(value), bytesRead);
    }

    function sizeHint(bytes memory data) external pure returns (uint256) {
        return HintCodec.encodedSizeAt(data, 0);
    }

    function decodeHint(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Hint memory value, uint256 bytesRead) = HintCodec.decode(data);
        return (HintCodec.encode(value), bytesRead);
    }

    function sizeWeightLimit(
        bytes memory data
    ) external pure returns (uint256) {
        return WeightLimitCodec.encodedSizeAt(data, 0);
    }

    function decodeWeightLimit(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (WeightLimit memory value, uint256 bytesRead) = WeightLimitCodec.decode(
            data
        );
        return (WeightLimitCodec.encode(value), bytesRead);
    }

    function sizeAsset(bytes memory data) external pure returns (uint256) {
        return AssetCodec.encodedSizeAt(data, 0);
    }

    function decodeAsset(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Asset memory value, uint256 bytesRead) = AssetCodec.decode(data);
        return (AssetCodec.encode(value), bytesRead);
    }

    function sizeAssetId(bytes memory data) external pure returns (uint256) {
        return AssetIdCodec.encodedSizeAt(data, 0);
    }

    function decodeAssetId(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (AssetId memory value, uint256 bytesRead) = AssetIdCodec.decode(data);
        return (AssetIdCodec.encode(value), bytesRead);
    }

    function sizeLocation(bytes memory data) external pure returns (uint256) {
        return LocationCodec.encodedSizeAt(data, 0);
    }

    function decodeLocation(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Location memory value, uint256 bytesRead) = LocationCodec.decode(data);
        return (LocationCodec.encode(value), bytesRead);
    }

    function sizeJunctions(bytes memory data) external pure returns (uint256) {
        return JunctionsCodec.encodedSizeAt(data, 0);
    }

    function decodeJunctions(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Junctions memory value, uint256 bytesRead) = JunctionsCodec.decode(
            data
        );
        return (JunctionsCodec.encode(value), bytesRead);
    }

    function sizeWeight(bytes memory data) external pure returns (uint256) {
        return WeightCodec.encodedSizeAt(data, 0);
    }

    function decodeWeight(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (Weight memory value, uint256 bytesRead) = WeightCodec.decode(data);
        return (WeightCodec.encode(value), bytesRead);
    }

    function sizeQueryResponseInfo(
        bytes memory data
    ) external pure returns (uint256) {
        return QueryResponseInfoCodec.encodedSizeAt(data, 0);
    }

    function decodeQueryResponseInfo(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (
            QueryResponseInfo memory value,
            uint256 bytesRead
        ) = QueryResponseInfoCodec.decode(data);
        return (QueryResponseInfoCodec.encode(value), bytesRead);
    }

    function sizePalletInfo(bytes memory data) external pure returns (uint256) {
        return PalletInfoCodec.encodedSizeAt(data, 0);
    }

    function decodePalletInfo(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (PalletInfo memory value, uint256 bytesRead) = PalletInfoCodec.decode(
            data
        );
        return (PalletInfoCodec.encode(value), bytesRead);
    }

    function sizeOriginKind(bytes memory data) external pure returns (uint256) {
        return OriginKindCodec.encodedSizeAt(data, 0);
    }

    function decodeOriginKind(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (OriginKind value, uint256 bytesRead) = OriginKindCodec.decode(data);
        return (OriginKindCodec.encode(value), bytesRead);
    }

    function sizeWildFungibility(
        bytes memory data
    ) external pure returns (uint256) {
        return WildFungibilityCodec.encodedSizeAt(data, 0);
    }

    function decodeWildFungibility(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (WildFungibility value, uint256 bytesRead) = WildFungibilityCodec
            .decode(data);
        return (WildFungibilityCodec.encode(value), bytesRead);
    }

    function sizeMaybeErrorCode(
        bytes memory data
    ) external pure returns (uint256) {
        return MaybeErrorCodeCodec.encodedSizeAt(data, 0);
    }

    function decodeMaybeErrorCode(
        bytes memory data
    ) external pure returns (bytes memory, uint256) {
        (MaybeErrorCode memory value, uint256 bytesRead) = MaybeErrorCodeCodec
            .decode(data);
        return (MaybeErrorCodeCodec.encode(value), bytesRead);
    }
}

contract XcmPropertiesTest is Test {
    PropertiesHarness private harness;
    bytes[] private instructionSeeds;
    bytes[] private xcmSeeds;
    bytes[] private junctionSeeds;
    bytes[] private networkIdSeeds;
    bytes[] private responseSeeds;
    bytes[] private assetsSeeds;
    bytes[] private xcmErrorSeeds;
    bytes[] private assetInstanceSeeds;
    bytes[] private fungibilitySeeds;
    bytes[] private wildAssetSeeds;
    bytes[] private assetFilterSeeds;
    bytes[] private assetTransferFilterSeeds;
    bytes[] private bodyIdSeeds;
    bytes[] private bodyPartSeeds;
    bytes[] private hintSeeds;
    bytes[] private weightLimitSeeds;
    /// Programs from the depth cases, close to the depth limit: more seeds for `Xcm`.
    bytes[] private programSeeds;

    function setUp() public {
        harness = new PropertiesHarness();
        string memory json = vm.readFile("test/fixtures/xcm_random.json");
        instructionSeeds = vm.parseJsonBytesArray(
            json,
            ".instructions.encoded"
        );
        xcmSeeds = vm.parseJsonBytesArray(json, ".programs.encoded");
        junctionSeeds = vm.parseJsonBytesArray(json, ".junctions.encoded");
        networkIdSeeds = vm.parseJsonBytesArray(json, ".networkIds.encoded");
        responseSeeds = vm.parseJsonBytesArray(json, ".responses.encoded");
        assetsSeeds = vm.parseJsonBytesArray(json, ".assetLists.encoded");
        xcmErrorSeeds = vm.parseJsonBytesArray(json, ".xcmErrors.encoded");
        assetInstanceSeeds = vm.parseJsonBytesArray(
            json,
            ".assetInstances.encoded"
        );
        fungibilitySeeds = vm.parseJsonBytesArray(
            json,
            ".fungibilities.encoded"
        );
        wildAssetSeeds = vm.parseJsonBytesArray(json, ".wildAssets.encoded");
        assetFilterSeeds = vm.parseJsonBytesArray(
            json,
            ".assetFilters.encoded"
        );
        assetTransferFilterSeeds = vm.parseJsonBytesArray(
            json,
            ".assetTransferFilters.encoded"
        );
        bodyIdSeeds = vm.parseJsonBytesArray(json, ".bodyIds.encoded");
        bodyPartSeeds = vm.parseJsonBytesArray(json, ".bodyParts.encoded");
        hintSeeds = vm.parseJsonBytesArray(json, ".hints.encoded");
        weightLimitSeeds = vm.parseJsonBytesArray(
            json,
            ".weightLimits.encoded"
        );
        programSeeds = vm.parseJsonBytesArray(json, ".depth.encoded");
        for (uint256 i = 0; i < programSeeds.length; ++i) {
            xcmSeeds.push(programSeeds[i]);
        }
    }

    function testFuzz_Instruction_AnyBytes(bytes memory data) public view {
        _check(harness.sizeInstruction, harness.decodeInstruction, data);
    }

    function testFuzz_Instruction_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            instructionSeeds[seed % instructionSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeInstruction, harness.decodeInstruction, data);
    }

    function testFuzz_Xcm_AnyBytes(bytes memory data) public view {
        _check(harness.sizeXcm, harness.decodeXcm, data);
    }

    function testFuzz_Xcm_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            xcmSeeds[seed % xcmSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeXcm, harness.decodeXcm, data);
    }

    function testFuzz_Junction_AnyBytes(bytes memory data) public view {
        _check(harness.sizeJunction, harness.decodeJunction, data);
    }

    function testFuzz_Junction_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            junctionSeeds[seed % junctionSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeJunction, harness.decodeJunction, data);
    }

    function testFuzz_NetworkId_AnyBytes(bytes memory data) public view {
        _check(harness.sizeNetworkId, harness.decodeNetworkId, data);
    }

    function testFuzz_NetworkId_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            networkIdSeeds[seed % networkIdSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeNetworkId, harness.decodeNetworkId, data);
    }

    function testFuzz_Response_AnyBytes(bytes memory data) public view {
        _check(harness.sizeResponse, harness.decodeResponse, data);
    }

    function testFuzz_Response_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            responseSeeds[seed % responseSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeResponse, harness.decodeResponse, data);
    }

    function testFuzz_Assets_AnyBytes(bytes memory data) public view {
        _check(harness.sizeAssets, harness.decodeAssets, data);
    }

    function testFuzz_Assets_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            assetsSeeds[seed % assetsSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeAssets, harness.decodeAssets, data);
    }

    function testFuzz_XcmError_AnyBytes(bytes memory data) public view {
        _check(harness.sizeXcmError, harness.decodeXcmError, data);
    }

    function testFuzz_XcmError_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            xcmErrorSeeds[seed % xcmErrorSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeXcmError, harness.decodeXcmError, data);
    }

    function testFuzz_AssetInstance_AnyBytes(bytes memory data) public view {
        _check(harness.sizeAssetInstance, harness.decodeAssetInstance, data);
    }

    function testFuzz_AssetInstance_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            assetInstanceSeeds[seed % assetInstanceSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeAssetInstance, harness.decodeAssetInstance, data);
    }

    function testFuzz_Fungibility_AnyBytes(bytes memory data) public view {
        _check(harness.sizeFungibility, harness.decodeFungibility, data);
    }

    function testFuzz_Fungibility_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            fungibilitySeeds[seed % fungibilitySeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeFungibility, harness.decodeFungibility, data);
    }

    function testFuzz_WildAsset_AnyBytes(bytes memory data) public view {
        _check(harness.sizeWildAsset, harness.decodeWildAsset, data);
    }

    function testFuzz_WildAsset_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            wildAssetSeeds[seed % wildAssetSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeWildAsset, harness.decodeWildAsset, data);
    }

    function testFuzz_AssetFilter_AnyBytes(bytes memory data) public view {
        _check(harness.sizeAssetFilter, harness.decodeAssetFilter, data);
    }

    function testFuzz_AssetFilter_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            assetFilterSeeds[seed % assetFilterSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeAssetFilter, harness.decodeAssetFilter, data);
    }

    function testFuzz_AssetTransferFilter_AnyBytes(
        bytes memory data
    ) public view {
        _check(
            harness.sizeAssetTransferFilter,
            harness.decodeAssetTransferFilter,
            data
        );
    }

    function testFuzz_AssetTransferFilter_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            assetTransferFilterSeeds[seed % assetTransferFilterSeeds.length],
            position,
            value,
            operation
        );
        _check(
            harness.sizeAssetTransferFilter,
            harness.decodeAssetTransferFilter,
            data
        );
    }

    function testFuzz_BodyId_AnyBytes(bytes memory data) public view {
        _check(harness.sizeBodyId, harness.decodeBodyId, data);
    }

    function testFuzz_BodyId_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            bodyIdSeeds[seed % bodyIdSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeBodyId, harness.decodeBodyId, data);
    }

    function testFuzz_BodyPart_AnyBytes(bytes memory data) public view {
        _check(harness.sizeBodyPart, harness.decodeBodyPart, data);
    }

    function testFuzz_BodyPart_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            bodyPartSeeds[seed % bodyPartSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeBodyPart, harness.decodeBodyPart, data);
    }

    function testFuzz_Hint_AnyBytes(bytes memory data) public view {
        _check(harness.sizeHint, harness.decodeHint, data);
    }

    function testFuzz_Hint_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            hintSeeds[seed % hintSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeHint, harness.decodeHint, data);
    }

    function testFuzz_WeightLimit_AnyBytes(bytes memory data) public view {
        _check(harness.sizeWeightLimit, harness.decodeWeightLimit, data);
    }

    function testFuzz_WeightLimit_MutatedReference(
        uint256 seed,
        uint256 position,
        uint8 value,
        uint8 operation
    ) public view {
        bytes memory data = _mutate(
            weightLimitSeeds[seed % weightLimitSeeds.length],
            position,
            value,
            operation
        );
        _check(harness.sizeWeightLimit, harness.decodeWeightLimit, data);
    }

    function testFuzz_Asset_AnyBytes(bytes memory data) public view {
        _check(harness.sizeAsset, harness.decodeAsset, data);
    }

    function testFuzz_AssetId_AnyBytes(bytes memory data) public view {
        _check(harness.sizeAssetId, harness.decodeAssetId, data);
    }

    function testFuzz_Location_AnyBytes(bytes memory data) public view {
        _check(harness.sizeLocation, harness.decodeLocation, data);
    }

    function testFuzz_Junctions_AnyBytes(bytes memory data) public view {
        _check(harness.sizeJunctions, harness.decodeJunctions, data);
    }

    function testFuzz_Weight_AnyBytes(bytes memory data) public view {
        _check(harness.sizeWeight, harness.decodeWeight, data);
    }

    function testFuzz_QueryResponseInfo_AnyBytes(
        bytes memory data
    ) public view {
        _check(
            harness.sizeQueryResponseInfo,
            harness.decodeQueryResponseInfo,
            data
        );
    }

    function testFuzz_PalletInfo_AnyBytes(bytes memory data) public view {
        _check(harness.sizePalletInfo, harness.decodePalletInfo, data);
    }

    function testFuzz_OriginKind_AnyBytes(bytes memory data) public view {
        _check(harness.sizeOriginKind, harness.decodeOriginKind, data);
    }

    function testFuzz_WildFungibility_AnyBytes(bytes memory data) public view {
        _check(
            harness.sizeWildFungibility,
            harness.decodeWildFungibility,
            data
        );
    }

    function testFuzz_MaybeErrorCode_AnyBytes(bytes memory data) public view {
        _check(harness.sizeMaybeErrorCode, harness.decodeMaybeErrorCode, data);
    }

    /// Empty input: the edge where sizing and decoding used to differ.
    function testEmptyInputIsRejectedAlike() public view {
        bytes memory empty = "";
        function(bytes memory) external pure returns (uint256)[26]
            memory sizes = [
                harness.sizeInstruction,
                harness.sizeXcm,
                harness.sizeJunction,
                harness.sizeNetworkId,
                harness.sizeResponse,
                harness.sizeAssets,
                harness.sizeXcmError,
                harness.sizeAssetInstance,
                harness.sizeFungibility,
                harness.sizeWildAsset,
                harness.sizeAssetFilter,
                harness.sizeAssetTransferFilter,
                harness.sizeBodyId,
                harness.sizeBodyPart,
                harness.sizeHint,
                harness.sizeWeightLimit,
                harness.sizeAsset,
                harness.sizeAssetId,
                harness.sizeLocation,
                harness.sizeJunctions,
                harness.sizeWeight,
                harness.sizeQueryResponseInfo,
                harness.sizePalletInfo,
                harness.sizeOriginKind,
                harness.sizeWildFungibility,
                harness.sizeMaybeErrorCode
            ];
        function(bytes memory) external pure returns (bytes memory, uint256)[26]
            memory decodes = [
                harness.decodeInstruction,
                harness.decodeXcm,
                harness.decodeJunction,
                harness.decodeNetworkId,
                harness.decodeResponse,
                harness.decodeAssets,
                harness.decodeXcmError,
                harness.decodeAssetInstance,
                harness.decodeFungibility,
                harness.decodeWildAsset,
                harness.decodeAssetFilter,
                harness.decodeAssetTransferFilter,
                harness.decodeBodyId,
                harness.decodeBodyPart,
                harness.decodeHint,
                harness.decodeWeightLimit,
                harness.decodeAsset,
                harness.decodeAssetId,
                harness.decodeLocation,
                harness.decodeJunctions,
                harness.decodeWeight,
                harness.decodeQueryResponseInfo,
                harness.decodePalletInfo,
                harness.decodeOriginKind,
                harness.decodeWildFungibility,
                harness.decodeMaybeErrorCode
            ];
        for (uint256 i = 0; i < sizes.length; ++i) {
            (bool sized, ) = address(sizes[i].address).staticcall(
                abi.encodeCall(sizes[i], (empty))
            );
            assertFalse(sized, vm.toString(i));
            _check(sizes[i], decodes[i], empty);
        }
    }

    /// @dev Replaces the byte at `position`, cuts the value at `position`, or inserts `value` there.
    function _mutate(
        bytes memory original,
        uint256 position,
        uint8 value,
        uint8 operation
    ) private pure returns (bytes memory data) {
        uint256 n = original.length;
        position = position % (n + 1);
        if (operation % 3 == 0 && position < n) {
            data = bytes.concat(original);
            // Never the same byte: the value must change.
            data[position] = bytes1(
                uint8(original[position]) ^ (value == 0 ? 1 : value)
            );
        } else if (operation % 3 == 1) {
            data = BytesUtils.copy(original, 0, position);
        } else {
            data = bytes.concat(
                BytesUtils.copy(original, 0, position),
                bytes1(value),
                BytesUtils.copy(original, position, n - position)
            );
        }
    }

    function _check(
        function(bytes memory) external pure returns (uint256) size,
        function(
            bytes memory
        ) external pure returns (bytes memory, uint256) decode,
        bytes memory data
    ) private view {
        (bool sized, bytes memory sizeResult) = address(size.address)
            .staticcall(abi.encodeCall(size, (data)));
        (bool decoded, bytes memory decodeResult) = address(decode.address)
            .staticcall(abi.encodeCall(decode, (data)));
        assertEq(sized, decoded, "sizing and decoding disagree");
        if (!decoded) {
            assertEq(sizeResult, decodeResult, "different errors");
            assertGe(decodeResult.length, 4, "empty revert");
            assertNotEq(bytes4(decodeResult), bytes4(0x4e487b71), "panic");
            return;
        }
        (bytes memory encoded, uint256 bytesRead) = abi.decode(
            decodeResult,
            (bytes, uint256)
        );
        assertEq(abi.decode(sizeResult, (uint256)), bytesRead, "size");
        assertEq(encoded, BytesUtils.copy(data, 0, bytesRead), "not canonical");
    }
}
