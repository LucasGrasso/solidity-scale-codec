// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Bool} from "../src/Scale/Bool/Bool.sol";
import {BoolArr} from "../src/Scale/Array/BoolArr.sol";
import {Compact} from "../src/Scale/Compact/Compact.sol";
import {LittleEndianU8} from "../src/LittleEndian/LittleEndianU8.sol";
import {LittleEndianU16} from "../src/LittleEndian/LittleEndianU16.sol";
import {LittleEndianU32} from "../src/LittleEndian/LittleEndianU32.sol";
import {LittleEndianU64} from "../src/LittleEndian/LittleEndianU64.sol";
import {LittleEndianU128} from "../src/LittleEndian/LittleEndianU128.sol";
import {LittleEndianU256} from "../src/LittleEndian/LittleEndianU256.sol";
import {U32} from "../src/Scale/Unsigned/U32.sol";
import {U64} from "../src/Scale/Unsigned/U64.sol";
import {UnsignedUtils} from "../src/Utils/UnsignedUtils.sol";
import {JunctionCodec} from "../src/Xcm/v5/Junction/JunctionCodec.sol";
import {Junction, JunctionVariant} from "../src/Xcm/v5/Junction/Junction.sol";
import {ResponseCodec} from "../src/Xcm/v5/Response/ResponseCodec.sol";
import {
    Response,
    ResponseVariant,
    PalletsInfoParams,
    palletsInfo,
    TooManyPallets
} from "../src/Xcm/v5/Response/Response.sol";
import {PalletInfo} from "../src/Xcm/v5/PalletInfo/PalletInfo.sol";
import {PalletInfoCodec} from "../src/Xcm/v5/PalletInfo/PalletInfoCodec.sol";
import {QueryResponseInfoCodec} from "../src/Xcm/v5/QueryResponseInfo/QueryResponseInfoCodec.sol";
import {XcmErrorCodec} from "../src/Xcm/v5/XcmError/XcmErrorCodec.sol";
import {XcmError, XcmErrorVariant} from "../src/Xcm/v5/XcmError/XcmError.sol";
import {NetworkIdCodec} from "../src/Xcm/v5/NetworkId/NetworkIdCodec.sol";
import {
    NetworkId,
    NetworkIdVariant
} from "../src/Xcm/v5/NetworkId/NetworkId.sol";
import {InstructionCodec} from "../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {AssetsCodec} from "../src/Xcm/v5/Assets/AssetsCodec.sol";
import {Bytes} from "../src/Scale/Bytes/Bytes.sol";
import {FungibilityCodec} from "../src/Xcm/v5/Fungibility/FungibilityCodec.sol";
import {
    Fungibility,
    FungibilityVariant
} from "../src/Xcm/v5/Fungibility/Fungibility.sol";
import {MaybeErrorCodeCodec} from "../src/Xcm/v3/MaybeErrorCode/MaybeErrorCodeCodec.sol";
import {
    MaybeErrorCode,
    MaybeErrorCodeVariant,
    MaybeErrorCodeTooLong
} from "../src/Xcm/v3/MaybeErrorCode/MaybeErrorCode.sol";
import {XcmCodec} from "../src/Xcm/v5/Xcm/XcmCodec.sol";

