// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Differential tests of the enums nested in instructions, against `polkadot-sdk`.
// The fixtures hold random values encoded by `rust-encoder/src/random.rs`, 12 per variant. For each:
//   - decoding and re-encoding must reproduce the reference bytes,
//   - every field returned by the `as*` helpers must match the reference field with the same name,
//     compared through its standalone SCALE encoding, wrapped as `Vec<u8>`, and
//   - building the value again with its constructor must give the reference bytes, and
//   - the `as*` helper must reject the payload with one more byte at its end.
// The payloads of these enums are opaque bytes elsewhere, so only these tests check their fields.

import {Test} from "forge-std/Test.sol";
import {Bytes} from "../../src/Scale/Bytes/Bytes.sol";
import {U32} from "../../src/Scale/Unsigned/U32.sol";
import {U64} from "../../src/Scale/Unsigned/U64.sol";
import {U128} from "../../src/Scale/Unsigned/U128.sol";
import {
    XcmError,
    XcmErrorVariant,
    TrapErrorParams,
    UnitParams,
    WeightLimitReachedParams,
    trap as xcmErrorTrap,
    unit as xcmErrorUnit,
    weightLimitReached as xcmErrorWeightLimitReached
} from "../../src/Xcm/v5/XcmError/XcmError.sol";
import {
    AssetInstance,
    AssetInstanceVariant,
    Array16Params,
    Array32Params,
    Array4Params,
    Array8Params,
    IndexParams,
    array16 as assetInstanceArray16,
    array32 as assetInstanceArray32,
    array4 as assetInstanceArray4,
    array8 as assetInstanceArray8,
    index as assetInstanceIndex,
    undefined as assetInstanceUndefined
} from "../../src/Xcm/v5/AssetInstance/AssetInstance.sol";
import {
    Fungibility,
    FungibilityVariant,
    FungibleParams,
    NonFungibleParams,
    fungible as fungibilityFungible,
    nonFungible as fungibilityNonFungible
} from "../../src/Xcm/v5/Fungibility/Fungibility.sol";
import {
    WildAsset,
    WildAssetVariant,
    AllCountedParams,
    AllOfCountedParams,
    AllOfParams,
    all as wildAssetAll,
    allCounted as wildAssetAllCounted,
    allOf as wildAssetAllOf,
    allOfCounted as wildAssetAllOfCounted
} from "../../src/Xcm/v5/WildAsset/WildAsset.sol";
import {
    AssetFilter,
    AssetFilterVariant,
    DefiniteParams,
    WildParams,
    definite as assetFilterDefinite,
    wild as assetFilterWild
} from "../../src/Xcm/v5/AssetFilter/AssetFilter.sol";
import {
    AssetTransferFilter,
    AssetTransferFilterVariant,
    ReserveDepositParams,
    ReserveWithdrawParams,
    TeleportParams,
    reserveDeposit as assetTransferFilterReserveDeposit,
    reserveWithdraw as assetTransferFilterReserveWithdraw,
    teleport as assetTransferFilterTeleport
} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilter.sol";
import {
    BodyId,
    BodyIdVariant,
    BodyIndexParams,
    MonikerParams,
    administration as bodyIdAdministration,
    defense as bodyIdDefense,
    executive as bodyIdExecutive,
    index as bodyIdIndex,
    judicial as bodyIdJudicial,
    legislative as bodyIdLegislative,
    moniker as bodyIdMoniker,
    technical as bodyIdTechnical,
    treasury as bodyIdTreasury,
    unit as bodyIdUnit
} from "../../src/Xcm/v5/BodyId/BodyId.sol";
import {
    BodyPart,
    BodyPartVariant,
    AtLeastProportionParams,
    FractionParams,
    MembersParams,
    MoreThanProportionParams,
    atLeastProportion as bodyPartAtLeastProportion,
    fraction as bodyPartFraction,
    members as bodyPartMembers,
    moreThanProportion as bodyPartMoreThanProportion,
    voice as bodyPartVoice
} from "../../src/Xcm/v5/BodyPart/BodyPart.sol";
import {
    Hint,
    HintVariant,
    AssetClaimerParams,
    assetClaimer as hintAssetClaimer
} from "../../src/Xcm/v5/Hint/Hint.sol";
import {
    WeightLimit,
    WeightLimitVariant,
    LimitedParams,
    limited as weightLimitLimited,
    unlimited as weightLimitUnlimited
} from "../../src/Xcm/v5/WeightLimit/WeightLimit.sol";
import {AssetFilterCodec} from "../../src/Xcm/v5/AssetFilter/AssetFilterCodec.sol";
import {AssetIdCodec} from "../../src/Xcm/v5/AssetId/AssetIdCodec.sol";
import {AssetInstanceCodec} from "../../src/Xcm/v5/AssetInstance/AssetInstanceCodec.sol";
import {AssetTransferFilterCodec} from "../../src/Xcm/v5/AssetTransferFilter/AssetTransferFilterCodec.sol";
import {AssetsCodec} from "../../src/Xcm/v5/Assets/AssetsCodec.sol";
import {BodyIdCodec} from "../../src/Xcm/v5/BodyId/BodyIdCodec.sol";
import {BodyPartCodec} from "../../src/Xcm/v5/BodyPart/BodyPartCodec.sol";
import {FungibilityCodec} from "../../src/Xcm/v5/Fungibility/FungibilityCodec.sol";
import {HintCodec} from "../../src/Xcm/v5/Hint/HintCodec.sol";
import {LocationCodec} from "../../src/Xcm/v5/Location/LocationCodec.sol";
import {WeightCodec} from "../../src/Xcm/v5/Weight/WeightCodec.sol";
import {WeightLimitCodec} from "../../src/Xcm/v5/WeightLimit/WeightLimitCodec.sol";
import {WildAssetCodec} from "../../src/Xcm/v5/WildAsset/WildAssetCodec.sol";
import {WildFungibilityCodec} from "../../src/Xcm/v5/WildFungibility/WildFungibilityCodec.sol";
import {XcmErrorCodec} from "../../src/Xcm/v5/XcmError/XcmErrorCodec.sol";

