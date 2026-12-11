// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Checks every constructor against `polkadot-sdk`: for each random reference value in the fixtures
// (`rust-encoder/src/random.rs`), `constructor(asVariant(decode(bytes)))` must encode to the same
// bytes. A constructor that encodes its fields in the wrong order or form fails here, even where
// the hand-written tests build payloads directly.

import {Test} from "forge-std/Test.sol";
import {
    Instruction,
    InstructionVariant,
    AliasOriginParams,
    BurnAssetParams,
    BuyExecutionParams,
    ClaimAssetParams,
    DepositAssetParams,
    DepositReserveAssetParams,
    DescendOriginParams,
    ExchangeAssetParams,
    ExecuteWithOriginParams,
    ExpectAssetParams,
    ExpectErrorParams,
    ExpectOriginParams,
    ExpectPalletParams,
    ExpectTransactStatusParams,
    ExportMessageParams,
    HrmpChannelAcceptedParams,
    HrmpChannelClosingParams,
    HrmpNewChannelOpenRequestParams,
    InitiateReserveWithdrawParams,
    InitiateTeleportParams,
    InitiateTransferParams,
    LockAssetParams,
    NoteUnlockableParams,
    PayFeesParams,
    QueryPalletParams,
    QueryResponseParams,
    ReceiveTeleportedAssetParams,
    ReportErrorParams,
    ReportHoldingParams,
    ReportTransactStatusParams,
    RequestUnlockParams,
    ReserveAssetDepositedParams,
    SetAppendixParams,
    SetErrorHandlerParams,
    SetFeesModeParams,
    SetHintsParams,
    SetTopicParams,
    SubscribeVersionParams,
    TransactParams,
    TransferAssetParams,
    TransferReserveAssetParams,
    TrapParams,
    UniversalOriginParams,
    UnlockAssetParams,
    UnpaidExecutionParams,
    WithdrawAssetParams,
    aliasOrigin as instructionAliasOrigin,
    burnAsset as instructionBurnAsset,
    buyExecution as instructionBuyExecution,
    claimAsset as instructionClaimAsset,
    clearError as instructionClearError,
    clearOrigin as instructionClearOrigin,
    clearTopic as instructionClearTopic,
    clearTransactStatus as instructionClearTransactStatus,
    depositAsset as instructionDepositAsset,
    depositReserveAsset as instructionDepositReserveAsset,
    descendOrigin as instructionDescendOrigin,
    exchangeAsset as instructionExchangeAsset,
    executeWithOrigin as instructionExecuteWithOrigin,
    expectAsset as instructionExpectAsset,
    expectError as instructionExpectError,
    expectOrigin as instructionExpectOrigin,
    expectPallet as instructionExpectPallet,
    expectTransactStatus as instructionExpectTransactStatus,
    exportMessage as instructionExportMessage,
    hrmpChannelAccepted as instructionHrmpChannelAccepted,
    hrmpChannelClosing as instructionHrmpChannelClosing,
    hrmpNewChannelOpenRequest as instructionHrmpNewChannelOpenRequest,
    initiateReserveWithdraw as instructionInitiateReserveWithdraw,
    initiateTeleport as instructionInitiateTeleport,
    initiateTransfer as instructionInitiateTransfer,
    lockAsset as instructionLockAsset,
    noteUnlockable as instructionNoteUnlockable,
    payFees as instructionPayFees,
    queryPallet as instructionQueryPallet,
    queryResponse as instructionQueryResponse,
    receiveTeleportedAsset as instructionReceiveTeleportedAsset,
    refundSurplus as instructionRefundSurplus,
    reportError as instructionReportError,
    reportHolding as instructionReportHolding,
    reportTransactStatus as instructionReportTransactStatus,
    requestUnlock as instructionRequestUnlock,
    reserveAssetDeposited as instructionReserveAssetDeposited,
    setAppendix as instructionSetAppendix,
    setErrorHandler as instructionSetErrorHandler,
    setFeesMode as instructionSetFeesMode,
    setHints as instructionSetHints,
    setTopic as instructionSetTopic,
    subscribeVersion as instructionSubscribeVersion,
    transact as instructionTransact,
    transferAsset as instructionTransferAsset,
    transferReserveAsset as instructionTransferReserveAsset,
    trap as instructionTrap,
    universalOrigin as instructionUniversalOrigin,
    unlockAsset as instructionUnlockAsset,
    unpaidExecution as instructionUnpaidExecution,
    unsubscribeVersion as instructionUnsubscribeVersion,
    withdrawAsset as instructionWithdrawAsset
} from "../../src/Xcm/v5/Instruction/Instruction.sol";
import {
    Junction,
    JunctionVariant,
    AccountId32Params,
    AccountIndex64Params,
    AccountKey20Params,
    GeneralIndexParams,
    GeneralKeyParams,
    GlobalConsensusParams,
    PalletInstanceParams,
    ParachainParams,
    PluralityParams,
    accountId32 as junctionAccountId32,
    accountIndex64 as junctionAccountIndex64,
    accountKey20 as junctionAccountKey20,
    generalIndex as junctionGeneralIndex,
    generalKey as junctionGeneralKey,
    globalConsensus as junctionGlobalConsensus,
    onlyChild as junctionOnlyChild,
    palletInstance as junctionPalletInstance,
    parachain as junctionParachain,
    plurality as junctionPlurality
} from "../../src/Xcm/v5/Junction/Junction.sol";
import {
    NetworkId,
    NetworkIdVariant,
    ByForkParams,
    ByGenesisParams,
    EthereumParams,
    bitcoinCash as networkIdBitcoinCash,
    bitcoinCore as networkIdBitcoinCore,
    byFork as networkIdByFork,
    byGenesis as networkIdByGenesis,
    ethereum as networkIdEthereum,
    kusama as networkIdKusama,
    polkadot as networkIdPolkadot,
    polkadotBulletin as networkIdPolkadotBulletin
} from "../../src/Xcm/v5/NetworkId/NetworkId.sol";
import {
    Response,
    ResponseVariant,
    AssetsParams,
    DispatchResultParams,
    ExecutionResultParams,
    PalletsInfoParams,
    VersionParams,
    assets as responseAssets,
    dispatchResult as responseDispatchResult,
    executionResult as responseExecutionResult,
    null_ as responseNull,
    palletsInfo as responsePalletsInfo,
    version as responseVersion
} from "../../src/Xcm/v5/Response/Response.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {JunctionCodec} from "../../src/Xcm/v5/Junction/JunctionCodec.sol";
import {NetworkIdCodec} from "../../src/Xcm/v5/NetworkId/NetworkIdCodec.sol";
import {ResponseCodec} from "../../src/Xcm/v5/Response/ResponseCodec.sol";

