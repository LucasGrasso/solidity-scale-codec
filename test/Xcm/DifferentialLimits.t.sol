// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// List limits and decoding depth, against `polkadot-sdk`. The fixtures (`rust-encoder/src/random.rs`,
// sections "limits" and "depth") hold programs and whether the reference decoder accepts them, with
// the decoding depth limit that applies on chain:
//   - limits: `MAX_ITEMS_IN_ASSETS`, `MaxAssetTransferFilters` and `HintNumVariants`, below, at
//     and one above each limit;
//   - depth: 18 instructions that add levels in different ways, each nested in 0 to 9 programs,
//     and 10 instructions that hold a program, each nested in itself 0 to 9 times.
//   - generalKeys: `GeneralKey` lengths in and outside 1 to 32, which the reference all accepts and this
//     library accepts only in range: a documented difference.
// Sizing and decoding must both agree with the reference, and reject with the error of the limit.
// The encoding side is checked from the same values: the value at the limit encodes back to the
// reference bytes, and one more item makes its encoder revert.

import {Test} from "forge-std/Test.sol";
import {XcmCodec} from "../../src/Xcm/v5/Xcm/XcmCodec.sol";
import {Xcm} from "../../src/Xcm/v5/Xcm/Xcm.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {
    Instruction,
    InstructionVariant,
    InitiateTransferParams,
    SetHintsParams,
    WithdrawAssetParams,
    initiateTransfer,
    setHints,
    InvalidInstructionPayload
} from "../../src/Xcm/v5/Instruction/Instruction.sol";
import {AssetsCodec} from "../../src/Xcm/v5/Assets/AssetsCodec.sol";
import {JunctionCodec} from "../../src/Xcm/v5/Junction/JunctionCodec.sol";
import {Assets} from "../../src/Xcm/v5/Assets/Assets.sol";
import {Asset} from "../../src/Xcm/v5/Asset/Asset.sol";
import {AssetTransferFilter} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilter.sol";
import {Hint} from "../../src/Xcm/v5/Hint/Hint.sol";
import {
    MAX_ITEMS_IN_ASSETS,
    MAX_ASSET_TRANSFER_FILTERS,
    HINT_NUM_VARIANTS
} from "../../src/Xcm/v5/Constants.sol";

/// @dev External entry points, so that tests can observe reverts and their selectors.
contract LimitsHarness {
    function decodeProgram(bytes memory data) external pure {
        XcmCodec.decode(data);
    }

    function sizeProgram(bytes memory data) external pure returns (uint256) {
        return XcmCodec.encodedSizeAt(data, 0);
    }

    function decodeAssets(
        bytes memory data
    ) external pure returns (Assets memory assets) {
        (assets, ) = AssetsCodec.decode(data);
    }

    function encodeAssets(
        Assets memory assets
    ) external pure returns (bytes memory) {
        return AssetsCodec.encode(assets);
    }

    /// @dev The only instruction of a program, without validating it: the payload is taken as is.
    function rawInstruction(
        bytes memory program
    ) external pure returns (Instruction memory x) {
        // A one-instruction program is `0x04` (compact 1) followed by the instruction.
        bytes memory payload = new bytes(program.length - 2);
        for (uint256 i = 0; i < payload.length; ++i)
            payload[i] = program[i + 2];
        x.variant = InstructionVariant(uint8(program[1]));
        x.payload = payload;
    }

    function firstInstruction(
        bytes memory program
    ) external pure returns (Instruction memory) {
        (Xcm memory x, ) = XcmCodec.decode(program);
        return x.instructions[0];
    }

    function asInitiateTransfer(
        Instruction memory x
    ) external pure returns (InitiateTransferParams memory) {
        return InstructionCodec.asInitiateTransfer(x);
    }

    function asSetHints(
        Instruction memory x
    ) external pure returns (SetHintsParams memory) {
        return InstructionCodec.asSetHints(x);
    }

    function asWithdrawAsset(
        Instruction memory x
    ) external pure returns (WithdrawAssetParams memory) {
        return InstructionCodec.asWithdrawAsset(x);
    }

    function encodeInitiateTransfer(
        InitiateTransferParams memory params
    ) external pure returns (bytes memory) {
        return InstructionCodec.encode(initiateTransfer(params));
    }

    function encodeSetHints(
        SetHintsParams memory params
    ) external pure returns (bytes memory) {
        return InstructionCodec.encode(setHints(params));
    }
}