contract StrictnessWrapper {
    function boolArr(bytes memory data) external pure {
        BoolArr.decode(data);
    }

    function boolean(bytes memory data) external pure returns (bool) {
        return Bool.decode(data);
    }

    function junction(bytes memory data) external pure {
        JunctionCodec.decode(data);
    }

    function asAccountId32(bytes memory payload) external pure {
        JunctionCodec.asAccountId32(
            Junction(JunctionVariant.AccountId32, payload)
        );
    }

    function response(bytes memory data) external pure {
        ResponseCodec.decode(data);
    }

    function asExecutionResult(bytes memory payload) external pure {
        ResponseCodec.asExecutionResult(
            Response(ResponseVariant.ExecutionResult, payload)
        );
    }

    function asVersion(bytes memory payload) external pure {
        ResponseCodec.asVersion(Response(ResponseVariant.Version, payload));
    }

    function asPalletsInfo(bytes memory payload) external pure {
        ResponseCodec.asPalletsInfo(
            Response(ResponseVariant.PalletsInfo, payload)
        );
    }

    function buildPalletsInfo(uint256 count) external pure {
        palletsInfo(PalletsInfoParams(new PalletInfo[](count)));
    }

    function palletInfo(bytes memory data) external pure {
        PalletInfoCodec.decode(data);
    }

    function palletInfoSize(bytes memory data) external pure {
        PalletInfoCodec.encodedSizeAt(data, 0);
    }

    function queryResponseInfo(bytes memory data) external pure {
        QueryResponseInfoCodec.decode(data);
    }

    function asTrap(bytes memory payload) external pure {
        XcmErrorCodec.asTrap(XcmError(XcmErrorVariant.Trap, payload));
    }

    function asFork(bytes memory payload) external pure {
        NetworkIdCodec.asFork(NetworkId(NetworkIdVariant.ByFork, payload));
    }

    function littleEndian(
        uint256 width,
        bytes memory data,
        uint256 offset
    ) external pure returns (uint256) {
        if (width == 1) return LittleEndianU8.fromLittleEndian(data, offset);
        if (width == 2) return LittleEndianU16.fromLittleEndian(data, offset);
        if (width == 4) return LittleEndianU32.fromLittleEndian(data, offset);
        if (width == 8) return LittleEndianU64.fromLittleEndian(data, offset);
        if (width == 16) {
            return LittleEndianU128.fromLittleEndian(data, offset);
        }
        return LittleEndianU256.fromLittleEndian(data, offset);
    }

    function instruction(bytes memory data) external pure returns (uint256) {
        (, uint256 bytesRead) = InstructionCodec.decode(data);
        return bytesRead;
    }

    function xcm(bytes memory data) external pure returns (uint256) {
        (, uint256 bytesRead) = XcmCodec.decode(data);
        return bytesRead;
    }

    function assets(bytes memory data) external pure {
        AssetsCodec.decode(data);
    }

    function assetsSize(bytes memory data) external pure {
        AssetsCodec.encodedSizeAt(data, 0);
    }

    function maybeErrorCode(bytes memory data) external pure {
        MaybeErrorCodeCodec.decode(data);
    }

    function maybeErrorCodeSize(bytes memory data) external pure {
        MaybeErrorCodeCodec.encodedSizeAt(data, 0);
    }

    function asError(bytes memory payload) external pure {
        MaybeErrorCodeCodec.asError(
            MaybeErrorCode(MaybeErrorCodeVariant.Error, payload)
        );
    }

    function asTruncatedError(bytes memory payload) external pure {
        MaybeErrorCodeCodec.asTruncatedError(
            MaybeErrorCode(MaybeErrorCodeVariant.TruncatedError, payload)
        );
    }

    function fungibility(bytes memory data) external pure {
        FungibilityCodec.decode(data);
    }

    function fungibilitySize(bytes memory data) external pure {
        FungibilityCodec.encodedSizeAt(data, 0);
    }

    function asFungible(bytes memory payload) external pure {
        FungibilityCodec.asFungible(
            Fungibility(FungibilityVariant.Fungible, payload)
        );
    }

    function xcmSize(bytes memory data) external pure returns (uint256) {
        return XcmCodec.encodedSizeAt(data, 0);
    }
}