/// @dev Rebuilds a decoded `Instruction` with the constructor of its variant, from its `as*` helper.
contract InstructionRebuilder {
    function instruction(
        bytes memory data
    ) external pure returns (bytes memory) {
        (Instruction memory x, ) = InstructionCodec.decode(data);
        return _instruction(x);
    }

    // solhint-disable-next-line function-max-lines, code-complexity
    function _instruction(
        Instruction memory x
    ) private pure returns (bytes memory) {
        if (x.variant == InstructionVariant.WithdrawAsset)
            return
                InstructionCodec.encode(
                    instructionWithdrawAsset(
                        InstructionCodec.asWithdrawAsset(x)
                    )
                );
        if (x.variant == InstructionVariant.ReserveAssetDeposited)
            return
                InstructionCodec.encode(
                    instructionReserveAssetDeposited(
                        InstructionCodec.asReserveAssetDeposited(x)
                    )
                );
        if (x.variant == InstructionVariant.ReceiveTeleportedAsset)
            return
                InstructionCodec.encode(
                    instructionReceiveTeleportedAsset(
                        InstructionCodec.asReceiveTeleportedAsset(x)
                    )
                );
        if (x.variant == InstructionVariant.QueryResponse)
            return
                InstructionCodec.encode(
                    instructionQueryResponse(
                        InstructionCodec.asQueryResponse(x)
                    )
                );
        if (x.variant == InstructionVariant.TransferAsset)
            return
                InstructionCodec.encode(
                    instructionTransferAsset(
                        InstructionCodec.asTransferAsset(x)
                    )
                );
        if (x.variant == InstructionVariant.TransferReserveAsset)
            return
                InstructionCodec.encode(
                    instructionTransferReserveAsset(
                        InstructionCodec.asTransferReserveAsset(x)
                    )
                );
        if (x.variant == InstructionVariant.Transact)
            return
                InstructionCodec.encode(
                    instructionTransact(InstructionCodec.asTransact(x))
                );
        if (x.variant == InstructionVariant.HrmpNewChannelOpenRequest)
            return
                InstructionCodec.encode(
                    instructionHrmpNewChannelOpenRequest(
                        InstructionCodec.asHrmpNewChannelOpenRequest(x)
                    )
                );
        if (x.variant == InstructionVariant.HrmpChannelAccepted)
            return
                InstructionCodec.encode(
                    instructionHrmpChannelAccepted(
                        InstructionCodec.asHrmpChannelAccepted(x)
                    )
                );
        if (x.variant == InstructionVariant.HrmpChannelClosing)
            return
                InstructionCodec.encode(
                    instructionHrmpChannelClosing(
                        InstructionCodec.asHrmpChannelClosing(x)
                    )
                );
        if (x.variant == InstructionVariant.ClearOrigin) {
            InstructionCodec.asClearOrigin(x);
            return InstructionCodec.encode(instructionClearOrigin());
        }
        if (x.variant == InstructionVariant.DescendOrigin)
            return
                InstructionCodec.encode(
                    instructionDescendOrigin(
                        InstructionCodec.asDescendOrigin(x)
                    )
                );
        if (x.variant == InstructionVariant.ReportError)
            return
                InstructionCodec.encode(
                    instructionReportError(InstructionCodec.asReportError(x))
                );
        if (x.variant == InstructionVariant.DepositAsset)
            return
                InstructionCodec.encode(
                    instructionDepositAsset(InstructionCodec.asDepositAsset(x))
                );
        if (x.variant == InstructionVariant.DepositReserveAsset)
            return
                InstructionCodec.encode(
                    instructionDepositReserveAsset(
                        InstructionCodec.asDepositReserveAsset(x)
                    )
                );
        if (x.variant == InstructionVariant.ExchangeAsset)
            return
                InstructionCodec.encode(
                    instructionExchangeAsset(
                        InstructionCodec.asExchangeAsset(x)
                    )
                );
        if (x.variant == InstructionVariant.InitiateReserveWithdraw)
            return
                InstructionCodec.encode(
                    instructionInitiateReserveWithdraw(
                        InstructionCodec.asInitiateReserveWithdraw(x)
                    )
                );
        if (x.variant == InstructionVariant.InitiateTeleport)
            return
                InstructionCodec.encode(
                    instructionInitiateTeleport(
                        InstructionCodec.asInitiateTeleport(x)
                    )
                );
        if (x.variant == InstructionVariant.ReportHolding)
            return
                InstructionCodec.encode(
                    instructionReportHolding(
                        InstructionCodec.asReportHolding(x)
                    )
                );
        if (x.variant == InstructionVariant.BuyExecution)
            return
                InstructionCodec.encode(
                    instructionBuyExecution(InstructionCodec.asBuyExecution(x))
                );
        if (x.variant == InstructionVariant.RefundSurplus) {
            InstructionCodec.asRefundSurplus(x);
            return InstructionCodec.encode(instructionRefundSurplus());
        }
        if (x.variant == InstructionVariant.SetErrorHandler)
            return
                InstructionCodec.encode(
                    instructionSetErrorHandler(
                        InstructionCodec.asSetErrorHandler(x)
                    )
                );
        if (x.variant == InstructionVariant.SetAppendix)
            return
                InstructionCodec.encode(
                    instructionSetAppendix(InstructionCodec.asSetAppendix(x))
                );
        if (x.variant == InstructionVariant.ClearError) {
            InstructionCodec.asClearError(x);
            return InstructionCodec.encode(instructionClearError());
        }
        if (x.variant == InstructionVariant.ClaimAsset)
            return
                InstructionCodec.encode(
                    instructionClaimAsset(InstructionCodec.asClaimAsset(x))
                );
        if (x.variant == InstructionVariant.Trap)
            return
                InstructionCodec.encode(
                    instructionTrap(InstructionCodec.asTrap(x))
                );
        if (x.variant == InstructionVariant.SubscribeVersion)
            return
                InstructionCodec.encode(
                    instructionSubscribeVersion(
                        InstructionCodec.asSubscribeVersion(x)
                    )
                );
        if (x.variant == InstructionVariant.UnsubscribeVersion) {
            InstructionCodec.asUnsubscribeVersion(x);
            return InstructionCodec.encode(instructionUnsubscribeVersion());
        }
        if (x.variant == InstructionVariant.BurnAsset)
            return
                InstructionCodec.encode(
                    instructionBurnAsset(InstructionCodec.asBurnAsset(x))
                );
        if (x.variant == InstructionVariant.ExpectAsset)
            return
                InstructionCodec.encode(
                    instructionExpectAsset(InstructionCodec.asExpectAsset(x))
                );
        if (x.variant == InstructionVariant.ExpectOrigin)
            return
                InstructionCodec.encode(
                    instructionExpectOrigin(InstructionCodec.asExpectOrigin(x))
                );
        if (x.variant == InstructionVariant.ExpectError)
            return
                InstructionCodec.encode(
                    instructionExpectError(InstructionCodec.asExpectError(x))
                );
        if (x.variant == InstructionVariant.ExpectTransactStatus)
            return
                InstructionCodec.encode(
                    instructionExpectTransactStatus(
                        InstructionCodec.asExpectTransactStatus(x)
                    )
                );
        if (x.variant == InstructionVariant.QueryPallet)
            return
                InstructionCodec.encode(
                    instructionQueryPallet(InstructionCodec.asQueryPallet(x))
                );
        if (x.variant == InstructionVariant.ExpectPallet)
            return
                InstructionCodec.encode(
                    instructionExpectPallet(InstructionCodec.asExpectPallet(x))
                );
        if (x.variant == InstructionVariant.ReportTransactStatus)
            return
                InstructionCodec.encode(
                    instructionReportTransactStatus(
                        InstructionCodec.asReportTransactStatus(x)
                    )
                );
        if (x.variant == InstructionVariant.ClearTransactStatus) {
            InstructionCodec.asClearTransactStatus(x);
            return InstructionCodec.encode(instructionClearTransactStatus());
        }
        if (x.variant == InstructionVariant.UniversalOrigin)
            return
                InstructionCodec.encode(
                    instructionUniversalOrigin(
                        InstructionCodec.asUniversalOrigin(x)
                    )
                );
        if (x.variant == InstructionVariant.ExportMessage)
            return
                InstructionCodec.encode(
                    instructionExportMessage(
                        InstructionCodec.asExportMessage(x)
                    )
                );
        if (x.variant == InstructionVariant.LockAsset)
            return
                InstructionCodec.encode(
                    instructionLockAsset(InstructionCodec.asLockAsset(x))
                );
        if (x.variant == InstructionVariant.UnlockAsset)
            return
                InstructionCodec.encode(
                    instructionUnlockAsset(InstructionCodec.asUnlockAsset(x))
                );
        if (x.variant == InstructionVariant.NoteUnlockable)
            return
                InstructionCodec.encode(
                    instructionNoteUnlockable(
                        InstructionCodec.asNoteUnlockable(x)
                    )
                );
        if (x.variant == InstructionVariant.RequestUnlock)
            return
                InstructionCodec.encode(
                    instructionRequestUnlock(
                        InstructionCodec.asRequestUnlock(x)
                    )
                );
        if (x.variant == InstructionVariant.SetFeesMode)
            return
                InstructionCodec.encode(
                    instructionSetFeesMode(InstructionCodec.asSetFeesMode(x))
                );
        if (x.variant == InstructionVariant.SetTopic)
            return
                InstructionCodec.encode(
                    instructionSetTopic(InstructionCodec.asSetTopic(x))
                );
        if (x.variant == InstructionVariant.ClearTopic) {
            InstructionCodec.asClearTopic(x);
            return InstructionCodec.encode(instructionClearTopic());
        }
        if (x.variant == InstructionVariant.AliasOrigin)
            return
                InstructionCodec.encode(
                    instructionAliasOrigin(InstructionCodec.asAliasOrigin(x))
                );
        if (x.variant == InstructionVariant.UnpaidExecution)
            return
                InstructionCodec.encode(
                    instructionUnpaidExecution(
                        InstructionCodec.asUnpaidExecution(x)
                    )
                );
        if (x.variant == InstructionVariant.PayFees)
            return
                InstructionCodec.encode(
                    instructionPayFees(InstructionCodec.asPayFees(x))
                );
        if (x.variant == InstructionVariant.InitiateTransfer)
            return
                InstructionCodec.encode(
                    instructionInitiateTransfer(
                        InstructionCodec.asInitiateTransfer(x)
                    )
                );
        if (x.variant == InstructionVariant.ExecuteWithOrigin)
            return
                InstructionCodec.encode(
                    instructionExecuteWithOrigin(
                        InstructionCodec.asExecuteWithOrigin(x)
                    )
                );
        if (x.variant == InstructionVariant.SetHints)
            return
                InstructionCodec.encode(
                    instructionSetHints(InstructionCodec.asSetHints(x))
                );
        revert("unhandled variant");
    }
}

