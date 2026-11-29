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

    function _assetsEncode(uint256 count) private view {
        Assets memory assets = Assets({items: new Asset[](count)});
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
}