contract DifferentialLimitsTest is Test {
    string private constant FIXTURES = "test/fixtures/xcm_random.json";

    // Labels of the "limits" cases, as in `limit_cases` in the generator.
    uint8 private constant ASSETS_LABEL = 0;
    uint8 private constant FILTERS_LABEL = 1;
    uint8 private constant HINTS_LABEL = 2;

    LimitsHarness private harness;

    function setUp() public {
        harness = new LimitsHarness();
    }

    // ---------------------------------------------------------------- decoding

    function testLimitsMatchReference() public view {
        (bytes[] memory programs, bytes[] memory verdicts) = _section(
            ".limits"
        );
        assertEq(programs.length, 7, "limit cases");
        for (uint256 i = 0; i < programs.length; ++i) {
            uint8 label = uint8(verdicts[i][1]);
            bytes4 expected = label == ASSETS_LABEL
                ? AssetsCodec.InvalidAssetsPayload.selector
                : InstructionCodec.InvalidInstructionPayload.selector;
            _checkVerdict(
                programs[i],
                verdicts[i][0] != 0,
                expected,
                _context(".limits", i)
            );
        }
    }

    function testDepthMatchesReference() public view {
        (bytes[] memory programs, bytes[] memory verdicts) = _section(".depth");
        // 28 shapes, each nested 0 to `MAX_XCM_DECODE_DEPTH + 1` times.
        assertEq(programs.length, 28 * 10, "depth cases");
        uint256 accepted;
        for (uint256 i = 0; i < programs.length; ++i) {
            bool expected = verdicts[i][0] != 0;
            if (expected) ++accepted;
            _checkVerdict(
                programs[i],
                expected,
                InstructionCodec.XcmNestingTooDeep.selector,
                _context(".depth", i)
            );
        }
        // Each shape is accepted up to its own boundary, then rejected (checked by the generator).
        assertGt(accepted, 0, "nothing accepted");
        assertLt(accepted, programs.length, "nothing rejected");
    }

    /// @dev A deliberate difference: the reference decodes a `GeneralKey` of any `length`, and this library
    ///      only 1 to 32 (`codegen/xcm/rules.json`). Fails if either side changes.
    function testGeneralKeyLengthAgainstReference() public view {
        (bytes[] memory programs, bytes[] memory verdicts) = _section(
            ".generalKeys"
        );
        assertEq(programs.length, 6, "general key cases");
        for (uint256 i = 0; i < programs.length; ++i) {
            assertEq(uint8(verdicts[i][0]), 1, "the reference accepts it");
            uint8 length = uint8(verdicts[i][1]);
            _checkVerdict(
                programs[i],
                length >= 1 && length <= 32,
                JunctionCodec.InvalidJunctionPayload.selector,
                _context(".generalKeys", i)
            );
        }
    }

    /// @dev The `Assets` list alone, as `AssetsCodec` sees it inside `WithdrawAsset`.
    function testAssetsLimitMatchesReference() public view {
        (bytes[] memory programs, bytes[] memory verdicts) = _section(
            ".limits"
        );
        for (uint256 i = 0; i < programs.length; ++i) {
            if (uint8(verdicts[i][1]) != ASSETS_LABEL) continue;
            bytes memory list = harness.rawInstruction(programs[i]).payload;
            (bool success, bytes memory result) = address(harness).staticcall(
                abi.encodeCall(harness.decodeAssets, (list))
            );
            assertEq(success, verdicts[i][0] != 0, _context(".limits", i));
            if (!success)
                assertEq(
                    bytes4(result),
                    AssetsCodec.InvalidAssetsPayload.selector
                );
        }
    }

    function testAsHelpersRejectListsAboveLimits() public {
        bytes memory filters = _case(FILTERS_LABEL, false);
        Instruction memory x = harness.rawInstruction(filters);
        vm.expectRevert(InvalidInstructionPayload.selector);
        harness.asInitiateTransfer(x);

        bytes memory hints = _case(HINTS_LABEL, false);
        x = harness.rawInstruction(hints);
        vm.expectRevert(InvalidInstructionPayload.selector);
        harness.asSetHints(x);

        bytes memory assets = _case(ASSETS_LABEL, false);
        x = harness.rawInstruction(assets);
        vm.expectRevert(AssetsCodec.InvalidAssetsPayload.selector);
        harness.asWithdrawAsset(x);
    }

    // ---------------------------------------------------------------- encoding

    function testAssetsEncodeAtLimitAndRejectAbove() public {
        bytes memory program = _case(ASSETS_LABEL, true);
        Assets memory assets = harness
            .asWithdrawAsset(harness.firstInstruction(program))
            .assets;
        assertEq(assets.items.length, MAX_ITEMS_IN_ASSETS);
        assertEq(
            harness.encodeAssets(assets),
            harness.rawInstruction(program).payload
        );

        // One more asset, ordered after the others, so that only the count is wrong.
        Asset[] memory more = new Asset[](assets.items.length + 1);
        for (uint256 i = 0; i < assets.items.length; ++i)
            more[i] = assets.items[i];
        more[assets.items.length] = assets.items[assets.items.length - 1];
        vm.expectRevert(AssetsCodec.InvalidAssetsPayload.selector);
        harness.encodeAssets(Assets({items: more}));
    }

    function testInitiateTransferEncodesAtLimitAndRejectsAbove() public {
        bytes memory program = _case(FILTERS_LABEL, true);
        InitiateTransferParams memory params = harness.asInitiateTransfer(
            harness.firstInstruction(program)
        );
        assertEq(params.assets.length, MAX_ASSET_TRANSFER_FILTERS);
        assertEq(harness.encodeInitiateTransfer(params), _instruction(program));

        AssetTransferFilter[] memory more = new AssetTransferFilter[](
            params.assets.length + 1
        );
        for (uint256 i = 0; i < params.assets.length; ++i)
            more[i] = params.assets[i];
        more[params.assets.length] = params.assets[0];
        params.assets = more;
        vm.expectRevert(InvalidInstructionPayload.selector);
        harness.encodeInitiateTransfer(params);
    }

    function testSetHintsEncodesAtLimitAndRejectsAbove() public {
        bytes memory program = _case(HINTS_LABEL, true);
        SetHintsParams memory params = harness.asSetHints(
            harness.firstInstruction(program)
        );
        assertEq(params.hints.length, HINT_NUM_VARIANTS);
        assertEq(harness.encodeSetHints(params), _instruction(program));

        Hint[] memory more = new Hint[](params.hints.length + 1);
        for (uint256 i = 0; i < params.hints.length; ++i)
            more[i] = params.hints[i];
        more[params.hints.length] = params.hints[0];
        params.hints = more;
        vm.expectRevert(InvalidInstructionPayload.selector);
        harness.encodeSetHints(params);
    }

    // ---------------------------------------------------------------- helpers

    function _checkVerdict(
        bytes memory program,
        bool expected,
        bytes4 selector,
        string memory context
    ) private view {
        (bool decoded, bytes memory decodeResult) = address(harness).staticcall(
            abi.encodeCall(harness.decodeProgram, (program))
        );
        (bool sized, bytes memory sizeResult) = address(harness).staticcall(
            abi.encodeCall(harness.sizeProgram, (program))
        );
        assertEq(decoded, expected, string.concat(context, " decode"));
        assertEq(sized, expected, string.concat(context, " size"));
        if (expected) {
            assertEq(
                abi.decode(sizeResult, (uint256)),
                program.length,
                context
            );
        } else {
            // A rejection must be about the limit, not about some other defect in the case.
            assertEq(bytes4(decodeResult), selector, context);
            assertEq(bytes4(sizeResult), selector, context);
        }
    }

    function _section(
        string memory section
    ) private view returns (bytes[] memory programs, bytes[] memory verdicts) {
        string memory json = vm.readFile(FIXTURES);
        programs = vm.parseJsonBytesArray(
            json,
            string.concat(section, ".encoded")
        );
        verdicts = vm.parseJsonBytesArray(
            json,
            string.concat(section, ".fields")
        );
        assertEq(verdicts.length, programs.length, "mismatched fixtures");
    }

    /// @dev The last "limits" case with `label` and the given verdict. Cases go up in size, so the
    ///      last accepted one is at the limit.
    function _case(
        uint8 label,
        bool accepted
    ) private view returns (bytes memory program) {
        (bytes[] memory programs, bytes[] memory verdicts) = _section(
            ".limits"
        );
        for (uint256 i = 0; i < programs.length; ++i)
            if (
                uint8(verdicts[i][1]) == label &&
                (verdicts[i][0] != 0) == accepted
            ) program = programs[i];
        assertGt(program.length, 0, "missing limit case");
    }

    function _instruction(
        bytes memory program
    ) private pure returns (bytes memory out) {
        out = new bytes(program.length - 1);
        for (uint256 i = 0; i < out.length; ++i) out[i] = program[i + 1];
    }

    function _context(
        string memory section,
        uint256 index
    ) private pure returns (string memory) {
        return string.concat(section, " case ", vm.toString(index));
    }
}