/// @dev Rebuilds a decoded `Junction` with the constructor of its variant, from its `as*` helper.
contract JunctionRebuilder {
    function junction(bytes memory data) external pure returns (bytes memory) {
        (Junction memory x, ) = JunctionCodec.decode(data);
        return _junction(x);
    }

    // solhint-disable-next-line function-max-lines, code-complexity
    function _junction(Junction memory x) private pure returns (bytes memory) {
        if (x.variant == JunctionVariant.Parachain)
            return
                JunctionCodec.encode(
                    junctionParachain(JunctionCodec.asParachain(x))
                );
        if (x.variant == JunctionVariant.AccountId32)
            return
                JunctionCodec.encode(
                    junctionAccountId32(JunctionCodec.asAccountId32(x))
                );
        if (x.variant == JunctionVariant.AccountIndex64)
            return
                JunctionCodec.encode(
                    junctionAccountIndex64(JunctionCodec.asAccountIndex64(x))
                );
        if (x.variant == JunctionVariant.AccountKey20)
            return
                JunctionCodec.encode(
                    junctionAccountKey20(JunctionCodec.asAccountKey20(x))
                );
        if (x.variant == JunctionVariant.PalletInstance)
            return
                JunctionCodec.encode(
                    junctionPalletInstance(JunctionCodec.asPalletInstance(x))
                );
        if (x.variant == JunctionVariant.GeneralIndex)
            return
                JunctionCodec.encode(
                    junctionGeneralIndex(JunctionCodec.asGeneralIndex(x))
                );
        if (x.variant == JunctionVariant.GeneralKey)
            return
                JunctionCodec.encode(
                    junctionGeneralKey(JunctionCodec.asGeneralKey(x))
                );
        if (x.variant == JunctionVariant.OnlyChild) {
            JunctionCodec.asOnlyChild(x);
            return JunctionCodec.encode(junctionOnlyChild());
        }
        if (x.variant == JunctionVariant.Plurality)
            return
                JunctionCodec.encode(
                    junctionPlurality(JunctionCodec.asPlurality(x))
                );
        if (x.variant == JunctionVariant.GlobalConsensus)
            return
                JunctionCodec.encode(
                    junctionGlobalConsensus(JunctionCodec.asGlobalConsensus(x))
                );
        revert("unhandled variant");
    }
}

