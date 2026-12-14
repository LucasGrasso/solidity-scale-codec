// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Gas benchmarks. Run with `npx hardhat test solidity test/benchmarks/Gas.t.sol`.
// Each test starts with fresh memory and logs the gas used by one operation, including memory expansion.

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";
import {U8Arr} from "../../src/Scale/Array/U8Arr.sol";
import {U32Arr} from "../../src/Scale/Array/U32Arr.sol";
import {U256Arr} from "../../src/Scale/Array/U256Arr.sol";
import {BoolArr} from "../../src/Scale/Array/BoolArr.sol";
import {Bytes} from "../../src/Scale/Bytes/Bytes.sol";
import {LittleEndianU16} from "../../src/LittleEndian/LittleEndianU16.sol";
import {LittleEndianU32} from "../../src/LittleEndian/LittleEndianU32.sol";
import {LittleEndianU64} from "../../src/LittleEndian/LittleEndianU64.sol";
import {LittleEndianU128} from "../../src/LittleEndian/LittleEndianU128.sol";
import {LittleEndianU256} from "../../src/LittleEndian/LittleEndianU256.sol";
import {U16Arr} from "../../src/Scale/Array/U16Arr.sol";
import {U64Arr} from "../../src/Scale/Array/U64Arr.sol";
import {U128Arr} from "../../src/Scale/Array/U128Arr.sol";
import {I32Arr} from "../../src/Scale/Array/I32Arr.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {Address} from "../../src/Scale/Address/Address.sol";
import {Compact} from "../../src/Scale/Compact/Compact.sol";
import {BytesUtils} from "../../src/Utils/BytesUtils.sol";
import {Asset} from "../../src/Xcm/v5/Asset/Asset.sol";
import {Assets} from "../../src/Xcm/v5/Assets/Assets.sol";
import {AssetsCodec} from "../../src/Xcm/v5/Assets/AssetsCodec.sol";
import {Junction, onlyChild} from "../../src/Xcm/v5/Junction/Junction.sol";
import {
    Junctions,
    fromJunctionArr
} from "../../src/Xcm/v5/Junctions/Junctions.sol";
import {JunctionsCodec} from "../../src/Xcm/v5/Junctions/JunctionsCodec.sol";
import {PalletInfo} from "../../src/Xcm/v5/PalletInfo/PalletInfo.sol";
import {
    PalletsInfoParams,
    palletsInfo
} from "../../src/Xcm/v5/Response/Response.sol";
import {Xcm} from "../../src/Xcm/v5/Xcm/Xcm.sol";
import {XcmCodec} from "../../src/Xcm/v5/Xcm/XcmCodec.sol";
import {XcmBuilder} from "../../src/Xcm/v5/Xcm/XcmBuilder.sol";
import {SetTopicParams} from "../../src/Xcm/v5/Instruction/Instruction.sol";
import {VersionedXcm, v5} from "../../src/Xcm/VersionedXcm/VersionedXcm.sol";
import {VersionedXcmCodec} from "../../src/Xcm/VersionedXcm/VersionedXcmCodec.sol";

