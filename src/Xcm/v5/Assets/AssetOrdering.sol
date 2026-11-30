// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import {Asset} from "../Asset/Asset.sol";
import {FungibilityVariant} from "../Fungibility/Fungibility.sol";
import {FungibilityCodec} from "../Fungibility/FungibilityCodec.sol";
import {
    AssetInstance,
    AssetInstanceVariant
} from "../AssetInstance/AssetInstance.sol";
import {AssetInstanceCodec} from "../AssetInstance/AssetInstanceCodec.sol";
import {Location} from "../Location/Location.sol";
import {Junction, JunctionVariant} from "../Junction/Junction.sol";
import {JunctionCodec} from "../Junction/JunctionCodec.sol";
import {NetworkId, NetworkIdVariant} from "../NetworkId/NetworkId.sol";
import {NetworkIdCodec} from "../NetworkId/NetworkIdCodec.sol";
import {BodyId, BodyIdVariant} from "../BodyId/BodyId.sol";
import {BodyIdCodec} from "../BodyId/BodyIdCodec.sol";
import {BodyPart, BodyPartVariant} from "../BodyPart/BodyPart.sol";
import {BodyPartCodec} from "../BodyPart/BodyPartCodec.sol";

/// @title Ordering of XCM v5 assets
/// @notice The rule that the reference implementation applies when it decodes an `Assets` list.
/// @dev Values are ordered as Rust's derived `Ord` orders them: first by variant, in declaration
///      order, then field by field. Integers compare by value, which differs from comparing their
///      little-endian or compact encodings. Byte arrays compare byte by byte.
/// @dev XCM v5 reference: https://paritytech.github.io/polkadot-sdk/master/staging_xcm/v5
library AssetOrdering {
    /// @notice Whether `next` may directly follow `previous` in an `Assets` list.
    /// @dev Mirrors `Assets::from_sorted_and_deduplicated`:
    ///      `a.id < b.id || a < b && (a.is_non_fungible() || b.is_non_fungible())`,
    ///      where assets order fungibles before non-fungibles, and then by ID and fungibility.
    /// @param previous The earlier asset.
    /// @param next The asset that follows it.
    /// @return Whether the two are in an accepted order.
    function canFollow(
        Asset memory previous,
        Asset memory next
    ) internal pure returns (bool) {
        int256 byId = _compareLocation(previous.id.location, next.id.location);
        if (byId < 0) return true;

        bool previousFungible = previous.fungibility.variant ==
            FungibilityVariant.Fungible;
        bool nextFungible = next.fungibility.variant ==
            FungibilityVariant.Fungible;
        // Two fungibles must have strictly increasing IDs: equal IDs would be duplicates.
        if (previousFungible && nextFungible) return false;
        // Every fungible orders before every non-fungible.
        if (previousFungible != nextFungible) return previousFungible;
        return
            byId == 0 &&
            _compareInstance(
                FungibilityCodec.asNonFungible(previous.fungibility).instance,
                FungibilityCodec.asNonFungible(next.fungibility).instance
            ) <
                0;
    }

    function _compare(uint256 a, uint256 b) private pure returns (int256) {
        if (a == b) return 0;
        return a < b ? int256(-1) : int256(1);
    }

    function _compareLocation(
        Location memory a,
        Location memory b
    ) private pure returns (int256 result) {
        result = _compare(a.parents, b.parents);
        if (result != 0) return result;
        // `Junctions` is an enum with one variant per length, so shorter paths come first.
        result = _compare(a.interior.count, b.interior.count);
        for (uint256 i = 0; result == 0 && i < a.interior.count; ++i) {
            result = _compareJunction(a.interior.items[i], b.interior.items[i]);
        }
    }

    function _compareJunction(
        Junction memory a,
        Junction memory b
    ) private pure returns (int256 result) {
        result = _compare(uint256(a.variant), uint256(b.variant));
        if (result != 0) return result;

        JunctionVariant variant = a.variant;
        if (variant == JunctionVariant.Parachain) {
            return
                _compare(
                    JunctionCodec.asParachain(a).parachainId,
                    JunctionCodec.asParachain(b).parachainId
                );
        }
        if (variant == JunctionVariant.AccountId32) {
            return _compareAccountId32(a, b);
        }
        if (variant == JunctionVariant.AccountIndex64) {
            return _compareAccountIndex64(a, b);
        }
        if (variant == JunctionVariant.AccountKey20) {
            return _compareAccountKey20(a, b);
        }
        if (variant == JunctionVariant.PalletInstance) {
            return
                _compare(
                    JunctionCodec.asPalletInstance(a).instance,
                    JunctionCodec.asPalletInstance(b).instance
                );
        }
        if (variant == JunctionVariant.GeneralIndex) {
            return
                _compare(
                    JunctionCodec.asGeneralIndex(a).index,
                    JunctionCodec.asGeneralIndex(b).index
                );
        }
        if (variant == JunctionVariant.GeneralKey) {
            result = _compare(
                JunctionCodec.asGeneralKey(a).length,
                JunctionCodec.asGeneralKey(b).length
            );
            if (result != 0) return result;
            return
                _compare(
                    uint256(JunctionCodec.asGeneralKey(a).key),
                    uint256(JunctionCodec.asGeneralKey(b).key)
                );
        }
        if (variant == JunctionVariant.Plurality) {
            result = _compareBodyId(
                JunctionCodec.asPlurality(a).id,
                JunctionCodec.asPlurality(b).id
            );
            if (result != 0) return result;
            return
                _compareBodyPart(
                    JunctionCodec.asPlurality(a).part,
                    JunctionCodec.asPlurality(b).part
                );
        }
        if (variant == JunctionVariant.GlobalConsensus) {
            return
                _compareNetworkId(
                    JunctionCodec.asGlobalConsensus(a).network,
                    JunctionCodec.asGlobalConsensus(b).network
                );
        }
        return 0; // `OnlyChild` has no fields.
    }

    /// @dev Orders `Option<NetworkId>`: `None` comes before `Some`.
    function _compareOptionalNetwork(
        bool hasA,
        NetworkId memory a,
        bool hasB,
        NetworkId memory b
    ) private pure returns (int256) {
        if (!hasA || !hasB) return _compare(hasA ? 1 : 0, hasB ? 1 : 0);
        return _compareNetworkId(a, b);
    }

    function _compareAccountId32(
        Junction memory a,
        Junction memory b
    ) private pure returns (int256 result) {
        result = _compareOptionalNetwork(
            JunctionCodec.asAccountId32(a).hasNetwork,
            JunctionCodec.asAccountId32(a).network,
            JunctionCodec.asAccountId32(b).hasNetwork,
            JunctionCodec.asAccountId32(b).network
        );
        if (result != 0) return result;
        return
            _compare(
                uint256(JunctionCodec.asAccountId32(a).id),
                uint256(JunctionCodec.asAccountId32(b).id)
            );
    }

    function _compareAccountIndex64(
        Junction memory a,
        Junction memory b
    ) private pure returns (int256 result) {
        result = _compareOptionalNetwork(
            JunctionCodec.asAccountIndex64(a).hasNetwork,
            JunctionCodec.asAccountIndex64(a).network,
            JunctionCodec.asAccountIndex64(b).hasNetwork,
            JunctionCodec.asAccountIndex64(b).network
        );
        if (result != 0) return result;
        return
            _compare(
                JunctionCodec.asAccountIndex64(a).index,
                JunctionCodec.asAccountIndex64(b).index
            );
    }

    function _compareAccountKey20(
        Junction memory a,
        Junction memory b
    ) private pure returns (int256 result) {
        result = _compareOptionalNetwork(
            JunctionCodec.asAccountKey20(a).hasNetwork,
            JunctionCodec.asAccountKey20(a).network,
            JunctionCodec.asAccountKey20(b).hasNetwork,
            JunctionCodec.asAccountKey20(b).network
        );
        if (result != 0) return result;
        return
            _compare(
                uint160(JunctionCodec.asAccountKey20(a).key),
                uint160(JunctionCodec.asAccountKey20(b).key)
            );
    }

    function _compareNetworkId(
        NetworkId memory a,
        NetworkId memory b
    ) private pure returns (int256 result) {
        result = _compare(uint256(a.variant), uint256(b.variant));
        if (result != 0) return result;

        if (a.variant == NetworkIdVariant.ByGenesis) {
            return
                _compare(
                    uint256(NetworkIdCodec.asByGenesis(a).genesisHash),
                    uint256(NetworkIdCodec.asByGenesis(b).genesisHash)
                );
        }
        if (a.variant == NetworkIdVariant.ByFork) {
            result = _compare(
                NetworkIdCodec.asFork(a).blockNumber,
                NetworkIdCodec.asFork(b).blockNumber
            );
            if (result != 0) return result;
            return
                _compare(
                    uint256(NetworkIdCodec.asFork(a).blockHash),
                    uint256(NetworkIdCodec.asFork(b).blockHash)
                );
        }
        if (a.variant == NetworkIdVariant.Ethereum) {
            return
                _compare(
                    NetworkIdCodec.asEthereum(a).chainId,
                    NetworkIdCodec.asEthereum(b).chainId
                );
        }
        return 0; // The other networks have no fields.
    }

    function _compareBodyId(
        BodyId memory a,
        BodyId memory b
    ) private pure returns (int256 result) {
        result = _compare(uint256(a.variant), uint256(b.variant));
        if (result != 0) return result;

        if (a.variant == BodyIdVariant.Moniker) {
            return
                _compare(
                    uint32(BodyIdCodec.asMoniker(a).name),
                    uint32(BodyIdCodec.asMoniker(b).name)
                );
        }
        if (a.variant == BodyIdVariant.Index) {
            return
                _compare(
                    BodyIdCodec.asIndex(a).index,
                    BodyIdCodec.asIndex(b).index
                );
        }
        return 0;
    }

    function _compareBodyPart(
        BodyPart memory a,
        BodyPart memory b
    ) private pure returns (int256 result) {
        result = _compare(uint256(a.variant), uint256(b.variant));
        if (result != 0) return result;

        if (a.variant == BodyPartVariant.Members) {
            return
                _compare(
                    BodyPartCodec.asMembers(a).count,
                    BodyPartCodec.asMembers(b).count
                );
        }
        if (a.variant == BodyPartVariant.Fraction) {
            return
                _compareRatio(
                    BodyPartCodec.asFraction(a).nominator,
                    BodyPartCodec.asFraction(a).denominator,
                    BodyPartCodec.asFraction(b).nominator,
                    BodyPartCodec.asFraction(b).denominator
                );
        }
        if (a.variant == BodyPartVariant.AtLeastProportion) {
            return
                _compareRatio(
                    BodyPartCodec.asAtLeastProportion(a).nominator,
                    BodyPartCodec.asAtLeastProportion(a).denominator,
                    BodyPartCodec.asAtLeastProportion(b).nominator,
                    BodyPartCodec.asAtLeastProportion(b).denominator
                );
        }
        if (a.variant == BodyPartVariant.MoreThanProportion) {
            return
                _compareRatio(
                    BodyPartCodec.asMoreThanProportion(a).nominator,
                    BodyPartCodec.asMoreThanProportion(a).denominator,
                    BodyPartCodec.asMoreThanProportion(b).nominator,
                    BodyPartCodec.asMoreThanProportion(b).denominator
                );
        }
        return 0; // `Voice` has no fields.
    }

    /// @dev Field-by-field order of two ratios, not their numeric order.
    function _compareRatio(
        uint256 nominatorA,
        uint256 denominatorA,
        uint256 nominatorB,
        uint256 denominatorB
    ) private pure returns (int256 result) {
        result = _compare(nominatorA, nominatorB);
        if (result != 0) return result;
        return _compare(denominatorA, denominatorB);
    }

    function _compareInstance(
        AssetInstance memory a,
        AssetInstance memory b
    ) private pure returns (int256 result) {
        result = _compare(uint256(a.variant), uint256(b.variant));
        if (result != 0) return result;

        if (a.variant == AssetInstanceVariant.Index) {
            return
                _compare(
                    AssetInstanceCodec.asIndex(a).index,
                    AssetInstanceCodec.asIndex(b).index
                );
        }
        if (a.variant == AssetInstanceVariant.Array4) {
            return
                _compare(
                    uint32(AssetInstanceCodec.asArray4(a).data),
                    uint32(AssetInstanceCodec.asArray4(b).data)
                );
        }
        if (a.variant == AssetInstanceVariant.Array8) {
            return
                _compare(
                    uint64(AssetInstanceCodec.asArray8(a).data),
                    uint64(AssetInstanceCodec.asArray8(b).data)
                );
        }
        if (a.variant == AssetInstanceVariant.Array16) {
            return
                _compare(
                    uint128(AssetInstanceCodec.asArray16(a).data),
                    uint128(AssetInstanceCodec.asArray16(b).data)
                );
        }
        if (a.variant == AssetInstanceVariant.Array32) {
            return
                _compare(
                    uint256(AssetInstanceCodec.asArray32(a).data),
                    uint256(AssetInstanceCodec.asArray32(b).data)
                );
        }
        return 0; // `Undefined` has no fields.
    }
}