/// @dev Rebuilds a decoded `NetworkId` with the constructor of its variant, from its `as*` helper.
contract NetworkIdRebuilder {
    function networkId(bytes memory data) external pure returns (bytes memory) {
        (NetworkId memory x, ) = NetworkIdCodec.decode(data);
        return _networkId(x);
    }

    // solhint-disable-next-line function-max-lines, code-complexity
    function _networkId(
        NetworkId memory x
    ) private pure returns (bytes memory) {
        if (x.variant == NetworkIdVariant.ByGenesis)
            return
                NetworkIdCodec.encode(
                    networkIdByGenesis(NetworkIdCodec.asByGenesis(x))
                );
        if (x.variant == NetworkIdVariant.ByFork)
            return
                NetworkIdCodec.encode(
                    networkIdByFork(NetworkIdCodec.asFork(x))
                );
        if (x.variant == NetworkIdVariant.Polkadot) {
            NetworkIdCodec.asPolkadot(x);
            return NetworkIdCodec.encode(networkIdPolkadot());
        }
        if (x.variant == NetworkIdVariant.Kusama) {
            NetworkIdCodec.asKusama(x);
            return NetworkIdCodec.encode(networkIdKusama());
        }
        if (x.variant == NetworkIdVariant.Ethereum)
            return
                NetworkIdCodec.encode(
                    networkIdEthereum(NetworkIdCodec.asEthereum(x))
                );
        if (x.variant == NetworkIdVariant.BitcoinCore) {
            NetworkIdCodec.asBitcoinCore(x);
            return NetworkIdCodec.encode(networkIdBitcoinCore());
        }
        if (x.variant == NetworkIdVariant.BitcoinCash) {
            NetworkIdCodec.asBitcoinCash(x);
            return NetworkIdCodec.encode(networkIdBitcoinCash());
        }
        if (x.variant == NetworkIdVariant.PolkadotBulletin) {
            NetworkIdCodec.asPolkadotBulletin(x);
            return NetworkIdCodec.encode(networkIdPolkadotBulletin());
        }
        revert("unhandled variant");
    }
}

