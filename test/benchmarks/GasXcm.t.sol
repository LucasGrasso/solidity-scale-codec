// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Gas benchmarks for the XCM v5 codecs not covered by Gas.t.sol.
// Run with `npx hardhat test solidity test/benchmarks/GasXcm.t.sol`.
// Compiles against both the handwritten (main) and generated codecs, so it only uses the shared API.
// Each test logs the gas of exactly one operation; inputs are built before `start`.

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {
    Junction,
    JunctionVariant,
    parachain,
    accountId32,
    accountKey20,
    palletInstance,
    generalIndex,
    generalKey,
    globalConsensus as gcJunction,
    ParachainParams,
    AccountId32Params,
    AccountKey20Params,
    PalletInstanceParams,
    GeneralIndexParams,
    GeneralKeyParams,
    GlobalConsensusParams
} from "../../src/Xcm/v5/Junction/Junction.sol";
import {JunctionCodec} from "../../src/Xcm/v5/Junction/JunctionCodec.sol";
import {
    Junctions,
    fromJunctionArr
} from "../../src/Xcm/v5/Junctions/Junctions.sol";
import {JunctionsCodec} from "../../src/Xcm/v5/Junctions/JunctionsCodec.sol";
import {Location} from "../../src/Xcm/v5/Location/Location.sol";
import {LocationCodec} from "../../src/Xcm/v5/Location/LocationCodec.sol";
import {
    NetworkId,
    byGenesis,
    ethereum,
    ByGenesisParams,
    EthereumParams
} from "../../src/Xcm/v5/NetworkId/NetworkId.sol";
import {NetworkIdCodec} from "../../src/Xcm/v5/NetworkId/NetworkIdCodec.sol";
import {Asset} from "../../src/Xcm/v5/Asset/Asset.sol";
import {AssetId} from "../../src/Xcm/v5/AssetId/AssetId.sol";
import {AssetCodec} from "../../src/Xcm/v5/Asset/AssetCodec.sol";
import {Assets} from "../../src/Xcm/v5/Assets/Assets.sol";
import {
    Fungibility,
    fungible,
    FungibleParams
} from "../../src/Xcm/v5/Fungibility/Fungibility.sol";
import {
    WildAsset,
    allCounted,
    AllCountedParams
} from "../../src/Xcm/v5/WildAsset/WildAsset.sol";
import {WildAssetCodec} from "../../src/Xcm/v5/WildAsset/WildAssetCodec.sol";
import {
    AssetFilter,
    definite,
    wild,
    DefiniteParams,
    WildParams
} from "../../src/Xcm/v5/AssetFilter/AssetFilter.sol";
import {AssetFilterCodec} from "../../src/Xcm/v5/AssetFilter/AssetFilterCodec.sol";
import {
    AssetTransferFilter,
    teleport,
    TeleportParams
} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilter.sol";
import {AssetTransferFilterCodec} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilterCodec.sol";
import {Weight} from "../../src/Xcm/v5/Weight/Weight.sol";
import {
    WeightLimit,
    unlimited
} from "../../src/Xcm/v5/WeightLimit/WeightLimit.sol";
import {QueryId} from "../../src/Xcm/v5/Types/QueryId.sol";
import {QueryResponseInfo} from "../../src/Xcm/v5/QueryResponseInfo/QueryResponseInfo.sol";
import {QueryResponseInfoCodec} from "../../src/Xcm/v5/QueryResponseInfo/QueryResponseInfoCodec.sol";
import {
    XcmError,
    trap,
    TrapErrorParams
} from "../../src/Xcm/v5/XcmError/XcmError.sol";
import {XcmErrorCodec} from "../../src/Xcm/v5/XcmError/XcmErrorCodec.sol";
import {
    Hint,
    assetClaimer,
    AssetClaimerParams
} from "../../src/Xcm/v5/Hint/Hint.sol";
import {HintCodec} from "../../src/Xcm/v5/Hint/HintCodec.sol";
import {
    Response,
    executionResult,
    assets as assetsResponse,
    ExecutionResultParams,
    AssetsParams
} from "../../src/Xcm/v5/Response/Response.sol";
import {PalletInfo} from "../../src/Xcm/v5/PalletInfo/PalletInfo.sol";
import {
    palletsInfo,
    PalletsInfoParams
} from "../../src/Xcm/v5/Response/Response.sol";
import {ResponseCodec} from "../../src/Xcm/v5/Response/ResponseCodec.sol";
import {
    Instruction,
    withdrawAsset,
    buyExecution,
    depositAsset,
    depositReserveAsset,
    transferReserveAsset,
    queryResponse,
    setTopic,
    initiateTransfer,
    WithdrawAssetParams,
    BuyExecutionParams,
    DepositAssetParams,
    DepositReserveAssetParams,
    TransferReserveAssetParams,
    QueryResponseParams,
    SetTopicParams,
    InitiateTransferParams
} from "../../src/Xcm/v5/Instruction/Instruction.sol";
import {InstructionCodec} from "../../src/Xcm/v5/Instruction/InstructionCodec.sol";
import {Xcm, fromInstructions} from "../../src/Xcm/v5/Xcm/Xcm.sol";
import {XcmCodec} from "../../src/Xcm/v5/Xcm/XcmCodec.sol";