contract GasBenchmark is Test {
    using XcmBuilder for Xcm;

    function _log(string memory name, uint256 start) private view {
        uint256 used = start - gasleft();
        console.log("GAS %s %d", name, used);
    }

    function _program(uint256 count) private pure returns (Xcm memory xcm) {
        xcm = XcmBuilder.create();
        for (uint256 i = 0; i < count; ++i) {
            xcm = xcm.setTopic(SetTopicParams({topic: bytes32(i)}));
        }
    }

    function _bytes(uint256 length) private pure returns (bytes memory out) {
        out = new bytes(length);
        for (uint256 i = 0; i < length; ++i) {
            out[i] = bytes1(uint8(i));
        }
    }

    // ===== Arrays =====

    function _u32Encode(uint256 length) private view {
        uint32[] memory items = new uint32[](length);
        uint256 start = gasleft();
        U32Arr.encode(items);
        _log(string.concat("U32Arr.encode/", vm.toString(length)), start);
    }

    function testGas_U32ArrEncode10() public view {
        _u32Encode(10);
    }

    function testGas_U32ArrEncode100() public view {
        _u32Encode(100);
    }

    function testGas_U32ArrEncode500() public view {
        _u32Encode(500);
    }

    function testGas_U8ArrEncode500() public view {
        uint8[] memory items = new uint8[](500);
        uint256 start = gasleft();
        U8Arr.encode(items);
        _log("U8Arr.encode/500", start);
    }

    function testGas_U256ArrEncode100() public view {
        uint256[] memory items = new uint256[](100);
        uint256 start = gasleft();
        U256Arr.encode(items);
        _log("U256Arr.encode/100", start);
    }

    function testGas_BoolArrEncode500() public view {
        bool[] memory items = new bool[](500);
        uint256 start = gasleft();
        BoolArr.encode(items);
        _log("BoolArr.encode/500", start);
    }

    function testGas_U32ArrDecode500() public view {
        bytes memory data = U32Arr.encode(new uint32[](500));
        uint256 start = gasleft();
        U32Arr.decode(data);
        _log("U32Arr.decode/500", start);
    }

    // ===== Copies =====

    function testGas_CompactEncodeBig() public view {
        uint256 start = gasleft();
        Compact.encode(type(uint256).max);
        _log("Compact.encode/uint256max", start);
    }

    function testGas_BytesDecode32() public view {
        bytes memory data = Bytes.encode(_bytes(32));
        uint256 start = gasleft();
        Bytes.decode(data);
        _log("Bytes.decode/32", start);
    }

    function testGas_BytesDecode4096() public view {
        bytes memory data = Bytes.encode(_bytes(4096));
        uint256 start = gasleft();
        Bytes.decode(data);
        _log("Bytes.decode/4096", start);
    }

    function testGas_BytesUtilsCopy1000() public view {
        bytes memory data = _bytes(1024);
        uint256 start = gasleft();
        BytesUtils.copy(data, 7, 1000);
        _log("BytesUtils.copy/1000", start);
    }

    function testGas_AddressDecode() public view {
        bytes memory data = _bytes(40);
        uint256 start = gasleft();
        Address.decodeAt(data, 3);
        _log("Address.decodeAt", start);
    }

    // ===== XCM =====

    function _build(uint256 count) private view {
        uint256 start = gasleft();
        _program(count);
        _log(string.concat("XcmBuilder.append/", vm.toString(count)), start);
    }

    function testGas_Build5() public view {
        _build(5);
    }

    function testGas_Build20() public view {
        _build(20);
    }

    function testGas_Build100() public view {
        _build(100);
    }

    function _xcmEncode(uint256 count) private view {
        Xcm memory xcm = _program(count);
        uint256 start = gasleft();
        XcmCodec.encode(xcm);
        _log(string.concat("XcmCodec.encode/", vm.toString(count)), start);
    }

    function testGas_XcmEncode5() public view {
        _xcmEncode(5);
    }

    function testGas_XcmEncode20() public view {
        _xcmEncode(20);
    }

    function testGas_XcmEncode100() public view {
        _xcmEncode(100);
    }

    function testGas_XcmDecode20() public view {
        bytes memory data = XcmCodec.encode(_program(20));
        uint256 start = gasleft();
        XcmCodec.decode(data);
        _log("XcmCodec.decode/20", start);
    }

    function testGas_XcmDecodeNested() public view {
        // 8 levels of SetAppendix around ClearOrigin: the deepest program accepted.
        bytes memory data = hex"040a";
        for (uint256 i = 1; i < 8; ++i) {
            data = abi.encodePacked(hex"0416", data);
        }
        uint256 start = gasleft();
        XcmCodec.decode(data);
        _log("XcmCodec.decode/nested8", start);
    }

    function testGas_VersionedXcmDecode20() public view {
        VersionedXcm memory versioned = v5(_program(20));
        bytes memory data = VersionedXcmCodec.encode(versioned);
        uint256 start = gasleft();
        VersionedXcmCodec.decode(data);
        _log("VersionedXcmCodec.decode/20", start);
    }

    // ===== Other lists =====

    // The same lists as `_assetsDecode`: encoding rejects lists that are not in order.
    function _assetsEncode(uint256 count) private view {
        (Assets memory assets, ) = AssetsCodec.decode(_orderedAssets(count));
        uint256 start = gasleft();
        AssetsCodec.encode(assets);
        _log(string.concat("AssetsCodec.encode/", vm.toString(count)), start);
    }

    function testGas_AssetsEncode1() public view {
        _assetsEncode(1);
    }

    function testGas_AssetsEncode5() public view {
        _assetsEncode(5);
    }

    function testGas_AssetsEncode20() public view {
        _assetsEncode(20);
    }

    function _junctionsEncode(uint256 count) private view {
        Junction[] memory items = new Junction[](count);
        for (uint256 i = 0; i < count; ++i) {
            items[i] = onlyChild();
        }
        Junctions memory junctions = fromJunctionArr(items);
        uint256 start = gasleft();
        JunctionsCodec.encode(junctions);
        _log(
            string.concat("JunctionsCodec.encode/", vm.toString(count)),
            start
        );
    }

    function testGas_JunctionsEncode1() public view {
        _junctionsEncode(1);
    }

    function testGas_JunctionsEncode3() public view {
        _junctionsEncode(3);
    }

    function testGas_JunctionsEncode8() public view {
        _junctionsEncode(8);
    }

    function _palletsInfo(uint256 count) private view {
        PalletInfo[] memory pallets = new PalletInfo[](count);
        uint256 start = gasleft();
        palletsInfo(PalletsInfoParams(pallets));
        _log(string.concat("palletsInfo/", vm.toString(count)), start);
    }

    function testGas_PalletsInfo3() public view {
        _palletsInfo(3);
    }

    function testGas_PalletsInfo64() public view {
        _palletsInfo(64);
    }

    // ===== Integer reads =====

    function testGas_ReadU16() public view {
        bytes memory data = _bytes(64);
        uint256 start = gasleft();
        LittleEndianU16.fromLittleEndian(data, 3);
        _log("LittleEndianU16.read", start);
    }

    function testGas_ReadU32() public view {
        bytes memory data = _bytes(64);
        uint256 start = gasleft();
        LittleEndianU32.fromLittleEndian(data, 3);
        _log("LittleEndianU32.read", start);
    }

    function testGas_ReadU64() public view {
        bytes memory data = _bytes(64);
        uint256 start = gasleft();
        LittleEndianU64.fromLittleEndian(data, 3);
        _log("LittleEndianU64.read", start);
    }

    function testGas_ReadU128() public view {
        bytes memory data = _bytes(64);
        uint256 start = gasleft();
        LittleEndianU128.fromLittleEndian(data, 3);
        _log("LittleEndianU128.read", start);
    }

    function testGas_ReadU256() public view {
        bytes memory data = _bytes(64);
        uint256 start = gasleft();
        LittleEndianU256.fromLittleEndian(data, 3);
        _log("LittleEndianU256.read", start);
    }

    function testGas_U8ArrDecode0() public view {
        bytes memory data = U8Arr.encode(new uint8[](0));
        uint256 start = gasleft();
        U8Arr.decode(data);
        _log("U8Arr.decode/0", start);
    }

    function testGas_U8ArrDecode1() public view {
        bytes memory data = U8Arr.encode(new uint8[](1));
        uint256 start = gasleft();
        U8Arr.decode(data);
        _log("U8Arr.decode/1", start);
    }

    function testGas_U8ArrDecode500() public view {
        bytes memory data = U8Arr.encode(new uint8[](500));
        uint256 start = gasleft();
        U8Arr.decode(data);
        _log("U8Arr.decode/500", start);
    }

    function testGas_U16ArrDecode0() public view {
        bytes memory data = U16Arr.encode(new uint16[](0));
        uint256 start = gasleft();
        U16Arr.decode(data);
        _log("U16Arr.decode/0", start);
    }

    function testGas_U16ArrDecode1() public view {
        bytes memory data = U16Arr.encode(new uint16[](1));
        uint256 start = gasleft();
        U16Arr.decode(data);
        _log("U16Arr.decode/1", start);
    }

    function testGas_U16ArrDecode500() public view {
        bytes memory data = U16Arr.encode(new uint16[](500));
        uint256 start = gasleft();
        U16Arr.decode(data);
        _log("U16Arr.decode/500", start);
    }

    function testGas_U32ArrDecode0() public view {
        bytes memory data = U32Arr.encode(new uint32[](0));
        uint256 start = gasleft();
        U32Arr.decode(data);
        _log("U32Arr.decode/0", start);
    }

    function testGas_U32ArrDecode1() public view {
        bytes memory data = U32Arr.encode(new uint32[](1));
        uint256 start = gasleft();
        U32Arr.decode(data);
        _log("U32Arr.decode/1", start);
    }

    function testGas_U64ArrDecode0() public view {
        bytes memory data = U64Arr.encode(new uint64[](0));
        uint256 start = gasleft();
        U64Arr.decode(data);
        _log("U64Arr.decode/0", start);
    }

    function testGas_U64ArrDecode1() public view {
        bytes memory data = U64Arr.encode(new uint64[](1));
        uint256 start = gasleft();
        U64Arr.decode(data);
        _log("U64Arr.decode/1", start);
    }

    function testGas_U64ArrDecode500() public view {
        bytes memory data = U64Arr.encode(new uint64[](500));
        uint256 start = gasleft();
        U64Arr.decode(data);
        _log("U64Arr.decode/500", start);
    }

    function testGas_U128ArrDecode0() public view {
        bytes memory data = U128Arr.encode(new uint128[](0));
        uint256 start = gasleft();
        U128Arr.decode(data);
        _log("U128Arr.decode/0", start);
    }

    function testGas_U128ArrDecode1() public view {
        bytes memory data = U128Arr.encode(new uint128[](1));
        uint256 start = gasleft();
        U128Arr.decode(data);
        _log("U128Arr.decode/1", start);
    }

    function testGas_U128ArrDecode500() public view {
        bytes memory data = U128Arr.encode(new uint128[](500));
        uint256 start = gasleft();
        U128Arr.decode(data);
        _log("U128Arr.decode/500", start);
    }

    function testGas_U256ArrDecode0() public view {
        bytes memory data = U256Arr.encode(new uint256[](0));
        uint256 start = gasleft();
        U256Arr.decode(data);
        _log("U256Arr.decode/0", start);
    }

    function testGas_U256ArrDecode1() public view {
        bytes memory data = U256Arr.encode(new uint256[](1));
        uint256 start = gasleft();
        U256Arr.decode(data);
        _log("U256Arr.decode/1", start);
    }

    function testGas_U256ArrDecode500() public view {
        bytes memory data = U256Arr.encode(new uint256[](500));
        uint256 start = gasleft();
        U256Arr.decode(data);
        _log("U256Arr.decode/500", start);
    }

    function testGas_I32ArrDecode0() public view {
        bytes memory data = I32Arr.encode(new int32[](0));
        uint256 start = gasleft();
        I32Arr.decode(data);
        _log("I32Arr.decode/0", start);
    }

    function testGas_I32ArrDecode1() public view {
        bytes memory data = I32Arr.encode(new int32[](1));
        uint256 start = gasleft();
        I32Arr.decode(data);
        _log("I32Arr.decode/1", start);
    }

    function testGas_I32ArrDecode500() public view {
        bytes memory data = I32Arr.encode(new int32[](500));
        uint256 start = gasleft();
        I32Arr.decode(data);
        _log("I32Arr.decode/500", start);
    }

    function testGas_BoolArrDecode0() public view {
        bytes memory data = BoolArr.encode(new bool[](0));
        uint256 start = gasleft();
        BoolArr.decode(data);
        _log("BoolArr.decode/0", start);
    }

    function testGas_BoolArrDecode1() public view {
        bytes memory data = BoolArr.encode(new bool[](1));
        uint256 start = gasleft();
        BoolArr.decode(data);
        _log("BoolArr.decode/1", start);
    }

    function testGas_BoolArrDecode500() public view {
        bytes memory data = BoolArr.encode(new bool[](500));
        uint256 start = gasleft();
        BoolArr.decode(data);
        _log("BoolArr.decode/500", start);
    }

    function testGas_compactTwoByte() public view {
        bytes memory data = Compact.encode(1000);
        uint256 start = gasleft();
        Compact.decode(data);
        _log("Compact.decode/compactTwoByte", start);
    }

    function testGas_compactFourByte() public view {
        bytes memory data = Compact.encode(100000);
        uint256 start = gasleft();
        Compact.decode(data);
        _log("Compact.decode/compactFourByte", start);
    }

    function testGas_Instruction_firstBranch_WithdrawAsset() public view {
        bytes memory data = hex"0000";
        uint256 start = gasleft();
        InstructionCodec.encodedSizeAt(data, 0);
        _log("Instruction.size/firstBranch_WithdrawAsset", start);
    }

    function testGas_Instruction_lastBranch_SetHints() public view {
        bytes memory data = hex"3300";
        uint256 start = gasleft();
        InstructionCodec.encodedSizeAt(data, 0);
        _log("Instruction.size/lastBranch_SetHints", start);
    }

    function testGas_Instruction_earlyBranch_ClearOrigin() public view {
        bytes memory data = hex"0a";
        uint256 start = gasleft();
        InstructionCodec.encodedSizeAt(data, 0);
        _log("Instruction.size/earlyBranch_ClearOrigin", start);
    }

    // `HrmpChannelAccepted` and `Trap` each hold one compact integer, so the difference between
    // them is mostly the cost of the branch's position in the sizing chain.
    function testGas_Instruction_samework_early() public view {
        bytes memory data = hex"0800";
        uint256 start = gasleft();
        InstructionCodec.encodedSizeAt(data, 0);
        _log("Instruction.size/oneCompact_HrmpChannelAccepted", start);
    }

    function testGas_Instruction_samework_late() public view {
        bytes memory data = hex"1900";
        uint256 start = gasleft();
        InstructionCodec.encodedSizeAt(data, 0);
        _log("Instruction.size/oneCompact_Trap", start);
    }

    // ===== Asset lists =====

    // Distinct fungible assets in ascending order: `parents` increases along the list.
    function _orderedAssets(
        uint256 count
    ) private pure returns (bytes memory data) {
        data = Compact.encode(count);
        for (uint256 i = 0; i < count; ++i) {
            // parents, Here, Fungible(1)
            data = bytes.concat(data, bytes1(uint8(i)), hex"000004");
        }
    }

    function _assetsDecode(uint256 count) private view {
        bytes memory data = _orderedAssets(count);
        uint256 start = gasleft();
        AssetsCodec.decode(data);
        _log(string.concat("AssetsCodec.decode/", vm.toString(count)), start);
        start = gasleft();
        AssetsCodec.encodedSizeAt(data, 0);
        _log(string.concat("AssetsCodec.size/", vm.toString(count)), start);
    }

    function testGas_AssetsDecode1() public view {
        _assetsDecode(1);
    }

    function testGas_AssetsDecode2() public view {
        _assetsDecode(2);
    }

    function testGas_AssetsDecode20() public view {
        _assetsDecode(20);
    }
}