/// @dev Rebuilds a decoded `Response` with the constructor of its variant, from its `as*` helper.
contract ResponseRebuilder {
    function response(bytes memory data) external pure returns (bytes memory) {
        (Response memory x, ) = ResponseCodec.decode(data);
        return _response(x);
    }

    // solhint-disable-next-line function-max-lines, code-complexity
    function _response(Response memory x) private pure returns (bytes memory) {
        if (x.variant == ResponseVariant.Null) {
            ResponseCodec.asNull(x);
            return ResponseCodec.encode(responseNull());
        }
        if (x.variant == ResponseVariant.Assets)
            return
                ResponseCodec.encode(responseAssets(ResponseCodec.asAssets(x)));
        if (x.variant == ResponseVariant.ExecutionResult)
            return
                ResponseCodec.encode(
                    responseExecutionResult(ResponseCodec.asExecutionResult(x))
                );
        if (x.variant == ResponseVariant.Version)
            return
                ResponseCodec.encode(
                    responseVersion(ResponseCodec.asVersion(x))
                );
        if (x.variant == ResponseVariant.PalletsInfo)
            return
                ResponseCodec.encode(
                    responsePalletsInfo(ResponseCodec.asPalletsInfo(x))
                );
        if (x.variant == ResponseVariant.DispatchResult)
            return
                ResponseCodec.encode(
                    responseDispatchResult(ResponseCodec.asDispatchResult(x))
                );
        revert("unhandled variant");
    }
}