/// @dev Reads `XcmError` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract XcmErrorFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        XcmError memory x;
        (x, bytesRead) = XcmErrorCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            XcmErrorCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (XcmError memory x, ) = XcmErrorCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        XcmError memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == XcmErrorVariant.Overflow) {
            XcmErrorCodec.asOverflow(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.Overflow})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.Unimplemented) {
            XcmErrorCodec.asUnimplemented(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.Unimplemented})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.UntrustedReserveLocation) {
            XcmErrorCodec.asUntrustedReserveLocation(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.UntrustedReserveLocation
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.UntrustedTeleportLocation) {
            XcmErrorCodec.asUntrustedTeleportLocation(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.UntrustedTeleportLocation
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.LocationFull) {
            XcmErrorCodec.asLocationFull(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.LocationFull})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.LocationNotInvertible) {
            XcmErrorCodec.asLocationNotInvertible(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.LocationNotInvertible
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.BadOrigin) {
            XcmErrorCodec.asBadOrigin(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.BadOrigin})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.InvalidLocation) {
            XcmErrorCodec.asInvalidLocation(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.InvalidLocation})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.AssetNotFound) {
            XcmErrorCodec.asAssetNotFound(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.AssetNotFound})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.FailedToTransactAsset) {
            XcmErrorCodec.asFailedToTransactAsset(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.FailedToTransactAsset
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.NotWithdrawable) {
            XcmErrorCodec.asNotWithdrawable(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.NotWithdrawable})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.LocationCannotHold) {
            XcmErrorCodec.asLocationCannotHold(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.LocationCannotHold
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.ExceedsMaxMessageSize) {
            XcmErrorCodec.asExceedsMaxMessageSize(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.ExceedsMaxMessageSize
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.DestinationUnsupported) {
            XcmErrorCodec.asDestinationUnsupported(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.DestinationUnsupported
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.Transport) {
            XcmErrorCodec.asTransport(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.Transport})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.Unroutable) {
            XcmErrorCodec.asUnroutable(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.Unroutable})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.UnknownClaim) {
            XcmErrorCodec.asUnknownClaim(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.UnknownClaim})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.FailedToDecode) {
            XcmErrorCodec.asFailedToDecode(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.FailedToDecode})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.MaxWeightInvalid) {
            XcmErrorCodec.asMaxWeightInvalid(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.MaxWeightInvalid})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.NotHoldingFees) {
            XcmErrorCodec.asNotHoldingFees(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.NotHoldingFees})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.TooExpensive) {
            XcmErrorCodec.asTooExpensive(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.TooExpensive})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.Trap) {
            TrapErrorParams memory p = XcmErrorCodec.asTrap(x);
            return (
                bytes.concat(_f(U64.encode(p.code))),
                XcmErrorCodec.encode(xcmErrorTrap(p))
            );
        }
        if (x.variant == XcmErrorVariant.ExpectationFalse) {
            XcmErrorCodec.asExpectationFalse(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.ExpectationFalse})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.PalletNotFound) {
            XcmErrorCodec.asPalletNotFound(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.PalletNotFound})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.NameMismatch) {
            XcmErrorCodec.asNameMismatch(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.NameMismatch})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.VersionIncompatible) {
            XcmErrorCodec.asVersionIncompatible(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.VersionIncompatible
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.HoldingWouldOverflow) {
            XcmErrorCodec.asHoldingWouldOverflow(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.HoldingWouldOverflow
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.ExportError) {
            XcmErrorCodec.asExportError(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.ExportError})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.ReanchorFailed) {
            XcmErrorCodec.asReanchorFailed(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.ReanchorFailed})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.NoDeal) {
            XcmErrorCodec.asNoDeal(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(UnitParams({variant: XcmErrorVariant.NoDeal}))
                )
            );
        }
        if (x.variant == XcmErrorVariant.FeesNotMet) {
            XcmErrorCodec.asFeesNotMet(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.FeesNotMet})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.LockError) {
            XcmErrorCodec.asLockError(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.LockError})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.NoPermission) {
            XcmErrorCodec.asNoPermission(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.NoPermission})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.Unanchored) {
            XcmErrorCodec.asUnanchored(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.Unanchored})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.NotDepositable) {
            XcmErrorCodec.asNotDepositable(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.NotDepositable})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.TooManyAssets) {
            XcmErrorCodec.asTooManyAssets(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.TooManyAssets})
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.UnhandledXcmVersion) {
            XcmErrorCodec.asUnhandledXcmVersion(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.UnhandledXcmVersion
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.WeightLimitReached) {
            WeightLimitReachedParams memory p = XcmErrorCodec
                .asWeightLimitReached(x);
            return (
                bytes.concat(_f(WeightCodec.encode(p.weight))),
                XcmErrorCodec.encode(xcmErrorWeightLimitReached(p))
            );
        }
        if (x.variant == XcmErrorVariant.Barrier) {
            XcmErrorCodec.asBarrier(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(UnitParams({variant: XcmErrorVariant.Barrier}))
                )
            );
        }
        if (x.variant == XcmErrorVariant.WeightNotComputable) {
            XcmErrorCodec.asWeightNotComputable(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({
                            variant: XcmErrorVariant.WeightNotComputable
                        })
                    )
                )
            );
        }
        if (x.variant == XcmErrorVariant.ExceedsStackLimit) {
            XcmErrorCodec.asExceedsStackLimit(x);
            return (
                "",
                XcmErrorCodec.encode(
                    xcmErrorUnit(
                        UnitParams({variant: XcmErrorVariant.ExceedsStackLimit})
                    )
                )
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `AssetInstance` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract AssetInstanceFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        AssetInstance memory x;
        (x, bytesRead) = AssetInstanceCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            AssetInstanceCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (AssetInstance memory x, ) = AssetInstanceCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        AssetInstance memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == AssetInstanceVariant.Undefined) {
            AssetInstanceCodec.asUndefined(x);
            return ("", AssetInstanceCodec.encode(assetInstanceUndefined()));
        }
        if (x.variant == AssetInstanceVariant.Index) {
            IndexParams memory p = AssetInstanceCodec.asIndex(x);
            return (
                bytes.concat(_f(U128.encode(p.index))),
                AssetInstanceCodec.encode(assetInstanceIndex(p))
            );
        }
        if (x.variant == AssetInstanceVariant.Array4) {
            Array4Params memory p = AssetInstanceCodec.asArray4(x);
            return (
                bytes.concat(_f(abi.encodePacked(p.data))),
                AssetInstanceCodec.encode(assetInstanceArray4(p))
            );
        }
        if (x.variant == AssetInstanceVariant.Array8) {
            Array8Params memory p = AssetInstanceCodec.asArray8(x);
            return (
                bytes.concat(_f(abi.encodePacked(p.data))),
                AssetInstanceCodec.encode(assetInstanceArray8(p))
            );
        }
        if (x.variant == AssetInstanceVariant.Array16) {
            Array16Params memory p = AssetInstanceCodec.asArray16(x);
            return (
                bytes.concat(_f(abi.encodePacked(p.data))),
                AssetInstanceCodec.encode(assetInstanceArray16(p))
            );
        }
        if (x.variant == AssetInstanceVariant.Array32) {
            Array32Params memory p = AssetInstanceCodec.asArray32(x);
            return (
                bytes.concat(_f(abi.encodePacked(p.data))),
                AssetInstanceCodec.encode(assetInstanceArray32(p))
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `Fungibility` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract FungibilityFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        Fungibility memory x;
        (x, bytesRead) = FungibilityCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            FungibilityCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (Fungibility memory x, ) = FungibilityCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        Fungibility memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == FungibilityVariant.Fungible) {
            FungibleParams memory p = FungibilityCodec.asFungible(x);
            return (
                bytes.concat(_f(U128.encode(p.amount))),
                FungibilityCodec.encode(fungibilityFungible(p))
            );
        }
        if (x.variant == FungibilityVariant.NonFungible) {
            NonFungibleParams memory p = FungibilityCodec.asNonFungible(x);
            return (
                bytes.concat(_f(AssetInstanceCodec.encode(p.instance))),
                FungibilityCodec.encode(fungibilityNonFungible(p))
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `WildAsset` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract WildAssetFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        WildAsset memory x;
        (x, bytesRead) = WildAssetCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            WildAssetCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (WildAsset memory x, ) = WildAssetCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        WildAsset memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == WildAssetVariant.All) {
            WildAssetCodec.asAll(x);
            return ("", WildAssetCodec.encode(wildAssetAll()));
        }
        if (x.variant == WildAssetVariant.AllOf) {
            AllOfParams memory p = WildAssetCodec.asAllOf(x);
            return (
                bytes.concat(
                    _f(AssetIdCodec.encode(p.id)),
                    _f(WildFungibilityCodec.encode(p.fun))
                ),
                WildAssetCodec.encode(wildAssetAllOf(p))
            );
        }
        if (x.variant == WildAssetVariant.AllCounted) {
            AllCountedParams memory p = WildAssetCodec.asAllCounted(x);
            return (
                bytes.concat(_f(U32.encode(p.count))),
                WildAssetCodec.encode(wildAssetAllCounted(p))
            );
        }
        if (x.variant == WildAssetVariant.AllOfCounted) {
            AllOfCountedParams memory p = WildAssetCodec.asAllOfCounted(x);
            return (
                bytes.concat(
                    _f(AssetIdCodec.encode(p.id)),
                    _f(WildFungibilityCodec.encode(p.fun)),
                    _f(U32.encode(p.count))
                ),
                WildAssetCodec.encode(wildAssetAllOfCounted(p))
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `AssetFilter` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract AssetFilterFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        AssetFilter memory x;
        (x, bytesRead) = AssetFilterCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            AssetFilterCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (AssetFilter memory x, ) = AssetFilterCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        AssetFilter memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == AssetFilterVariant.Definite) {
            DefiniteParams memory p = AssetFilterCodec.asDefinite(x);
            return (
                bytes.concat(_f(AssetsCodec.encode(p.assets))),
                AssetFilterCodec.encode(assetFilterDefinite(p))
            );
        }
        if (x.variant == AssetFilterVariant.Wild) {
            WildParams memory p = AssetFilterCodec.asWild(x);
            return (
                bytes.concat(_f(WildAssetCodec.encode(p.wildAsset))),
                AssetFilterCodec.encode(assetFilterWild(p))
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `AssetTransferFilter` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract AssetTransferFilterFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        AssetTransferFilter memory x;
        (x, bytesRead) = AssetTransferFilterCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            AssetTransferFilterCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (AssetTransferFilter memory x, ) = AssetTransferFilterCodec.decode(
            data
        );
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        AssetTransferFilter memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == AssetTransferFilterVariant.Teleport) {
            TeleportParams memory p = AssetTransferFilterCodec.asTeleport(x);
            return (
                bytes.concat(_f(AssetFilterCodec.encode(p.assetFilter))),
                AssetTransferFilterCodec.encode(assetTransferFilterTeleport(p))
            );
        }
        if (x.variant == AssetTransferFilterVariant.ReserveDeposit) {
            ReserveDepositParams memory p = AssetTransferFilterCodec
                .asReserveDeposit(x);
            return (
                bytes.concat(_f(AssetFilterCodec.encode(p.assetFilter))),
                AssetTransferFilterCodec.encode(
                    assetTransferFilterReserveDeposit(p)
                )
            );
        }
        if (x.variant == AssetTransferFilterVariant.ReserveWithdraw) {
            ReserveWithdrawParams memory p = AssetTransferFilterCodec
                .asReserveWithdraw(x);
            return (
                bytes.concat(_f(AssetFilterCodec.encode(p.assetFilter))),
                AssetTransferFilterCodec.encode(
                    assetTransferFilterReserveWithdraw(p)
                )
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `BodyId` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract BodyIdFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        BodyId memory x;
        (x, bytesRead) = BodyIdCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            BodyIdCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (BodyId memory x, ) = BodyIdCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        BodyId memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == BodyIdVariant.Unit) {
            BodyIdCodec.asUnit(x);
            return ("", BodyIdCodec.encode(bodyIdUnit()));
        }
        if (x.variant == BodyIdVariant.Moniker) {
            MonikerParams memory p = BodyIdCodec.asMoniker(x);
            return (
                bytes.concat(_f(abi.encodePacked(p.name))),
                BodyIdCodec.encode(bodyIdMoniker(p))
            );
        }
        if (x.variant == BodyIdVariant.Index) {
            BodyIndexParams memory p = BodyIdCodec.asIndex(x);
            return (
                bytes.concat(_f(U32.encode(p.index))),
                BodyIdCodec.encode(bodyIdIndex(p))
            );
        }
        if (x.variant == BodyIdVariant.Executive) {
            BodyIdCodec.asExecutive(x);
            return ("", BodyIdCodec.encode(bodyIdExecutive()));
        }
        if (x.variant == BodyIdVariant.Technical) {
            BodyIdCodec.asTechnical(x);
            return ("", BodyIdCodec.encode(bodyIdTechnical()));
        }
        if (x.variant == BodyIdVariant.Legislative) {
            BodyIdCodec.asLegislative(x);
            return ("", BodyIdCodec.encode(bodyIdLegislative()));
        }
        if (x.variant == BodyIdVariant.Judicial) {
            BodyIdCodec.asJudicial(x);
            return ("", BodyIdCodec.encode(bodyIdJudicial()));
        }
        if (x.variant == BodyIdVariant.Defense) {
            BodyIdCodec.asDefense(x);
            return ("", BodyIdCodec.encode(bodyIdDefense()));
        }
        if (x.variant == BodyIdVariant.Administration) {
            BodyIdCodec.asAdministration(x);
            return ("", BodyIdCodec.encode(bodyIdAdministration()));
        }
        if (x.variant == BodyIdVariant.Treasury) {
            BodyIdCodec.asTreasury(x);
            return ("", BodyIdCodec.encode(bodyIdTreasury()));
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `BodyPart` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract BodyPartFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        BodyPart memory x;
        (x, bytesRead) = BodyPartCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            BodyPartCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (BodyPart memory x, ) = BodyPartCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        BodyPart memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == BodyPartVariant.Voice) {
            BodyPartCodec.asVoice(x);
            return ("", BodyPartCodec.encode(bodyPartVoice()));
        }
        if (x.variant == BodyPartVariant.Members) {
            MembersParams memory p = BodyPartCodec.asMembers(x);
            return (
                bytes.concat(_f(U32.encode(p.count))),
                BodyPartCodec.encode(bodyPartMembers(p))
            );
        }
        if (x.variant == BodyPartVariant.Fraction) {
            FractionParams memory p = BodyPartCodec.asFraction(x);
            return (
                bytes.concat(
                    _f(U32.encode(p.nominator)),
                    _f(U32.encode(p.denominator))
                ),
                BodyPartCodec.encode(bodyPartFraction(p))
            );
        }
        if (x.variant == BodyPartVariant.AtLeastProportion) {
            AtLeastProportionParams memory p = BodyPartCodec
                .asAtLeastProportion(x);
            return (
                bytes.concat(
                    _f(U32.encode(p.nominator)),
                    _f(U32.encode(p.denominator))
                ),
                BodyPartCodec.encode(bodyPartAtLeastProportion(p))
            );
        }
        if (x.variant == BodyPartVariant.MoreThanProportion) {
            MoreThanProportionParams memory p = BodyPartCodec
                .asMoreThanProportion(x);
            return (
                bytes.concat(
                    _f(U32.encode(p.nominator)),
                    _f(U32.encode(p.denominator))
                ),
                BodyPartCodec.encode(bodyPartMoreThanProportion(p))
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `Hint` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract HintFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        Hint memory x;
        (x, bytesRead) = HintCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            HintCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (Hint memory x, ) = HintCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        Hint memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == HintVariant.AssetClaimer) {
            AssetClaimerParams memory p = HintCodec.asAssetClaimer(x);
            return (
                bytes.concat(_f(LocationCodec.encode(p.location))),
                HintCodec.encode(hintAssetClaimer(p))
            );
        }
        revert("unhandled variant");
    }
}

/// @dev Reads `WeightLimit` fields through the `as*` helpers, and rebuilds each value with its constructor.
contract WeightLimitFields {
    function check(
        bytes memory data
    )
        external
        pure
        returns (
            uint8 variant,
            bytes memory encoded,
            uint256 bytesRead,
            bytes memory fields,
            bytes memory rebuilt
        )
    {
        WeightLimit memory x;
        (x, bytesRead) = WeightLimitCodec.decode(data);
        (fields, rebuilt) = _read(x);
        return (
            uint8(x.variant),
            WeightLimitCodec.encode(x),
            bytesRead,
            fields,
            rebuilt
        );
    }

    /// @dev Decodes `data`, appends a byte to its payload and reads it with the `as*` helper of its
    ///      variant, which must reject it.
    function readPadded(bytes memory data) external pure {
        (WeightLimit memory x, ) = WeightLimitCodec.decode(data);
        x.payload = bytes.concat(x.payload, hex"00");
        _read(x);
    }

    function _f(bytes memory field) private pure returns (bytes memory) {
        return Bytes.encode(field);
    }

    // solhint-disable-next-line function-max-lines
    function _read(
        WeightLimit memory x
    ) private pure returns (bytes memory fields, bytes memory rebuilt) {
        if (x.variant == WeightLimitVariant.Unlimited) {
            WeightLimitCodec.asUnlimited(x);
            return ("", WeightLimitCodec.encode(weightLimitUnlimited()));
        }
        if (x.variant == WeightLimitVariant.Limited) {
            LimitedParams memory p = WeightLimitCodec.asLimited(x);
            return (
                bytes.concat(_f(WeightCodec.encode(p.weight))),
                WeightLimitCodec.encode(weightLimitLimited(p))
            );
        }
        revert("unhandled variant");
    }
}

contract DifferentialEnumsTest is Test {
    string private constant FIXTURES = "test/fixtures/xcm_random.json";

    // Must match `CASES_PER_VARIANT` in the generator.
    uint256 private constant CASES_PER_VARIANT = 12;

    XcmErrorFields private xcmErrorFields;
    AssetInstanceFields private assetInstanceFields;
    FungibilityFields private fungibilityFields;
    WildAssetFields private wildAssetFields;
    AssetFilterFields private assetFilterFields;
    AssetTransferFilterFields private assetTransferFilterFields;
    BodyIdFields private bodyIdFields;
    BodyPartFields private bodyPartFields;
    HintFields private hintFields;
    WeightLimitFields private weightLimitFields;

    function setUp() public {
        xcmErrorFields = new XcmErrorFields();
        assetInstanceFields = new AssetInstanceFields();
        fungibilityFields = new FungibilityFields();
        wildAssetFields = new WildAssetFields();
        assetFilterFields = new AssetFilterFields();
        assetTransferFilterFields = new AssetTransferFilterFields();
        bodyIdFields = new BodyIdFields();
        bodyPartFields = new BodyPartFields();
        hintFields = new HintFields();
        weightLimitFields = new WeightLimitFields();
    }

    function testXcmErrorMatchesReference() public view {
        _checkSection(".xcmErrors", 41, xcmErrorFields.check);
    }

    function testAssetInstanceMatchesReference() public view {
        _checkSection(".assetInstances", 6, assetInstanceFields.check);
    }

    function testFungibilityMatchesReference() public view {
        _checkSection(".fungibilities", 2, fungibilityFields.check);
    }

    function testWildAssetMatchesReference() public view {
        _checkSection(".wildAssets", 4, wildAssetFields.check);
    }

    function testAssetFilterMatchesReference() public view {
        _checkSection(".assetFilters", 2, assetFilterFields.check);
    }

    function testAssetTransferFilterMatchesReference() public view {
        _checkSection(
            ".assetTransferFilters",
            3,
            assetTransferFilterFields.check
        );
    }

    function testBodyIdMatchesReference() public view {
        _checkSection(".bodyIds", 10, bodyIdFields.check);
    }

    function testBodyPartMatchesReference() public view {
        _checkSection(".bodyParts", 5, bodyPartFields.check);
    }

    function testHintMatchesReference() public view {
        _checkSection(".hints", 1, hintFields.check);
    }

    function testWeightLimitMatchesReference() public view {
        _checkSection(".weightLimits", 2, weightLimitFields.check);
    }

    function testXcmErrorAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".xcmErrors",
            xcmErrorFields.readPadded,
            XcmErrorCodec.InvalidXcmErrorPayload.selector
        );
    }

    function testAssetInstanceAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".assetInstances",
            assetInstanceFields.readPadded,
            AssetInstanceCodec.InvalidAssetInstancePayload.selector
        );
    }

    function testFungibilityAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".fungibilities",
            fungibilityFields.readPadded,
            FungibilityCodec.InvalidFungibilityPayload.selector
        );
    }

    function testWildAssetAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".wildAssets",
            wildAssetFields.readPadded,
            WildAssetCodec.InvalidWildAssetPayload.selector
        );
    }

    function testAssetFilterAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".assetFilters",
            assetFilterFields.readPadded,
            AssetFilterCodec.InvalidAssetFilterPayload.selector
        );
    }

    function testAssetTransferFilterAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".assetTransferFilters",
            assetTransferFilterFields.readPadded,
            AssetTransferFilterCodec.InvalidAssetTransferFilterPayload.selector
        );
    }

    function testBodyIdAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".bodyIds",
            bodyIdFields.readPadded,
            BodyIdCodec.InvalidBodyIdPayload.selector
        );
    }

    function testBodyPartAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".bodyParts",
            bodyPartFields.readPadded,
            BodyPartCodec.InvalidBodyPartPayload.selector
        );
    }

    function testHintAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".hints",
            hintFields.readPadded,
            HintCodec.InvalidHintPayload.selector
        );
    }

    function testWeightLimitAsHelpersRejectTrailingBytes() public view {
        _checkPadded(
            ".weightLimits",
            weightLimitFields.readPadded,
            WeightLimitCodec.InvalidWeightLimitPayload.selector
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

    /// @param variants The number of variants; cases are grouped by wire index.
    function _checkSection(
        string memory section,
        uint256 variants,
        function(
            bytes memory
        )
            external
            pure
            returns (
                uint8,
                bytes memory,
                uint256,
                bytes memory,
                bytes memory
            ) check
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
        assertEq(fields.length, encoded.length, "mismatched fixtures");
        assertEq(
            encoded.length,
            variants * CASES_PER_VARIANT,
            "missing variants"
        );
        string memory seed = vm.parseJsonString(json, ".seed");
        for (uint256 i = 0; i < encoded.length; ++i) {
            string memory context = string.concat(
                "seed ",
                seed,
                " ",
                section,
                " case ",
                vm.toString(i)
            );
            (
                uint8 variant,
                bytes memory reencoded,
                uint256 bytesRead,
                bytes memory actual,
                bytes memory rebuilt
            ) = check(encoded[i]);
            assertEq(variant, i / CASES_PER_VARIANT, context);
            assertEq(bytesRead, encoded[i].length, context);
            assertEq(reencoded, encoded[i], context);
            assertEq(actual, fields[i], context);
            assertEq(rebuilt, encoded[i], context);
        }
    }
}