contract DecodeStrictnessTest is Test {
    StrictnessWrapper private wrapper;

    function setUp() public {
        wrapper = new StrictnessWrapper();
    }

    function _invalidBool() private pure returns (bytes memory) {
        return abi.encodeWithSelector(Bool.InvalidBoolValue.selector, uint8(2));
    }

    // ============ Booleans and option flags ============

    function testFuzz_BoolRejectsOtherBytes(uint8 raw) public {
        vm.assume(raw > 1);
        vm.expectRevert(
            abi.encodeWithSelector(Bool.InvalidBoolValue.selector, raw)
        );
        wrapper.boolean(abi.encodePacked(raw));
    }

    function testBoolArrRejectsInvalidElement() public {
        vm.expectRevert(_invalidBool());
        wrapper.boolArr(hex"080102");
    }

    function testJunctionRejectsInvalidNetworkFlag() public {
        // 01 = AccountId32, 02 = invalid Option flag
        vm.expectRevert(_invalidBool());
        wrapper.junction(abi.encodePacked(hex"010202", bytes32(0)));
        vm.expectRevert(_invalidBool());
        wrapper.asAccountId32(abi.encodePacked(hex"0202", bytes32(0)));
    }

    function testResponseRejectsInvalidOptionFlag() public {
        vm.expectRevert(_invalidBool());
        wrapper.response(hex"02020000000000");
        vm.expectRevert(_invalidBool());
        wrapper.asExecutionResult(hex"020000000000");
    }

    function testInstructionRejectsInvalidPreserveOrigin() public {
        vm.expectRevert(_invalidBool());
        wrapper.instruction(hex"31000000020000");
    }

    function testInstructionRejectsInvalidMaximal() public {
        // ExchangeAsset: Wild(All), no assets, maximal
        vm.expectRevert(_invalidBool());
        wrapper.instruction(hex"0f01000002");
    }

    function testInstructionRejectsInvalidJitWithdraw() public {
        vm.expectRevert(_invalidBool());
        wrapper.instruction(hex"2b02");
    }

    // ============ No silent truncation ============

    function testPalletInfoRejectsOversizedIntegers() public {
        uint256 tooBig = uint256(type(uint32).max) + 1;
        bytes memory expected = abi.encodeWithSelector(
            UnsignedUtils.NumberTooLarge.selector,
            tooBig,
            uint256(type(uint32).max)
        );
        // Fields: index, name, moduleName, major, minor, patch
        for (uint256 field = 0; field < 4; ++field) {
            bytes memory data = abi.encodePacked(
                Compact.encode(field == 0 ? tooBig : 0),
                hex"0000",
                Compact.encode(field == 1 ? tooBig : 0),
                Compact.encode(field == 2 ? tooBig : 0),
                Compact.encode(field == 3 ? tooBig : 0)
            );
            vm.expectRevert(expected);
            wrapper.palletInfo(data);
        }
    }

    function testQueryResponseInfoRejectsOversizedQueryId() public {
        uint256 tooBig = uint256(type(uint64).max) + 1;
        vm.expectRevert(
            abi.encodeWithSelector(
                UnsignedUtils.NumberTooLarge.selector,
                tooBig,
                uint256(type(uint64).max)
            )
        );
        // Location(0, Here), queryId, Weight(0, 0)
        wrapper.queryResponseInfo(
            abi.encodePacked(hex"0000", Compact.encode(tooBig), hex"0000")
        );
    }

    // ============ No out-of-bounds reads ============

    function testLittleEndianReadsAreBoundsChecked() public {
        uint8[6] memory widths = [1, 2, 4, 8, 16, 32];
        for (uint256 i = 0; i < widths.length; ++i) {
            bytes memory data = new bytes(widths[i]);
            assertEq(wrapper.littleEndian(widths[i], data, 0), 0);
            // Every library declares `OffsetOutOfBounds()`, so the selector is shared.
            vm.expectRevert(LittleEndianU8.OffsetOutOfBounds.selector);
            wrapper.littleEndian(widths[i], data, 1);
        }
    }

    function testHelpersRejectShortPayloads() public {
        vm.expectRevert(U64.InvalidU64Length.selector);
        wrapper.asTrap(hex"01020304050607");
        vm.expectRevert(U64.InvalidU64Length.selector);
        wrapper.asFork(hex"01020304050607");
        vm.expectRevert(U32.InvalidU32Length.selector);
        wrapper.asVersion(hex"010203");
        vm.expectRevert(U32.InvalidU32Length.selector);
        wrapper.asExecutionResult(hex"01010203");
    }

    // The big-integer payload ends exactly at the end of the buffer, followed by other memory.
    function testCompactBigModeIgnoresBytesPastPayload() public pure {
        bytes memory data = hex"0300000040ffffffff";
        (uint256 value, uint256 bytesRead) = Compact.decode(data);
        assertEq(value, 1 << 30);
        assertEq(bytesRead, 5);
    }

    // ============ PalletsInfo limits ============

    // `count` pallets with all fields zero or empty; each takes 6 bytes.
    function _pallets(uint256 count) private pure returns (bytes memory) {
        return abi.encodePacked(Compact.encode(count), new bytes(count * 6));
    }

    function testPalletsInfoAtLimit() public view {
        wrapper.response(abi.encodePacked(hex"04", _pallets(64)));
        wrapper.asPalletsInfo(_pallets(64));
        wrapper.buildPalletsInfo(64);
    }

    function testPalletsInfoAboveLimit() public {
        bytes memory expected = abi.encodeWithSelector(
            TooManyPallets.selector,
            uint256(65)
        );
        vm.expectRevert(expected);
        wrapper.response(abi.encodePacked(hex"04", _pallets(65)));
        vm.expectRevert(expected);
        wrapper.asPalletsInfo(_pallets(65));
        vm.expectRevert(expected);
        wrapper.buildPalletsInfo(65);
    }

    function testPalletInfoSizeRejectsLongName() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                PalletInfoCodec.PalletNameTooLong.selector,
                uint256(49)
            )
        );
        wrapper.palletInfoSize(
            abi.encodePacked(
                hex"00",
                Compact.encode(49),
                new bytes(49),
                hex"00000000"
            )
        );
    }

    // ============ XCM nesting and instruction limits ============

    // An XCM program with `levels` levels, nested through SetAppendix (0x16) around ClearOrigin (0x0a).
    function _nested(uint256 levels) private pure returns (bytes memory xcm) {
        xcm = hex"040a";
        for (uint256 i = 1; i < levels; ++i) {
            xcm = abi.encodePacked(hex"0416", xcm);
        }
    }

    // A program of `count` ClearOrigin instructions.
    function _flat(uint256 count) private pure returns (bytes memory) {
        bytes memory items = new bytes(count);
        for (uint256 i = 0; i < count; ++i) {
            items[i] = 0x0a;
        }
        return abi.encodePacked(Compact.encode(count), items);
    }

    function testNestingAtLimit() public view {
        bytes memory data = _nested(8);
        assertEq(wrapper.xcm(data), data.length);
        assertEq(wrapper.xcmSize(data), data.length);
    }

    function testNestingAboveLimit() public {
        bytes memory data = _nested(9);
        vm.expectRevert(InstructionCodec.XcmNestingTooDeep.selector);
        wrapper.xcm(data);
        vm.expectRevert(InstructionCodec.XcmNestingTooDeep.selector);
        wrapper.xcmSize(data);
    }

    // Decoding depth as polkadot-sdk counts it (`VersionedXcm::decode_all_with_depth_limit`): every
    // Xcm, every list of types (even empty) and every non-`Here` Junctions (an `Arc`) adds a level.
    // Each case was decided by staging-xcm 22.0.0: `<name><levels of Xcm nesting>`.
    function testDepthCountsListsAndJunctionsLikeRust() public {
        _assertDecodes(hex"0416041604160416041604160416040b00"); // descendHere8
        _assertDecodes(hex"041604160416041604160416040000"); // withdrawEmpty7
        _assertDecodes(hex"04160416041604160416041604000400000004"); // withdrawHere7
        _assertDecodes(hex"04160416041604160416040004000100040004"); // withdrawX1_6
        _assertDecodes(hex"04160416041604160431000000000400000400010004000400"); // transfer5
        _assertDecodes(hex"0416041604160416041604160416040304000000010000"); // querierHere8
        _assertDecodes(hex"0416041604160416041604160403040400000000"); // palletsEmpty7
        _assertTooDeep(hex"0416041604160416041604160416040b010004"); // descendX1_8
        _assertTooDeep(hex"0416041604160416041604160416040000"); // withdrawEmpty8
        _assertTooDeep(hex"041604160416041604160416040004000100040004"); // withdrawX1_7
        _assertTooDeep(
            hex"041604160416041604160431000000000400000400010004000400"
        ); // transfer6
        _assertTooDeep(hex"04160416041604160416041604160403040000000100010004"); // querierX1_8
        _assertTooDeep(hex"04160416041604160416041604160403040400000000"); // palletsEmpty8
    }

    function _assertDecodes(bytes memory data) internal view {
        assertEq(wrapper.xcm(data), data.length);
        assertEq(wrapper.xcmSize(data), data.length);
    }

    function _assertTooDeep(bytes memory data) internal {
        vm.expectRevert(InstructionCodec.XcmNestingTooDeep.selector);
        wrapper.xcm(data);
        vm.expectRevert(InstructionCodec.XcmNestingTooDeep.selector);
        wrapper.xcmSize(data);
    }

    // A lone instruction counts as part of a level 1 program.
    function testNestingLimitOnSingleInstruction() public {
        assertGt(wrapper.instruction(abi.encodePacked(hex"16", _nested(7))), 0);
        vm.expectRevert(InstructionCodec.XcmNestingTooDeep.selector);
        wrapper.instruction(abi.encodePacked(hex"16", _nested(8)));
    }

    function testInstructionCountAtLimit() public view {
        wrapper.xcm(_flat(100));
        wrapper.xcmSize(_flat(100));
        // SetAppendix plus 99 nested instructions
        wrapper.instruction(abi.encodePacked(hex"16", _flat(99)));
    }

    function testInstructionCountAboveLimit() public {
        bytes memory expected = abi.encodeWithSelector(
            XcmCodec.TooManyInstructions.selector,
            uint256(101)
        );
        vm.expectRevert(expected);
        wrapper.xcm(_flat(101));
        vm.expectRevert(expected);
        wrapper.xcmSize(_flat(101));
        vm.expectRevert(expected);
        wrapper.instruction(abi.encodePacked(hex"16", _flat(100)));
    }

    // Neither program exceeds the limit alone: 2 * (SetAppendix + 50) = 102.
    function testInstructionCountSpansSiblings() public {
        bytes memory appendix = abi.encodePacked(hex"16", _flat(50));
        vm.expectRevert(
            abi.encodeWithSelector(
                XcmCodec.TooManyInstructions.selector,
                uint256(102)
            )
        );
        wrapper.xcm(abi.encodePacked(hex"08", appendix, appendix));
    }

    // ============ Asset ordering ============

    // Each asset is: parents, `Here`, then a fungibility.
    function _expectUnordered(bytes memory data, uint256 index) private {
        bytes memory expected = abi.encodeWithSelector(
            AssetsCodec.AssetsNotSortedAndDeduplicated.selector,
            index
        );
        vm.expectRevert(expected);
        wrapper.assets(data);
        vm.expectRevert(expected);
        wrapper.assetsSize(data);
    }

    function testAssetsInOrder() public view {
        // Fungible assets with parents 0 and 1
        wrapper.assets(hex"080000000401000004");
        wrapper.assetsSize(hex"080000000401000004");
    }

    function testAssetsOutOfOrder() public {
        _expectUnordered(hex"080100000400000004", 1);
    }

    function testAssetsDuplicateFungibleId() public {
        _expectUnordered(hex"080000000400000008", 1);
    }

    function testAssetsDuplicateNonFungible() public {
        // Twice: parents 0, `Here`, NonFungible(Undefined)
        _expectUnordered(hex"080000010000000100", 1);
    }

    function testAssetsReportFirstOffendingIndex() public {
        // parents 0, 2, 1
        _expectUnordered(hex"0c000000040200000401000004", 2);
    }

    // ============ MaybeErrorCode length ============

    function testMaybeErrorCodeAtLimit() public view {
        bytes memory payload = Bytes.encode(new bytes(128));
        for (uint8 variant = 1; variant <= 2; ++variant) {
            bytes memory data = abi.encodePacked(variant, payload);
            wrapper.maybeErrorCode(data);
            wrapper.maybeErrorCodeSize(data);
        }
        wrapper.asError(payload);
        wrapper.asTruncatedError(payload);
    }

    function testMaybeErrorCodeAboveLimit() public {
        bytes memory payload = Bytes.encode(new bytes(129));
        bytes memory expected = abi.encodeWithSelector(
            MaybeErrorCodeTooLong.selector,
            uint256(129)
        );
        for (uint8 variant = 1; variant <= 2; ++variant) {
            bytes memory data = abi.encodePacked(variant, payload);
            vm.expectRevert(expected);
            wrapper.maybeErrorCode(data);
            vm.expectRevert(expected);
            wrapper.maybeErrorCodeSize(data);
        }
        vm.expectRevert(expected);
        wrapper.asError(payload);
        vm.expectRevert(expected);
        wrapper.asTruncatedError(payload);
    }

    // ============ Fungible amounts ============

    function testSmallestFungibleAmount() public view {
        wrapper.fungibility(hex"0004");
        wrapper.fungibilitySize(hex"0004");
        wrapper.asFungible(hex"04");
    }

    function testZeroFungibleAmountIsRejected() public {
        bytes4 expected = FungibilityCodec.ZeroFungibleAmount.selector;
        vm.expectRevert(expected);
        wrapper.fungibility(hex"0000");
        vm.expectRevert(expected);
        wrapper.fungibilitySize(hex"0000");
        vm.expectRevert(expected);
        wrapper.asFungible(hex"00");
    }

    // The rule applies wherever an asset appears, for single and multiple asset lists.
    function testZeroFungibleAmountIsRejectedInsideLargerValues() public {
        bytes4 expected = FungibilityCodec.ZeroFungibleAmount.selector;
        // One asset: parents 0, `Here`, Fungible(0)
        vm.expectRevert(expected);
        wrapper.assets(hex"0400000000");
        vm.expectRevert(expected);
        wrapper.assetsSize(hex"0400000000");
        // The second of two assets
        vm.expectRevert(expected);
        wrapper.assetsSize(hex"080000000401000000");
        // WithdrawAsset, alone and inside an XCM program
        vm.expectRevert(expected);
        wrapper.instruction(hex"000400000000");
        vm.expectRevert(expected);
        wrapper.xcm(hex"04000400000000");
        // PayFees holds a bare asset
        vm.expectRevert(expected);
        wrapper.instruction(hex"3000000000");
    }
}