contract DifferentialConstructorsTest is Test {
    string private constant FIXTURES = "test/fixtures/xcm_random.json";

    InstructionRebuilder private instructionRebuilder;
    JunctionRebuilder private junctionRebuilder;
    NetworkIdRebuilder private networkIdRebuilder;
    ResponseRebuilder private responseRebuilder;

    function setUp() public {
        instructionRebuilder = new InstructionRebuilder();
        junctionRebuilder = new JunctionRebuilder();
        networkIdRebuilder = new NetworkIdRebuilder();
        responseRebuilder = new ResponseRebuilder();
    }

    function testInstructionConstructorsMatchReference() public view {
        _checkSection(".instructions", instructionRebuilder.instruction);
    }

    function testJunctionConstructorsMatchReference() public view {
        _checkSection(".junctions", junctionRebuilder.junction);
    }

    function testNetworkIdConstructorsMatchReference() public view {
        _checkSection(".networkIds", networkIdRebuilder.networkId);
    }

    function testResponseConstructorsMatchReference() public view {
        _checkSection(".responses", responseRebuilder.response);
    }

    function _checkSection(
        string memory section,
        function(bytes memory) external pure returns (bytes memory) rebuild
    ) private view {
        string memory json = vm.readFile(FIXTURES);
        bytes[] memory encoded = vm.parseJsonBytesArray(
            json,
            string.concat(section, ".encoded")
        );
        assertGt(encoded.length, 0, "no cases");
        string memory seed = vm.parseJsonString(json, ".seed");
        for (uint256 i = 0; i < encoded.length; ++i) {
            assertEq(
                rebuild(encoded[i]),
                encoded[i],
                string.concat(
                    "seed ",
                    seed,
                    " ",
                    section,
                    " case ",
                    vm.toString(i)
                )
            );
        }
    }
}