contract GasXcmBenchmark is Test {
    function _log(string memory name, uint256 start) private view {
        uint256 used = start - gasleft();
        console.log("GAS %s %d", name, used);
    }

    // ===== Fixtures =====

    function _acct() private pure returns (Junction memory) {
        return
            accountId32(
                AccountId32Params({
                    hasNetwork: false,
                    network: ethereum(EthereumParams({chainId: 1})),
                    id: bytes32(uint256(0xabc))
                })
            );
    }

    function _key20() private pure returns (Junction memory) {
        return
            accountKey20(
                AccountKey20Params({
                    hasNetwork: true,
                    network: ethereum(EthereumParams({chainId: 1})),
                    key: address(0xbeef)
                })
            );
    }

    /// parents 1, interior X4(Parachain(1000), PalletInstance(50), GeneralIndex(1984), AccountId32)
    function _location4() private pure returns (Location memory) {
        Junction[] memory js = new Junction[](4);
        js[0] = parachain(ParachainParams({parachainId: 1000}));
        js[1] = palletInstance(PalletInstanceParams({instance: 50}));
        js[2] = generalIndex(GeneralIndexParams({index: 1984}));
        js[3] = _acct();
        return Location({parents: 1, interior: fromJunctionArr(js)});
    }

    function _beneficiary() private pure returns (Location memory) {
        Junction[] memory js = new Junction[](1);
        js[0] = _acct();
        return Location({parents: 0, interior: fromJunctionArr(js)});
    }

    function _usdtId() private pure returns (AssetId memory) {
        Junction[] memory js = new Junction[](3);
        js[0] = parachain(ParachainParams({parachainId: 1000}));
        js[1] = palletInstance(PalletInstanceParams({instance: 50}));
        js[2] = generalIndex(GeneralIndexParams({index: 1984}));
        return
            AssetId({
                location: Location({parents: 1, interior: fromJunctionArr(js)})
            });
    }

    function _asset(uint128 amount) private pure returns (Asset memory) {
        return
            Asset({
                id: _usdtId(),
                fungibility: fungible(FungibleParams({amount: amount}))
            });
    }

    function _assets1() private pure returns (Assets memory a) {
        a.items = new Asset[](1);
        a.items[0] = _asset(1_000_000_000_000);
    }

    function _definite() private pure returns (AssetFilter memory) {
        return definite(DefiniteParams({assets: _assets1()}));
    }

    function _wild() private pure returns (AssetFilter memory) {
        return
            wild(
                WildParams({
                    wildAsset: allCounted(AllCountedParams({count: 1}))
                })
            );
    }

    function _inner(uint256 n) private pure returns (bytes memory) {
        Instruction[] memory ins = new Instruction[](n);
        ins[0] = buyExecution(
            BuyExecutionParams({
                fees: _asset(1_000_000_000),
                weightLimit: unlimited()
            })
        );
        for (uint256 i = 1; i < n; ++i) {
            ins[i] = depositAsset(
                DepositAssetParams({
                    assets: _wild(),
                    beneficiary: _beneficiary()
                })
            );
        }
        return XcmCodec.encode(fromInstructions(ins));
    }

    function _depositReserve(
        uint256 innerCount
    ) private pure returns (Instruction memory) {
        return
            depositReserveAsset(
                DepositReserveAssetParams({
                    assets: _wild(),
                    dest: _location4(),
                    xcm: _inner(innerCount)
                })
            );
    }

    function _queryResponse() private pure returns (Instruction memory) {
        Response memory r = executionResult(
            ExecutionResultParams({
                hasError: true,
                index: 3,
                err: trap(TrapErrorParams({code: 7}))
            })
        );
        return
            queryResponse(
                QueryResponseParams({
                    queryId: QueryId.wrap(42),
                    response: r,
                    maxWeight: Weight({refTime: 1e9, proofSize: 65536}),
                    hasQuerier: true,
                    querier: _location4()
                })
            );
    }

    function _initiateTransfer() private pure returns (Instruction memory) {
        AssetTransferFilter[] memory fs = new AssetTransferFilter[](1);
        fs[0] = teleport(TeleportParams({assetFilter: _wild()}));
        return
            initiateTransfer(
                InitiateTransferParams({
                    destination: _location4(),
                    hasRemoteFees: true,
                    remoteFees: teleport(
                        TeleportParams({assetFilter: _definite()})
                    ),
                    preserveOrigin: false,
                    assets: fs,
                    remoteXcm: _inner(2)
                })
            );
    }

    /// A typical reserve transfer program: WithdrawAsset, BuyExecution, DepositReserveAsset(nested 2), SetTopic.
    function _program() private pure returns (Xcm memory) {
        Instruction[] memory ins = new Instruction[](4);
        ins[0] = withdrawAsset(WithdrawAssetParams({assets: _assets1()}));
        ins[1] = buyExecution(
            BuyExecutionParams({
                fees: _asset(1_000_000_000),
                weightLimit: unlimited()
            })
        );
        ins[2] = _depositReserve(2);
        ins[3] = setTopic(SetTopicParams({topic: bytes32(uint256(1))}));
        return fromInstructions(ins);
    }

    // ===== Junction =====

    function testGas_JunctionCtorAccountId32() public view {
        AccountId32Params memory p = AccountId32Params({
            hasNetwork: false,
            network: ethereum(EthereumParams({chainId: 1})),
            id: bytes32(uint256(1))
        });
        uint256 start = gasleft();
        accountId32(p);
        _log("Junction.ctor/accountId32", start);
    }

    function testGas_JunctionCtorKey20Net() public view {
        AccountKey20Params memory p = AccountKey20Params({
            hasNetwork: true,
            network: ethereum(EthereumParams({chainId: 1})),
            key: address(1)
        });
        uint256 start = gasleft();
        accountKey20(p);
        _log("Junction.ctor/accountKey20+net", start);
    }

    function testGas_JunctionCtorParachain() public view {
        ParachainParams memory p = ParachainParams({parachainId: 2004});
        uint256 start = gasleft();
        parachain(p);
        _log("Junction.ctor/parachain", start);
    }

    function testGas_JunctionEncode() public view {
        Junction memory j = _acct();
        uint256 start = gasleft();
        JunctionCodec.encode(j);
        _log("Junction.encode/accountId32", start);
    }

    function testGas_JunctionSize() public view {
        bytes memory data = JunctionCodec.encode(_key20());
        uint256 start = gasleft();
        JunctionCodec.encodedSizeAt(data, 0);
        _log("Junction.size/accountKey20+net", start);
    }

    function testGas_JunctionDecodeAcct() public view {
        bytes memory data = JunctionCodec.encode(_acct());
        uint256 start = gasleft();
        JunctionCodec.decode(data);
        _log("Junction.decode/accountId32", start);
    }

    function testGas_JunctionDecodeParachain() public view {
        bytes memory data = JunctionCodec.encode(
            parachain(ParachainParams({parachainId: 2004}))
        );
        uint256 start = gasleft();
        JunctionCodec.decode(data);
        _log("Junction.decode/parachain", start);
    }

    function testGas_JunctionAsAccountId32() public view {
        Junction memory j = _acct();
        uint256 start = gasleft();
        JunctionCodec.asAccountId32(j);
        _log("Junction.asAccountId32", start);
    }

    function testGas_JunctionAsKey20() public view {
        Junction memory j = _key20();
        uint256 start = gasleft();
        JunctionCodec.asAccountKey20(j);
        _log("Junction.asAccountKey20+net", start);
    }

    function testGas_JunctionAsParachain() public view {
        Junction memory j = parachain(ParachainParams({parachainId: 2004}));
        uint256 start = gasleft();
        JunctionCodec.asParachain(j);
        _log("Junction.asParachain", start);
    }

    // ===== Location =====

    function testGas_LocationEncode() public view {
        Location memory l = _location4();
        uint256 start = gasleft();
        LocationCodec.encode(l);
        _log("Location.encode/x4", start);
    }

    function testGas_LocationSize() public view {
        bytes memory data = LocationCodec.encode(_location4());
        uint256 start = gasleft();
        LocationCodec.encodedSizeAt(data, 0);
        _log("Location.size/x4", start);
    }

    function testGas_LocationDecode() public view {
        bytes memory data = LocationCodec.encode(_location4());
        uint256 start = gasleft();
        LocationCodec.decode(data);
        _log("Location.decode/x4", start);
    }

    function testGas_LocationBuild() public view {
        uint256 start = gasleft();
        _location4();
        _log("Location.build/x4", start);
    }

    // ===== NetworkId =====

    function testGas_NetworkIdDecodeByGenesis() public view {
        bytes memory data = NetworkIdCodec.encode(
            byGenesis(ByGenesisParams({genesisHash: bytes32(uint256(5))}))
        );
        uint256 start = gasleft();
        NetworkIdCodec.decode(data);
        _log("NetworkId.decode/byGenesis", start);
    }

    function testGas_NetworkIdSizeEthereum() public view {
        bytes memory data = NetworkIdCodec.encode(
            ethereum(EthereumParams({chainId: 1}))
        );
        uint256 start = gasleft();
        NetworkIdCodec.encodedSizeAt(data, 0);
        _log("NetworkId.size/ethereum", start);
    }

    // ===== Asset =====

    function testGas_AssetDecode() public view {
        bytes memory data = AssetCodec.encode(_asset(1e12));
        uint256 start = gasleft();
        AssetCodec.decode(data);
        _log("Asset.decode/usdt", start);
    }

    function testGas_AssetSize() public view {
        bytes memory data = AssetCodec.encode(_asset(1e12));
        uint256 start = gasleft();
        AssetCodec.encodedSizeAt(data, 0);
        _log("Asset.size/usdt", start);
    }

    // ===== Filters =====

    function testGas_WildAssetDecode() public view {
        bytes memory data = WildAssetCodec.encode(
            allCounted(AllCountedParams({count: 1}))
        );
        uint256 start = gasleft();
        WildAssetCodec.decode(data);
        _log("WildAsset.decode/allCounted", start);
    }

    function testGas_AssetFilterDecodeDefinite() public view {
        bytes memory data = AssetFilterCodec.encode(_definite());
        uint256 start = gasleft();
        AssetFilterCodec.decode(data);
        _log("AssetFilter.decode/definite1", start);
    }

    function testGas_AssetFilterAsDefinite() public view {
        AssetFilter memory f = _definite();
        uint256 start = gasleft();
        AssetFilterCodec.asDefinite(f);
        _log("AssetFilter.asDefinite/1", start);
    }

    function testGas_AssetFilterCtorDefinite() public view {
        DefiniteParams memory p = DefiniteParams({assets: _assets1()});
        uint256 start = gasleft();
        definite(p);
        _log("AssetFilter.ctor/definite1", start);
    }

    function testGas_AssetTransferFilterDecode() public view {
        bytes memory data = AssetTransferFilterCodec.encode(
            teleport(TeleportParams({assetFilter: _definite()}))
        );
        uint256 start = gasleft();
        AssetTransferFilterCodec.decode(data);
        _log("AssetTransferFilter.decode/teleportDefinite1", start);
    }

    // ===== QueryResponseInfo / XcmError / Hint / Response =====

    function testGas_QueryResponseInfoEncode() public view {
        QueryResponseInfo memory q = QueryResponseInfo({
            destination: _location4(),
            queryId: QueryId.wrap(42),
            maxWeight: Weight({refTime: 1e9, proofSize: 65536})
        });
        uint256 start = gasleft();
        QueryResponseInfoCodec.encode(q);
        _log("QueryResponseInfo.encode", start);
    }

    function testGas_QueryResponseInfoDecode() public view {
        bytes memory data = QueryResponseInfoCodec.encode(
            QueryResponseInfo({
                destination: _location4(),
                queryId: QueryId.wrap(42),
                maxWeight: Weight({refTime: 1e9, proofSize: 65536})
            })
        );
        uint256 start = gasleft();
        QueryResponseInfoCodec.decode(data);
        _log("QueryResponseInfo.decode", start);
    }

    function testGas_XcmErrorDecodeTrap() public view {
        bytes memory data = XcmErrorCodec.encode(
            trap(TrapErrorParams({code: 7}))
        );
        uint256 start = gasleft();
        XcmErrorCodec.decode(data);
        _log("XcmError.decode/trap", start);
    }

    function testGas_HintDecode() public view {
        bytes memory data = HintCodec.encode(
            assetClaimer(AssetClaimerParams({location: _location4()}))
        );
        uint256 start = gasleft();
        HintCodec.decode(data);
        _log("Hint.decode/assetClaimer", start);
    }

    function testGas_ResponseDecodeExecResult() public view {
        bytes memory data = ResponseCodec.encode(
            executionResult(
                ExecutionResultParams({
                    hasError: true,
                    index: 3,
                    err: trap(TrapErrorParams({code: 7}))
                })
            )
        );
        uint256 start = gasleft();
        ResponseCodec.decode(data);
        _log("Response.decode/executionResult", start);
    }

    function testGas_ResponseAsExecResult() public view {
        Response memory r = executionResult(
            ExecutionResultParams({
                hasError: true,
                index: 3,
                err: trap(TrapErrorParams({code: 7}))
            })
        );
        uint256 start = gasleft();
        ResponseCodec.asExecutionResult(r);
        _log("Response.asExecutionResult", start);
    }

    function testGas_ResponseDecodeAssets() public view {
        bytes memory data = ResponseCodec.encode(
            assetsResponse(AssetsParams({assets: _assets1()}))
        );
        uint256 start = gasleft();
        ResponseCodec.decode(data);
        _log("Response.decode/assets1", start);
    }

    function testGas_ResponseAsAssets() public view {
        Response memory r = assetsResponse(AssetsParams({assets: _assets1()}));
        uint256 start = gasleft();
        ResponseCodec.asAssets(r);
        _log("Response.asAssets/1", start);
    }

    function _pallets(uint256 n) private pure returns (Response memory) {
        PalletInfo[] memory ps = new PalletInfo[](n);
        for (uint256 i = 0; i < n; ++i) {
            ps[i] = PalletInfo({
                index: uint32(i),
                name: "PolkadotXcm",
                moduleName: "pallet_xcm",
                major: 1,
                minor: 2,
                patch: 3
            });
        }
        return palletsInfo(PalletsInfoParams({pallets: ps}));
    }

    function testGas_ResponseSizePallets8() public view {
        bytes memory data = ResponseCodec.encode(_pallets(8));
        uint256 start = gasleft();
        ResponseCodec.encodedSizeAt(data, 0);
        _log("Response.size/palletsInfo8", start);
    }

    function testGas_ResponseDecodePallets8() public view {
        bytes memory data = ResponseCodec.encode(_pallets(8));
        uint256 start = gasleft();
        ResponseCodec.decode(data);
        _log("Response.decode/palletsInfo8", start);
    }

    // ===== Instruction =====

    function testGas_InstrCtorBuyExecution() public view {
        BuyExecutionParams memory p = BuyExecutionParams({
            fees: _asset(1e9),
            weightLimit: unlimited()
        });
        uint256 start = gasleft();
        buyExecution(p);
        _log("Instruction.ctor/buyExecution", start);
    }

    function testGas_InstrCtorDepositReserve() public view {
        DepositReserveAssetParams memory p = DepositReserveAssetParams({
            assets: _wild(),
            dest: _location4(),
            xcm: _inner(2)
        });
        uint256 start = gasleft();
        depositReserveAsset(p);
        _log("Instruction.ctor/depositReserveAsset+xcm2", start);
    }

    function testGas_InstrCtorQueryResponse() public view {
        Response memory r = executionResult(
            ExecutionResultParams({
                hasError: true,
                index: 3,
                err: trap(TrapErrorParams({code: 7}))
            })
        );
        QueryResponseParams memory p = QueryResponseParams({
            queryId: QueryId.wrap(42),
            response: r,
            maxWeight: Weight({refTime: 1e9, proofSize: 65536}),
            hasQuerier: true,
            querier: _location4()
        });
        uint256 start = gasleft();
        queryResponse(p);
        _log("Instruction.ctor/queryResponse", start);
    }

    function testGas_InstrEncodeDepositReserve() public view {
        Instruction memory ins = _depositReserve(2);
        uint256 start = gasleft();
        InstructionCodec.encode(ins);
        _log("Instruction.encode/depositReserveAsset+xcm2", start);
    }

    function testGas_InstrSizeDepositReserve() public view {
        bytes memory data = InstructionCodec.encode(_depositReserve(2));
        uint256 start = gasleft();
        InstructionCodec.encodedSizeAt(data, 0);
        _log("Instruction.size/depositReserveAsset+xcm2", start);
    }

    function testGas_InstrDecodeDepositReserve() public view {
        bytes memory data = InstructionCodec.encode(_depositReserve(2));
        uint256 start = gasleft();
        InstructionCodec.decode(data);
        _log("Instruction.decode/depositReserveAsset+xcm2", start);
    }

    function testGas_InstrDecodeDepositReserve10() public view {
        bytes memory data = InstructionCodec.encode(_depositReserve(10));
        uint256 start = gasleft();
        InstructionCodec.decode(data);
        _log("Instruction.decode/depositReserveAsset+xcm10", start);
    }

    function testGas_InstrAsDepositReserve() public view {
        Instruction memory ins = _depositReserve(2);
        uint256 start = gasleft();
        InstructionCodec.asDepositReserveAsset(ins);
        _log("Instruction.asDepositReserveAsset+xcm2", start);
    }

    function testGas_InstrDecodeQueryResponse() public view {
        bytes memory data = InstructionCodec.encode(_queryResponse());
        uint256 start = gasleft();
        InstructionCodec.decode(data);
        _log("Instruction.decode/queryResponse", start);
    }

    function testGas_InstrAsQueryResponse() public view {
        Instruction memory ins = _queryResponse();
        uint256 start = gasleft();
        InstructionCodec.asQueryResponse(ins);
        _log("Instruction.asQueryResponse", start);
    }

    function testGas_InstrDecodeBuyExecution() public view {
        bytes memory data = InstructionCodec.encode(
            buyExecution(
                BuyExecutionParams({
                    fees: _asset(1e9),
                    weightLimit: unlimited()
                })
            )
        );
        uint256 start = gasleft();
        InstructionCodec.decode(data);
        _log("Instruction.decode/buyExecution", start);
    }

    function testGas_InstrAsBuyExecution() public view {
        Instruction memory ins = buyExecution(
            BuyExecutionParams({fees: _asset(1e9), weightLimit: unlimited()})
        );
        uint256 start = gasleft();
        InstructionCodec.asBuyExecution(ins);
        _log("Instruction.asBuyExecution", start);
    }

    function testGas_InstrDecodeInitiateTransfer() public view {
        bytes memory data = InstructionCodec.encode(_initiateTransfer());
        uint256 start = gasleft();
        InstructionCodec.decode(data);
        _log("Instruction.decode/initiateTransfer", start);
    }

    function testGas_InstrAsInitiateTransfer() public view {
        Instruction memory ins = _initiateTransfer();
        uint256 start = gasleft();
        InstructionCodec.asInitiateTransfer(ins);
        _log("Instruction.asInitiateTransfer", start);
    }

    function testGas_InstrAsTransferReserve() public view {
        Instruction memory ins = transferReserveAsset(
            TransferReserveAssetParams({
                assets: _assets1(),
                dest: _location4(),
                xcm: _inner(2)
            })
        );
        uint256 start = gasleft();
        InstructionCodec.asTransferReserveAsset(ins);
        _log("Instruction.asTransferReserveAsset+xcm2", start);
    }

    // ===== Xcm program =====

    function testGas_XcmEncodeProgram() public view {
        Xcm memory x = _program();
        uint256 start = gasleft();
        XcmCodec.encode(x);
        _log("Xcm.encode/reserveTransfer", start);
    }

    function testGas_XcmSizeProgram() public view {
        bytes memory data = XcmCodec.encode(_program());
        uint256 start = gasleft();
        XcmCodec.encodedSizeAt(data, 0);
        _log("Xcm.size/reserveTransfer", start);
    }

    function testGas_XcmDecodeProgram() public view {
        bytes memory data = XcmCodec.encode(_program());
        uint256 start = gasleft();
        XcmCodec.decode(data);
        _log("Xcm.decode/reserveTransfer", start);
    }

    function testGas_XcmBuildProgram() public view {
        uint256 start = gasleft();
        _program();
        _log("Xcm.build/reserveTransfer", start);
    }
}
