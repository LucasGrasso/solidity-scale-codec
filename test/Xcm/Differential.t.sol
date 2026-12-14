// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Differential tests against the reference implementation in `polkadot-sdk`.
// The fixtures hold random values encoded by `rust-encoder/src/random.rs`. For each one:
//   - decoding and re-encoding must reproduce the reference bytes, and
//   - every field returned by the `as*` helpers must match the reference field with the same name.
// A field is compared through its standalone SCALE encoding, wrapped as `Vec<u8>`, in the order of
// the Rust definition. This catches a wrong layout even if the encoder and decoder share it.

import {Test} from "forge-std/Test.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {XcmCodec} from "../../src/Xcm/v5/Xcm/XcmCodec.sol";
import {JunctionCodec} from "../../src/Xcm/v5/Junction/JunctionCodec.sol";
import {NetworkIdCodec} from "../../src/Xcm/v5/NetworkId/NetworkIdCodec.sol";
import {ResponseCodec} from "../../src/Xcm/v5/Response/ResponseCodec.sol";
import {AssetsCodec} from "../../src/Xcm/v5/Assets/AssetsCodec.sol";
import {AssetCodec} from "../../src/Xcm/v5/Asset/AssetCodec.sol";
import {AssetFilterCodec} from "../../src/Xcm/v5/AssetFilter/AssetFilterCodec.sol";
import {AssetTransferFilterCodec} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilterCodec.sol";
import {LocationCodec} from "../../src/Xcm/v5/Location/LocationCodec.sol";
import {JunctionsCodec} from "../../src/Xcm/v5/Junctions/JunctionsCodec.sol";
import {QueryResponseInfoCodec} from "../../src/Xcm/v5/QueryResponseInfo/QueryResponseInfoCodec.sol";
import {WeightCodec} from "../../src/Xcm/v5/Weight/WeightCodec.sol";
import {WeightLimitCodec} from "../../src/Xcm/v5/WeightLimit/WeightLimitCodec.sol";
import {OriginKindCodec} from "../../src/Xcm/v5/OriginKind/OriginKindCodec.sol";
import {XcmErrorCodec} from "../../src/Xcm/v5/XcmError/XcmErrorCodec.sol";
import {HintCodec} from "../../src/Xcm/v5/Hint/HintCodec.sol";
import {PalletInfoCodec} from "../../src/Xcm/v5/PalletInfo/PalletInfoCodec.sol";
import {BodyIdCodec} from "../../src/Xcm/v5/BodyId/BodyIdCodec.sol";
import {BodyPartCodec} from "../../src/Xcm/v5/BodyPart/BodyPartCodec.sol";
import {MaybeErrorCodeCodec} from "../../src/Xcm/v3/MaybeErrorCode/MaybeErrorCodeCodec.sol";
import {Bool} from "../../src/Scale/Bool/Bool.sol";
import {Bytes} from "../../src/Scale/Bytes/Bytes.sol";
import {Bytes32} from "../../src/Scale/Bytes/Bytes32.sol";
import {Address} from "../../src/Scale/Address/Address.sol";
import {Compact} from "../../src/Scale/Compact/Compact.sol";
import {U8} from "../../src/Scale/Unsigned/U8.sol";
import {U32} from "../../src/Scale/Unsigned/U32.sol";
import {U64} from "../../src/Scale/Unsigned/U64.sol";
import {U128} from "../../src/Scale/Unsigned/U128.sol";
import {
    Instruction,
    InstructionVariant,
    WithdrawAssetParams,
    ReserveAssetDepositedParams,
    ReceiveTeleportedAssetParams,
    QueryResponseParams,
    TransferAssetParams,
    TransferReserveAssetParams,
    TransactParams,
    HrmpNewChannelOpenRequestParams,
    HrmpChannelAcceptedParams,
    HrmpChannelClosingParams,
    DescendOriginParams,
    ReportErrorParams,
    DepositAssetParams,
    DepositReserveAssetParams,
    ExchangeAssetParams,
    InitiateReserveWithdrawParams,
    InitiateTeleportParams,
    ReportHoldingParams,
    BuyExecutionParams,
    SetErrorHandlerParams,
    SetAppendixParams,
    ClaimAssetParams,
    TrapParams,
    SubscribeVersionParams,
    BurnAssetParams,
    ExpectAssetParams,
    ExpectOriginParams,
    ExpectErrorParams,
    ExpectTransactStatusParams,
    QueryPalletParams,
    ExpectPalletParams,
    ReportTransactStatusParams,
    UniversalOriginParams,
    ExportMessageParams,
    LockAssetParams,
    UnlockAssetParams,
    NoteUnlockableParams,
    RequestUnlockParams,
    SetFeesModeParams,
    SetTopicParams,
    AliasOriginParams,
    UnpaidExecutionParams,
    PayFeesParams,
    InitiateTransferParams,
    ExecuteWithOriginParams,
    SetHintsParams
} from "../../src/Xcm/v5/Instruction/Instruction.sol";
import {
    Junction,
    JunctionVariant,
    ParachainParams,
    AccountId32Params,
    AccountIndex64Params,
    AccountKey20Params,
    PalletInstanceParams,
    GeneralIndexParams,
    GeneralKeyParams,
    PluralityParams,
    GlobalConsensusParams
} from "../../src/Xcm/v5/Junction/Junction.sol";
import {
    NetworkId,
    NetworkIdVariant,
    ByGenesisParams,
    ByForkParams,
    EthereumParams
} from "../../src/Xcm/v5/NetworkId/NetworkId.sol";
import {
    Response,
    ResponseVariant,
    ExecutionResultParams
} from "../../src/Xcm/v5/Response/Response.sol";
import {QueryId} from "../../src/Xcm/v5/Types/QueryId.sol";
import {AssetTransferFilter} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilter.sol";
import {Hint} from "../../src/Xcm/v5/Hint/Hint.sol";
import {PalletInfo} from "../../src/Xcm/v5/PalletInfo/PalletInfo.sol";
import {Xcm} from "../../src/Xcm/v5/Xcm/Xcm.sol";
import {Asset} from "../../src/Xcm/v5/Asset/Asset.sol";
import {Assets} from "../../src/Xcm/v5/Assets/Assets.sol";

/// @dev Reads instruction fields through the `as*` helpers.
contract InstructionFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields
        )
    {
        Instruction memory x;
        (x, bytesRead) = InstructionCodec.decode(data);
        return (
            uint8(x.variant),
            InstructionCodec.encode(x),
            bytesRead,
            _fields(x)
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (Instruction memory x, ) = InstructionCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _fields(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    function _option(
        bool isSome,
        bytes memory value
    ) private pure returns (bytes memory) {
        return
            isSome
                ? abi.encodePacked(uint8(1), value)
                : abi.encodePacked(uint8(0));
    }

    function _filters(
        AssetTransferFilter[] memory items
    ) private pure returns (bytes memory out) {
        out = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            out = bytes.concat(out, AssetTransferFilterCodec.encode(items[i]));
        }
    }

    function _hints(
        Hint[] memory items
    ) private pure returns (bytes memory out) {
        out = Compact.encode(items.length);
        for (uint256 i = 0; i < items.length; ++i) {
            out = bytes.concat(out, HintCodec.encode(items[i]));
        }
    }

    function _fields(Instruction memory x) private pure returns (bytes memory) {
        InstructionVariant v = x.variant;
        if (v == InstructionVariant.WithdrawAsset) return _WithdrawAsset(x);
        if (v == InstructionVariant.ReserveAssetDeposited)
            return _ReserveAssetDeposited(x);
        if (v == InstructionVariant.ReceiveTeleportedAsset)
            return _ReceiveTeleportedAsset(x);
        if (v == InstructionVariant.QueryResponse) return _QueryResponse(x);
        if (v == InstructionVariant.TransferAsset) return _TransferAsset(x);
        if (v == InstructionVariant.TransferReserveAsset)
            return _TransferReserveAsset(x);
        if (v == InstructionVariant.Transact) return _Transact(x);
        if (v == InstructionVariant.HrmpNewChannelOpenRequest)
            return _HrmpNewChannelOpenRequest(x);
        if (v == InstructionVariant.HrmpChannelAccepted)
            return _HrmpChannelAccepted(x);
        if (v == InstructionVariant.HrmpChannelClosing)
            return _HrmpChannelClosing(x);
        if (v == InstructionVariant.ClearOrigin) return _ClearOrigin(x);
        if (v == InstructionVariant.DescendOrigin) return _DescendOrigin(x);
        if (v == InstructionVariant.ReportError) return _ReportError(x);
        if (v == InstructionVariant.DepositAsset) return _DepositAsset(x);
        if (v == InstructionVariant.DepositReserveAsset)
            return _DepositReserveAsset(x);
        if (v == InstructionVariant.ExchangeAsset) return _ExchangeAsset(x);
        if (v == InstructionVariant.InitiateReserveWithdraw)
            return _InitiateReserveWithdraw(x);
        if (v == InstructionVariant.InitiateTeleport)
            return _InitiateTeleport(x);
        if (v == InstructionVariant.ReportHolding) return _ReportHolding(x);
        if (v == InstructionVariant.BuyExecution) return _BuyExecution(x);
        if (v == InstructionVariant.RefundSurplus) return _RefundSurplus(x);
        if (v == InstructionVariant.SetErrorHandler) return _SetErrorHandler(x);
        if (v == InstructionVariant.SetAppendix) return _SetAppendix(x);
        if (v == InstructionVariant.ClearError) return _ClearError(x);
        if (v == InstructionVariant.ClaimAsset) return _ClaimAsset(x);
        if (v == InstructionVariant.Trap) return _Trap(x);
        if (v == InstructionVariant.SubscribeVersion)
            return _SubscribeVersion(x);
        if (v == InstructionVariant.UnsubscribeVersion)
            return _UnsubscribeVersion(x);
        if (v == InstructionVariant.BurnAsset) return _BurnAsset(x);
        if (v == InstructionVariant.ExpectAsset) return _ExpectAsset(x);
        if (v == InstructionVariant.ExpectOrigin) return _ExpectOrigin(x);
        if (v == InstructionVariant.ExpectError) return _ExpectError(x);
        if (v == InstructionVariant.ExpectTransactStatus)
            return _ExpectTransactStatus(x);
        if (v == InstructionVariant.QueryPallet) return _QueryPallet(x);
        if (v == InstructionVariant.ExpectPallet) return _ExpectPallet(x);
        if (v == InstructionVariant.ReportTransactStatus)
            return _ReportTransactStatus(x);
        if (v == InstructionVariant.ClearTransactStatus)
            return _ClearTransactStatus(x);
        if (v == InstructionVariant.UniversalOrigin) return _UniversalOrigin(x);
        if (v == InstructionVariant.ExportMessage) return _ExportMessage(x);
        if (v == InstructionVariant.LockAsset) return _LockAsset(x);
        if (v == InstructionVariant.UnlockAsset) return _UnlockAsset(x);
        if (v == InstructionVariant.NoteUnlockable) return _NoteUnlockable(x);
        if (v == InstructionVariant.RequestUnlock) return _RequestUnlock(x);
        if (v == InstructionVariant.SetFeesMode) return _SetFeesMode(x);
        if (v == InstructionVariant.SetTopic) return _SetTopic(x);
        if (v == InstructionVariant.ClearTopic) return _ClearTopic(x);
        if (v == InstructionVariant.AliasOrigin) return _AliasOrigin(x);
        if (v == InstructionVariant.UnpaidExecution) return _UnpaidExecution(x);
        if (v == InstructionVariant.PayFees) return _PayFees(x);
        if (v == InstructionVariant.InitiateTransfer)
            return _InitiateTransfer(x);
        if (v == InstructionVariant.ExecuteWithOrigin)
            return _ExecuteWithOrigin(x);
        if (v == InstructionVariant.SetHints) return _SetHints(x);
        revert("unhandled instruction variant");
    }

    function _WithdrawAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        WithdrawAssetParams memory p = InstructionCodec.asWithdrawAsset(x);
        return _f(AssetsCodec.encode(p.assets));
    }

    function _ReserveAssetDeposited(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ReserveAssetDepositedParams memory p = InstructionCodec
            .asReserveAssetDeposited(x);
        return _f(AssetsCodec.encode(p.assets));
    }

    function _ReceiveTeleportedAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ReceiveTeleportedAssetParams memory p = InstructionCodec
            .asReceiveTeleportedAsset(x);
        return _f(AssetsCodec.encode(p.assets));
    }

    function _QueryResponse(
        Instruction memory x
    ) private pure returns (bytes memory) {
        QueryResponseParams memory p = InstructionCodec.asQueryResponse(x);
        return
            bytes.concat(
                _f(U64.encode(QueryId.unwrap(p.queryId))),
                _f(ResponseCodec.encode(p.response)),
                _f(WeightCodec.encode(p.maxWeight)),
                _f(
                    _option(
                        p.hasQuerier,
                        p.hasQuerier
                            ? LocationCodec.encode(p.querier)
                            : bytes("")
                    )
                )
            );
    }

    function _TransferAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        TransferAssetParams memory p = InstructionCodec.asTransferAsset(x);
        return
            bytes.concat(
                _f(AssetsCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.beneficiary))
            );
    }

    function _TransferReserveAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        TransferReserveAssetParams memory p = InstructionCodec
            .asTransferReserveAsset(x);
        return
            bytes.concat(
                _f(AssetsCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.dest)),
                _f(p.xcm)
            );
    }

    function _Transact(
        Instruction memory x
    ) private pure returns (bytes memory) {
        TransactParams memory p = InstructionCodec.asTransact(x);
        return
            bytes.concat(
                _f(OriginKindCodec.encode(p.originKind)),
                _f(
                    _option(
                        p.hasFallbackMaxWeight,
                        p.hasFallbackMaxWeight
                            ? WeightCodec.encode(p.fallbackMaxWeight)
                            : bytes("")
                    )
                ),
                _f(Bytes.encode(p.call))
            );
    }

    function _HrmpNewChannelOpenRequest(
        Instruction memory x
    ) private pure returns (bytes memory) {
        HrmpNewChannelOpenRequestParams memory p = InstructionCodec
            .asHrmpNewChannelOpenRequest(x);
        return
            bytes.concat(
                _f(U32.encode(p.sender)),
                _f(U32.encode(p.maxMessageSize)),
                _f(U32.encode(p.maxCapacity))
            );
    }

    function _HrmpChannelAccepted(
        Instruction memory x
    ) private pure returns (bytes memory) {
        HrmpChannelAcceptedParams memory p = InstructionCodec
            .asHrmpChannelAccepted(x);
        return _f(U32.encode(p.recipient));
    }

    function _HrmpChannelClosing(
        Instruction memory x
    ) private pure returns (bytes memory) {
        HrmpChannelClosingParams memory p = InstructionCodec
            .asHrmpChannelClosing(x);
        return
            bytes.concat(
                _f(U32.encode(p.initiator)),
                _f(U32.encode(p.sender)),
                _f(U32.encode(p.recipient))
            );
    }

    function _ClearOrigin(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InstructionCodec.asClearOrigin(x);
        return "";
    }

    function _DescendOrigin(
        Instruction memory x
    ) private pure returns (bytes memory) {
        DescendOriginParams memory p = InstructionCodec.asDescendOrigin(x);
        return _f(JunctionsCodec.encode(p.interior));
    }

    function _ReportError(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ReportErrorParams memory p = InstructionCodec.asReportError(x);
        return _f(QueryResponseInfoCodec.encode(p.responseInfo));
    }

    function _DepositAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        DepositAssetParams memory p = InstructionCodec.asDepositAsset(x);
        return
            bytes.concat(
                _f(AssetFilterCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.beneficiary))
            );
    }

    function _DepositReserveAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        DepositReserveAssetParams memory p = InstructionCodec
            .asDepositReserveAsset(x);
        return
            bytes.concat(
                _f(AssetFilterCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.dest)),
                _f(p.xcm)
            );
    }

    function _ExchangeAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExchangeAssetParams memory p = InstructionCodec.asExchangeAsset(x);
        return
            bytes.concat(
                _f(AssetFilterCodec.encode(p.give)),
                _f(AssetsCodec.encode(p.want)),
                _f(Bool.encode(p.maximal))
            );
    }

    function _InitiateReserveWithdraw(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InitiateReserveWithdrawParams memory p = InstructionCodec
            .asInitiateReserveWithdraw(x);
        return
            bytes.concat(
                _f(AssetFilterCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.reserve)),
                _f(p.xcm)
            );
    }

    function _InitiateTeleport(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InitiateTeleportParams memory p = InstructionCodec.asInitiateTeleport(
            x
        );
        return
            bytes.concat(
                _f(AssetFilterCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.dest)),
                _f(p.xcm)
            );
    }

    function _ReportHolding(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ReportHoldingParams memory p = InstructionCodec.asReportHolding(x);
        return
            bytes.concat(
                _f(QueryResponseInfoCodec.encode(p.responseInfo)),
                _f(AssetFilterCodec.encode(p.assets))
            );
    }

    function _BuyExecution(
        Instruction memory x
    ) private pure returns (bytes memory) {
        BuyExecutionParams memory p = InstructionCodec.asBuyExecution(x);
        return
            bytes.concat(
                _f(AssetCodec.encode(p.fees)),
                _f(WeightLimitCodec.encode(p.weightLimit))
            );
    }

    function _RefundSurplus(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InstructionCodec.asRefundSurplus(x);
        return "";
    }

    function _SetErrorHandler(
        Instruction memory x
    ) private pure returns (bytes memory) {
        SetErrorHandlerParams memory p = InstructionCodec.asSetErrorHandler(x);
        return _f(p.xcm);
    }

    function _SetAppendix(
        Instruction memory x
    ) private pure returns (bytes memory) {
        SetAppendixParams memory p = InstructionCodec.asSetAppendix(x);
        return _f(p.xcm);
    }

    function _ClearError(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InstructionCodec.asClearError(x);
        return "";
    }

    function _ClaimAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ClaimAssetParams memory p = InstructionCodec.asClaimAsset(x);
        return
            bytes.concat(
                _f(AssetsCodec.encode(p.assets)),
                _f(LocationCodec.encode(p.ticket))
            );
    }

    function _Trap(Instruction memory x) private pure returns (bytes memory) {
        TrapParams memory p = InstructionCodec.asTrap(x);
        return _f(U64.encode(p.code));
    }

    function _SubscribeVersion(
        Instruction memory x
    ) private pure returns (bytes memory) {
        SubscribeVersionParams memory p = InstructionCodec.asSubscribeVersion(
            x
        );
        return
            bytes.concat(
                _f(U64.encode(QueryId.unwrap(p.queryId))),
                _f(WeightCodec.encode(p.maxResponseWeight))
            );
    }

    function _UnsubscribeVersion(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InstructionCodec.asUnsubscribeVersion(x);
        return "";
    }

    function _BurnAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        BurnAssetParams memory p = InstructionCodec.asBurnAsset(x);
        return _f(AssetsCodec.encode(p.assets));
    }

    function _ExpectAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExpectAssetParams memory p = InstructionCodec.asExpectAsset(x);
        return _f(AssetsCodec.encode(p.assets));
    }

    function _ExpectOrigin(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExpectOriginParams memory p = InstructionCodec.asExpectOrigin(x);
        return
            _f(
                _option(
                    p.hasOrigin,
                    p.hasOrigin ? LocationCodec.encode(p.origin) : bytes("")
                )
            );
    }

    function _ExpectError(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExpectErrorParams memory p = InstructionCodec.asExpectError(x);
        return
            _f(
                _option(
                    p.hasError,
                    p.hasError
                        ? abi.encodePacked(
                            U32.encode(p.index),
                            XcmErrorCodec.encode(p.err)
                        )
                        : bytes("")
                )
            );
    }

    function _ExpectTransactStatus(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExpectTransactStatusParams memory p = InstructionCodec
            .asExpectTransactStatus(x);
        return _f(MaybeErrorCodeCodec.encode(p.transactStatus));
    }

    function _QueryPallet(
        Instruction memory x
    ) private pure returns (bytes memory) {
        QueryPalletParams memory p = InstructionCodec.asQueryPallet(x);
        return
            bytes.concat(
                _f(Bytes.encode(p.moduleName)),
                _f(QueryResponseInfoCodec.encode(p.responseInfo))
            );
    }

    function _ExpectPallet(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExpectPalletParams memory p = InstructionCodec.asExpectPallet(x);
        return
            bytes.concat(
                _f(U32.encode(p.index)),
                _f(Bytes.encode(p.name)),
                _f(Bytes.encode(p.moduleName)),
                _f(U32.encode(p.crateMajor)),
                _f(U32.encode(p.minCrateMinor))
            );
    }

    function _ReportTransactStatus(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ReportTransactStatusParams memory p = InstructionCodec
            .asReportTransactStatus(x);
        return _f(QueryResponseInfoCodec.encode(p.responseInfo));
    }

    function _ClearTransactStatus(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InstructionCodec.asClearTransactStatus(x);
        return "";
    }

    function _UniversalOrigin(
        Instruction memory x
    ) private pure returns (bytes memory) {
        UniversalOriginParams memory p = InstructionCodec.asUniversalOrigin(x);
        return _f(JunctionCodec.encode(p.junction));
    }

    function _ExportMessage(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExportMessageParams memory p = InstructionCodec.asExportMessage(x);
        return
            bytes.concat(
                _f(NetworkIdCodec.encode(p.network)),
                _f(JunctionsCodec.encode(p.destination)),
                _f(p.xcm)
            );
    }

    function _LockAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        LockAssetParams memory p = InstructionCodec.asLockAsset(x);
        return
            bytes.concat(
                _f(AssetCodec.encode(p.asset)),
                _f(LocationCodec.encode(p.unlocker))
            );
    }

    function _UnlockAsset(
        Instruction memory x
    ) private pure returns (bytes memory) {
        UnlockAssetParams memory p = InstructionCodec.asUnlockAsset(x);
        return
            bytes.concat(
                _f(AssetCodec.encode(p.asset)),
                _f(LocationCodec.encode(p.target))
            );
    }

    function _NoteUnlockable(
        Instruction memory x
    ) private pure returns (bytes memory) {
        NoteUnlockableParams memory p = InstructionCodec.asNoteUnlockable(x);
        return
            bytes.concat(
                _f(AssetCodec.encode(p.asset)),
                _f(LocationCodec.encode(p.owner))
            );
    }

    function _RequestUnlock(
        Instruction memory x
    ) private pure returns (bytes memory) {
        RequestUnlockParams memory p = InstructionCodec.asRequestUnlock(x);
        return
            bytes.concat(
                _f(AssetCodec.encode(p.asset)),
                _f(LocationCodec.encode(p.locker))
            );
    }

    function _SetFeesMode(
        Instruction memory x
    ) private pure returns (bytes memory) {
        SetFeesModeParams memory p = InstructionCodec.asSetFeesMode(x);
        return _f(Bool.encode(p.jitWithdraw));
    }

    function _SetTopic(
        Instruction memory x
    ) private pure returns (bytes memory) {
        SetTopicParams memory p = InstructionCodec.asSetTopic(x);
        return _f(Bytes32.encode(p.topic));
    }

    function _ClearTopic(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InstructionCodec.asClearTopic(x);
        return "";
    }

    function _AliasOrigin(
        Instruction memory x
    ) private pure returns (bytes memory) {
        AliasOriginParams memory p = InstructionCodec.asAliasOrigin(x);
        return _f(LocationCodec.encode(p.location));
    }

    function _UnpaidExecution(
        Instruction memory x
    ) private pure returns (bytes memory) {
        UnpaidExecutionParams memory p = InstructionCodec.asUnpaidExecution(x);
        return
            bytes.concat(
                _f(WeightLimitCodec.encode(p.weightLimit)),
                _f(
                    _option(
                        p.hasCheckOrigin,
                        p.hasCheckOrigin
                            ? LocationCodec.encode(p.checkOrigin)
                            : bytes("")
                    )
                )
            );
    }

    function _PayFees(
        Instruction memory x
    ) private pure returns (bytes memory) {
        PayFeesParams memory p = InstructionCodec.asPayFees(x);
        return _f(AssetCodec.encode(p.asset));
    }

    function _InitiateTransfer(
        Instruction memory x
    ) private pure returns (bytes memory) {
        InitiateTransferParams memory p = InstructionCodec.asInitiateTransfer(
            x
        );
        return
            bytes.concat(
                _f(LocationCodec.encode(p.destination)),
                _f(
                    _option(
                        p.hasRemoteFees,
                        p.hasRemoteFees
                            ? AssetTransferFilterCodec.encode(p.remoteFees)
                            : bytes("")
                    )
                ),
                _f(Bool.encode(p.preserveOrigin)),
                _f(_filters(p.assets)),
                _f(p.remoteXcm)
            );
    }

    function _ExecuteWithOrigin(
        Instruction memory x
    ) private pure returns (bytes memory) {
        ExecuteWithOriginParams memory p = InstructionCodec.asExecuteWithOrigin(
            x
        );
        return
            bytes.concat(
                _f(
                    _option(
                        p.hasDescendantOrigin,
                        p.hasDescendantOrigin
                            ? JunctionsCodec.encode(p.descendantOrigin)
                            : bytes("")
                    )
                ),
                _f(p.xcm)
            );
    }

    function _SetHints(
        Instruction memory x
    ) private pure returns (bytes memory) {
        SetHintsParams memory p = InstructionCodec.asSetHints(x);
        return _f(_hints(p.hints));
    }
}

/// @dev Reads fields of nested types through their `as*` helpers.
contract NestedFields {
    function junction(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields
        )
    {
        Junction memory x;
        (x, bytesRead) = JunctionCodec.decode(data);
        return (
            uint8(x.variant),
            JunctionCodec.encode(x),
            bytesRead,
            _junctionFields(x)
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function junctionPadded(bytes memory data) external pure {
        (Junction memory x, ) = JunctionCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _junctionFields(x);
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function networkIdPadded(bytes memory data) external pure {
        (NetworkId memory x, ) = NetworkIdCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _networkIdFields(x);
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function responsePadded(bytes memory data) external pure {
        (Response memory x, ) = ResponseCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _responseFields(x);
    }

    function networkId(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields
        )
    {
        NetworkId memory x;
        (x, bytesRead) = NetworkIdCodec.decode(data);
        return (
            uint8(x.variant),
            NetworkIdCodec.encode(x),
            bytesRead,
            _networkIdFields(x)
        );
    }

    function response(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields
        )
    {
        Response memory x;
        (x, bytesRead) = ResponseCodec.decode(data);
        return (
            uint8(x.variant),
            ResponseCodec.encode(x),
            bytesRead,
            _responseFields(x)
        );
    }

    /// @dev Reverts unless both ways of walking an asset list accept it.
    function assetList(bytes memory data) external pure {
        AssetsCodec.decode(data);
    }

    function assetListSize(bytes memory data) external pure returns (uint256) {
        return AssetsCodec.encodedSizeAt(data, 0);
    }

    /// @dev Reads the items one by one, skipping the ordering check, and encodes them. Reverts unless the
    ///      encoder accepts them, and then checks that it gives back `data`.
    function assetListEncode(bytes memory data) external pure {
        (uint256 length, uint256 cursor) = Compact.decode(data);
        Assets memory assets;
        assets.items = new Asset[](length);
        for (uint256 i = 0; i < length; ++i) {
            uint256 n;
            (assets.items[i], n) = AssetCodec.decodeAt(data, cursor);
            cursor += n;
        }
        require(cursor == data.length);
        require(keccak256(AssetsCodec.encode(assets)) == keccak256(data));
    }

    function program(
        bytes memory data
    ) external pure returns (bytes memory encoded, uint256 bytesRead) {
        Xcm memory x;
        (x, bytesRead) = XcmCodec.decode(data);
        encoded = XcmCodec.encode(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    function _option(
        bool isSome,
        bytes memory value
    ) private pure returns (bytes memory) {
        return
            isSome
                ? abi.encodePacked(uint8(1), value)
                : abi.encodePacked(uint8(0));
    }

    function _junctionFields(
        Junction memory x
    ) private pure returns (bytes memory) {
        JunctionVariant v = x.variant;
        if (v == JunctionVariant.Parachain) return _Parachain(x);
        if (v == JunctionVariant.AccountId32) return _AccountId32(x);
        if (v == JunctionVariant.AccountIndex64) return _AccountIndex64(x);
        if (v == JunctionVariant.AccountKey20) return _AccountKey20(x);
        if (v == JunctionVariant.PalletInstance) return _PalletInstance(x);
        if (v == JunctionVariant.GeneralIndex) return _GeneralIndex(x);
        if (v == JunctionVariant.GeneralKey) return _GeneralKey(x);
        if (v == JunctionVariant.Plurality) return _Plurality(x);
        if (v == JunctionVariant.GlobalConsensus) return _GlobalConsensus(x);
        if (v == JunctionVariant.OnlyChild) {
            JunctionCodec.asOnlyChild(x);
            return "";
        }
        revert("unhandled junction variant");
    }

    function _Parachain(Junction memory x) private pure returns (bytes memory) {
        ParachainParams memory p = JunctionCodec.asParachain(x);
        return _f(U32.encode(p.parachainId));
    }

    function _AccountId32(
        Junction memory x
    ) private pure returns (bytes memory) {
        AccountId32Params memory p = JunctionCodec.asAccountId32(x);
        return
            bytes.concat(
                _f(
                    _option(
                        p.hasNetwork,
                        p.hasNetwork
                            ? NetworkIdCodec.encode(p.network)
                            : bytes("")
                    )
                ),
                _f(Bytes32.encode(p.id))
            );
    }

    function _AccountIndex64(
        Junction memory x
    ) private pure returns (bytes memory) {
        AccountIndex64Params memory p = JunctionCodec.asAccountIndex64(x);
        return
            bytes.concat(
                _f(
                    _option(
                        p.hasNetwork,
                        p.hasNetwork
                            ? NetworkIdCodec.encode(p.network)
                            : bytes("")
                    )
                ),
                _f(U64.encode(p.index))
            );
    }

    function _AccountKey20(
        Junction memory x
    ) private pure returns (bytes memory) {
        AccountKey20Params memory p = JunctionCodec.asAccountKey20(x);
        return
            bytes.concat(
                _f(
                    _option(
                        p.hasNetwork,
                        p.hasNetwork
                            ? NetworkIdCodec.encode(p.network)
                            : bytes("")
                    )
                ),
                _f(Address.encode(p.key))
            );
    }

    function _PalletInstance(
        Junction memory x
    ) private pure returns (bytes memory) {
        PalletInstanceParams memory p = JunctionCodec.asPalletInstance(x);
        return _f(U8.encode(p.instance));
    }

    function _GeneralIndex(
        Junction memory x
    ) private pure returns (bytes memory) {
        GeneralIndexParams memory p = JunctionCodec.asGeneralIndex(x);
        return _f(U128.encode(p.index));
    }

    function _GeneralKey(
        Junction memory x
    ) private pure returns (bytes memory) {
        GeneralKeyParams memory p = JunctionCodec.asGeneralKey(x);
        return bytes.concat(_f(U8.encode(p.length)), _f(Bytes32.encode(p.key)));
    }

    function _Plurality(Junction memory x) private pure returns (bytes memory) {
        PluralityParams memory p = JunctionCodec.asPlurality(x);
        return
            bytes.concat(
                _f(BodyIdCodec.encode(p.id)),
                _f(BodyPartCodec.encode(p.part))
            );
    }

    function _GlobalConsensus(
        Junction memory x
    ) private pure returns (bytes memory) {
        GlobalConsensusParams memory p = JunctionCodec.asGlobalConsensus(x);
        return _f(NetworkIdCodec.encode(p.network));
    }

    function _networkIdFields(
        NetworkId memory x
    ) private pure returns (bytes memory) {
        if (x.variant == NetworkIdVariant.ByGenesis) {
            ByGenesisParams memory p = NetworkIdCodec.asByGenesis(x);
            return _f(Bytes32.encode(p.genesisHash));
        }
        if (x.variant == NetworkIdVariant.ByFork) {
            ByForkParams memory p = NetworkIdCodec.asFork(x);
            return
                bytes.concat(
                    _f(U64.encode(p.blockNumber)),
                    _f(Bytes32.encode(p.blockHash))
                );
        }
        if (x.variant == NetworkIdVariant.Ethereum) {
            EthereumParams memory p = NetworkIdCodec.asEthereum(x);
            return _f(U64.encode(p.chainId));
        }
        if (x.variant == NetworkIdVariant.Polkadot)
            NetworkIdCodec.asPolkadot(x);
        else if (x.variant == NetworkIdVariant.Kusama)
            NetworkIdCodec.asKusama(x);
        else if (x.variant == NetworkIdVariant.BitcoinCore)
            NetworkIdCodec.asBitcoinCore(x);
        else if (x.variant == NetworkIdVariant.BitcoinCash)
            NetworkIdCodec.asBitcoinCash(x);
        else NetworkIdCodec.asPolkadotBulletin(x);
        return "";
    }

    function _responseFields(
        Response memory x
    ) private pure returns (bytes memory) {
        if (x.variant == ResponseVariant.Null) {
            ResponseCodec.asNull(x);
            return "";
        }
        if (x.variant == ResponseVariant.Assets) {
            return _f(AssetsCodec.encode(ResponseCodec.asAssets(x).assets));
        }
        if (x.variant == ResponseVariant.ExecutionResult) {
            ExecutionResultParams memory p = ResponseCodec.asExecutionResult(x);
            return
                _f(
                    _option(
                        p.hasError,
                        p.hasError
                            ? abi.encodePacked(
                                U32.encode(p.index),
                                XcmErrorCodec.encode(p.err)
                            )
                            : bytes("")
                    )
                );
        }
        if (x.variant == ResponseVariant.Version) {
            return _f(U32.encode(ResponseCodec.asVersion(x).version));
        }
        if (x.variant == ResponseVariant.PalletsInfo) {
            PalletInfo[] memory pallets = ResponseCodec
                .asPalletsInfo(x)
                .pallets;
            bytes memory out = Compact.encode(pallets.length);
            for (uint256 i = 0; i < pallets.length; ++i) {
                out = bytes.concat(out, PalletInfoCodec.encode(pallets[i]));
            }
            return _f(out);
        }
        return
            _f(
                MaybeErrorCodeCodec.encode(
                    ResponseCodec.asDispatchResult(x).result
                )
            );
    }
}

contract DifferentialTest is Test {
    string private constant FIXTURES = "test/fixtures/xcm_random.json";

    // Must match `CASES_PER_VARIANT` in the generator.
    uint256 private constant CASES_PER_VARIANT = 12;

    InstructionFields private instructionFields;
    NestedFields private nestedFields;

    function setUp() public {
        instructionFields = new InstructionFields();
        nestedFields = new NestedFields();
    }

    function testInstructionsMatchReference() public view {
        _checkSection(".instructions", 52, instructionFields.check);
    }

    function testJunctionsMatchReference() public view {
        _checkSection(".junctions", 10, nestedFields.junction);
    }

    // Wire indices of `NetworkId` are not contiguous, so the variant is not derived from the case.
    function testNetworkIdsMatchReference() public view {
        _checkSection(".networkIds", 0, nestedFields.networkId);
    }

    function testResponsesMatchReference() public view {
        _checkSection(".responses", 6, nestedFields.response);
    }

    function testInstructionAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".instructions",
            instructionFields.readPadded,
            InstructionCodec.InvalidInstructionPayload.selector
        );
    }

    function testJunctionAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".junctions",
            nestedFields.junctionPadded,
            JunctionCodec.InvalidJunctionPayload.selector
        );
    }

    function testNetworkIdAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".networkIds",
            nestedFields.networkIdPadded,
            NetworkIdCodec.InvalidNetworkIdPayload.selector
        );
    }

    function testResponseAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".responses",
            nestedFields.responsePadded,
            ResponseCodec.InvalidResponsePayload.selector
        );
    }

    /// @dev Every case, with one byte added to its payload, must be rejected by its `as*` helper.
    function _checkPadded(
        string memory section,
        function(bytes memory) external pure padded,
        bytes4 payloadError
    ) private view {
        bytes[] memory encoded = vm.parseJsonBytesArray(
            vm.readFile(FIXTURES),
            string.concat(section, ".encoded")
        );
        for (uint256 i = 0; i < encoded.length; ++i) {
            (bool ok, bytes memory result) = address(padded.address).staticcall(
                abi.encodeCall(padded, (encoded[i]))
            );
            string memory context = string.concat(
                section,
                " case ",
                vm.toString(i)
            );
            assertFalse(ok, context);
            assertEq(bytes4(result), payloadError, context);
        }
    }

    function testProgramsMatchReference() public view {
        string memory json = vm.readFile(FIXTURES);
        bytes[] memory encoded = vm.parseJsonBytesArray(
            json,
            ".programs.encoded"
        );
        assertGt(encoded.length, 0, "no programs");
        for (uint256 i = 0; i < encoded.length; ++i) {
            string memory context = _context(json, ".programs", i);
            (bytes memory reencoded, uint256 bytesRead) = nestedFields.program(
                encoded[i]
            );
            assertEq(bytesRead, encoded[i].length, context);
            assertEq(reencoded, encoded[i], context);
        }
    }

    // Each case is a two-element list and whether the reference implementation accepts it.
    function testAssetOrderingMatchesReference() public view {
        string memory json = vm.readFile(FIXTURES);
        bytes[] memory encoded = vm.parseJsonBytesArray(
            json,
            ".assetLists.encoded"
        );
        bytes[] memory verdicts = vm.parseJsonBytesArray(
            json,
            ".assetLists.fields"
        );
        assertEq(verdicts.length, encoded.length, "mismatched fixtures");

        uint256 accepted;
        for (uint256 i = 0; i < encoded.length; ++i) {
            string memory context = _context(json, ".assetLists", i);
            bool expected = verdicts[i][0] != 0;
            if (expected) ++accepted;
            _checkRejection(
                abi.encodeCall(nestedFields.assetList, (encoded[i])),
                expected,
                context
            );
            _checkRejection(
                abi.encodeCall(nestedFields.assetListSize, (encoded[i])),
                expected,
                context
            );
            _checkRejection(
                abi.encodeCall(nestedFields.assetListEncode, (encoded[i])),
                expected,
                context
            );
        }
        // Both verdicts must be well represented for the comparison to mean anything.
        assertGt(accepted, encoded.length / 5, "too few accepted lists");
        assertLt(accepted, (encoded.length * 4) / 5, "too few rejected lists");
    }

    function _checkRejection(
        bytes memory call_,
        bool expected,
        string memory context
    ) private view {
        (bool success, bytes memory result) = address(nestedFields).staticcall(
            call_
        );
        assertEq(success, expected, context);
        // A rejection must be about the order, not about some other defect in the case.
        if (!success) {
            assertEq(
                bytes4(result),
                AssetsCodec.AssetsNotSortedAndDeduplicated.selector,
                context
            );
        }
    }

    /// @param variants The number of variants if cases are grouped by wire index, or zero.
    function _checkSection(
        string memory section,
        uint256 variants,
        function(
            bytes memory
        )
            external
            pure
            returns (uint8, bytes memory, uint256, bytes memory) check
    ) private view {
        string memory json = vm.readFile(FIXTURES);
        bytes[] memory encoded = vm.parseJsonBytesArray(
            json,
            string.concat(section, ".encoded")
        );
        bytes[] memory fields = vm.parseJsonBytesArray(
            json,
            string.concat(section, ".fields")
        );
        assertGt(encoded.length, 0, "no cases");
        assertEq(fields.length, encoded.length, "mismatched fixtures");
        if (variants != 0) {
            assertEq(
                encoded.length,
                variants * CASES_PER_VARIANT,
                "missing variants"
            );
        }

        for (uint256 i = 0; i < encoded.length; ++i) {
            string memory context = _context(json, section, i);
            (
                uint8 variant,
                bytes memory reencoded,
                uint256 bytesRead,
                bytes memory actual
            ) = check(encoded[i]);
            if (variants != 0)
                assertEq(variant, i / CASES_PER_VARIANT, context);
            assertEq(bytesRead, encoded[i].length, context);
            assertEq(reencoded, encoded[i], context);
            assertEq(actual, fields[i], context);
        }
    }

    function _context(
        string memory json,
        string memory section,
        uint256 index
    ) private pure returns (string memory) {
        return
            string.concat(
                "seed ",
                vm.parseJsonString(json, ".seed"),
                " ",
                section,
                " case ",
                vm.toString(index)
            );
    }
}
