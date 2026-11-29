//! Seeded random XCM v5 values for the differential tests in `test/Xcm/Differential.t.sol`.
//!
//! Each case carries the reference wire encoding (`encoded`) and, separately, each named field
//! in a fixed form (`fields`): the field's standalone SCALE encoding, wrapped as `Vec<u8>`.
//! Standalone integers are fixed width, even where the instruction encodes them as compact, so
//! comparing `fields` checks that a decoder assigned every value to the right field.

use parity_scale_codec::{Decode, DecodeLimit, Encode};
use staging_xcm::MAX_XCM_DECODE_DEPTH;
use staging_xcm::v5::{
    Asset, AssetFilter, AssetId, AssetInstance, AssetTransferFilter, Assets, BodyId, BodyPart,
    Error as XcmError, Fungibility, Hint, Instruction, Junction, Junctions, Location,
    MaybeErrorCode, NetworkId, OriginKind, PalletInfo, QueryResponseInfo, Response, Weight,
    WeightLimit, WildAsset, WildFungibility, Xcm,
};

pub const DEFAULT_SEED: u64 = 0x5343_414c_4558_434d;
const CASES_PER_VARIANT: usize = 12;
const PROGRAMS: usize = 60;
const INSTRUCTION_VARIANTS: usize = 52;
const JUNCTION_VARIANTS: usize = 10;
const NETWORK_VARIANTS: usize = 8;
const RESPONSE_VARIANTS: usize = 6;
/// Nesting below the outermost program. Kept small so that cases stay within decoding limits.
const MAX_NESTING: usize = 2;

/// SplitMix64: tiny, and stable across dependency upgrades, so the fixtures are reproducible.
struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        z ^ (z >> 31)
    }

    fn below(&mut self, bound: usize) -> usize {
        (self.next() % bound as u64) as usize
    }

    fn flag(&mut self) -> bool {
        self.next() & 1 == 1
    }

    fn option<T>(&mut self, make: impl FnOnce(&mut Self) -> T) -> Option<T> {
        if self.flag() { Some(make(self)) } else { None }
    }

    // Integers get a random bit length, so that every compact encoding mode is exercised.
    fn u128(&mut self) -> u128 {
        let raw = (u128::from(self.next()) << 64) | u128::from(self.next());
        match self.below(129) {
            0 => 0,
            bits => raw >> (128 - bits),
        }
    }

    fn u64(&mut self) -> u64 {
        let raw = self.next();
        match self.below(65) {
            0 => 0,
            bits => raw >> (64 - bits),
        }
    }

    fn u32(&mut self) -> u32 {
        let raw = (self.next() >> 32) as u32;
        match self.below(33) {
            0 => 0,
            bits => raw >> (32 - bits),
        }
    }

    fn u8(&mut self) -> u8 {
        self.next() as u8
    }

    fn array<const N: usize>(&mut self) -> [u8; N] {
        std::array::from_fn(|_| self.u8())
    }

    fn bytes(&mut self, max: usize) -> Vec<u8> {
        let length = self.below(max + 1);
        (0..length).map(|_| self.u8()).collect()
    }
}

fn network_id(r: &mut Rng, variant: usize) -> NetworkId {
    match variant {
        0 => NetworkId::ByGenesis(r.array()),
        1 => NetworkId::ByFork {
            block_number: r.u64(),
            block_hash: r.array(),
        },
        2 => NetworkId::Polkadot,
        3 => NetworkId::Kusama,
        4 => NetworkId::Ethereum { chain_id: r.u64() },
        5 => NetworkId::BitcoinCore,
        6 => NetworkId::BitcoinCash,
        _ => NetworkId::PolkadotBulletin,
    }
}

fn any_network_id(r: &mut Rng) -> NetworkId {
    let variant = r.below(NETWORK_VARIANTS);
    network_id(r, variant)
}

fn body_id(r: &mut Rng) -> BodyId {
    match r.below(10) {
        0 => BodyId::Unit,
        1 => BodyId::Moniker(r.array()),
        2 => BodyId::Index(r.u32()),
        3 => BodyId::Executive,
        4 => BodyId::Technical,
        5 => BodyId::Legislative,
        6 => BodyId::Judicial,
        7 => BodyId::Defense,
        8 => BodyId::Administration,
        _ => BodyId::Treasury,
    }
}

fn body_part(r: &mut Rng) -> BodyPart {
    match r.below(5) {
        0 => BodyPart::Voice,
        1 => BodyPart::Members { count: r.u32() },
        2 => BodyPart::Fraction {
            nom: r.u32(),
            denom: r.u32(),
        },
        3 => BodyPart::AtLeastProportion {
            nom: r.u32(),
            denom: r.u32(),
        },
        _ => BodyPart::MoreThanProportion {
            nom: r.u32(),
            denom: r.u32(),
        },
    }
}

fn junction(r: &mut Rng, variant: usize) -> Junction {
    match variant {
        0 => Junction::Parachain(r.u32()),
        1 => Junction::AccountId32 {
            network: r.option(any_network_id),
            id: r.array(),
        },
        2 => Junction::AccountIndex64 {
            network: r.option(any_network_id),
            index: r.u64(),
        },
        3 => Junction::AccountKey20 {
            network: r.option(any_network_id),
            key: r.array(),
        },
        4 => Junction::PalletInstance(r.u8()),
        5 => Junction::GeneralIndex(r.u128()),
        6 => Junction::GeneralKey {
            length: 1 + r.below(32) as u8,
            data: r.array(),
        },
        7 => Junction::OnlyChild,
        8 => Junction::Plurality {
            id: body_id(r),
            part: body_part(r),
        },
        _ => Junction::GlobalConsensus(any_network_id(r)),
    }
}

fn any_junction(r: &mut Rng) -> Junction {
    let variant = r.below(JUNCTION_VARIANTS);
    junction(r, variant)
}

fn junctions(r: &mut Rng) -> Junctions {
    // Mostly short paths, occasionally the maximum of 8.
    let length = if r.below(10) == 0 { 8 } else { r.below(3) };
    let mut path = Junctions::Here;
    for _ in 0..length {
        path.push(any_junction(r)).expect("at most 8 junctions");
    }
    path
}

fn location(r: &mut Rng) -> Location {
    Location::new(r.u8(), junctions(r))
}

fn asset_instance(r: &mut Rng) -> AssetInstance {
    match r.below(6) {
        0 => AssetInstance::Undefined,
        1 => AssetInstance::Index(r.u128()),
        2 => AssetInstance::Array4(r.array()),
        3 => AssetInstance::Array8(r.array()),
        4 => AssetInstance::Array16(r.array()),
        _ => AssetInstance::Array32(r.array()),
    }
}

fn asset(r: &mut Rng) -> Asset {
    let id = AssetId(location(r));
    let fun = if r.flag() {
        // A fungible amount of zero is invalid.
        Fungibility::Fungible(r.u128().max(1))
    } else {
        Fungibility::NonFungible(asset_instance(r))
    };
    Asset { id, fun }
}

/// `Assets::from` sorts and deduplicates, as the reference decoder requires.
fn assets(r: &mut Rng) -> Assets {
    let length = r.below(4);
    Assets::from((0..length).map(|_| asset(r)).collect::<Vec<_>>())
}

fn wild_fungibility(r: &mut Rng) -> WildFungibility {
    if r.flag() {
        WildFungibility::Fungible
    } else {
        WildFungibility::NonFungible
    }
}

fn asset_filter(r: &mut Rng) -> AssetFilter {
    match r.below(5) {
        0 => AssetFilter::Definite(assets(r)),
        1 => AssetFilter::Wild(WildAsset::All),
        2 => AssetFilter::Wild(WildAsset::AllOf {
            id: AssetId(location(r)),
            fun: wild_fungibility(r),
        }),
        3 => AssetFilter::Wild(WildAsset::AllCounted(r.u32())),
        _ => AssetFilter::Wild(WildAsset::AllOfCounted {
            id: AssetId(location(r)),
            fun: wild_fungibility(r),
            count: r.u32(),
        }),
    }
}

fn asset_transfer_filter(r: &mut Rng) -> AssetTransferFilter {
    match r.below(3) {
        0 => AssetTransferFilter::Teleport(asset_filter(r)),
        1 => AssetTransferFilter::ReserveDeposit(asset_filter(r)),
        _ => AssetTransferFilter::ReserveWithdraw(asset_filter(r)),
    }
}

fn weight(r: &mut Rng) -> Weight {
    Weight::from_parts(r.u64(), r.u64())
}

fn weight_limit(r: &mut Rng) -> WeightLimit {
    if r.flag() {
        WeightLimit::Unlimited
    } else {
        WeightLimit::Limited(weight(r))
    }
}

fn origin_kind(r: &mut Rng) -> OriginKind {
    match r.below(4) {
        0 => OriginKind::Native,
        1 => OriginKind::SovereignAccount,
        2 => OriginKind::Superuser,
        _ => OriginKind::Xcm,
    }
}

fn xcm_error(r: &mut Rng) -> XcmError {
    use XcmError::*;
    let all = [
        Overflow,
        Unimplemented,
        UntrustedReserveLocation,
        UntrustedTeleportLocation,
        LocationFull,
        LocationNotInvertible,
        BadOrigin,
        InvalidLocation,
        AssetNotFound,
        FailedToTransactAsset(""),
        NotWithdrawable,
        LocationCannotHold,
        ExceedsMaxMessageSize,
        DestinationUnsupported,
        Transport(""),
        Unroutable,
        UnknownClaim,
        FailedToDecode,
        MaxWeightInvalid,
        NotHoldingFees,
        TooExpensive,
        Trap(r.u64()),
        ExpectationFalse,
        PalletNotFound,
        NameMismatch,
        VersionIncompatible,
        HoldingWouldOverflow,
        ExportError,
        ReanchorFailed,
        NoDeal,
        FeesNotMet,
        LockError,
        NoPermission,
        Unanchored,
        NotDepositable,
        TooManyAssets,
    ];
    all[r.below(all.len())].clone()
}

fn maybe_error_code(r: &mut Rng) -> MaybeErrorCode {
    let bytes = r.bytes(128);
    match r.below(3) {
        0 => MaybeErrorCode::Success,
        1 => MaybeErrorCode::Error(bytes.try_into().expect("at most 128 bytes")),
        _ => MaybeErrorCode::TruncatedError(bytes.try_into().expect("at most 128 bytes")),
    }
}

fn query_response_info(r: &mut Rng) -> QueryResponseInfo {
    QueryResponseInfo {
        destination: location(r),
        query_id: r.u64(),
        max_weight: weight(r),
    }
}

fn pallet_info(r: &mut Rng) -> PalletInfo {
    PalletInfo {
        index: r.u32(),
        name: r.bytes(48).try_into().expect("at most 48 bytes"),
        module_name: r.bytes(48).try_into().expect("at most 48 bytes"),
        major: r.u32(),
        minor: r.u32(),
        patch: r.u32(),
    }
}

fn response(r: &mut Rng, variant: usize) -> Response {
    match variant {
        0 => Response::Null,
        1 => Response::Assets(assets(r)),
        2 => Response::ExecutionResult(r.option(|r| (r.u32(), xcm_error(r)))),
        3 => Response::Version(r.u32()),
        4 => {
            let length = r.below(4);
            let pallets: Vec<_> = (0..length).map(|_| pallet_info(r)).collect();
            Response::PalletsInfo(pallets.try_into().expect("at most 64 pallets"))
        }
        _ => Response::DispatchResult(maybe_error_code(r)),
    }
}

fn program(r: &mut Rng, nesting: usize) -> Xcm<()> {
    if nesting > MAX_NESTING {
        return Xcm(vec![]);
    }
    let length = r.below(4);
    Xcm((0..length)
        .map(|_| {
            let variant = r.below(INSTRUCTION_VARIANTS);
            instruction(r, variant, nesting)
        })
        .collect())
}

/// `variant` is the wire index of the instruction.
fn instruction(r: &mut Rng, variant: usize, nesting: usize) -> Instruction<()> {
    use Instruction as I;
    match variant {
        0 => I::WithdrawAsset(assets(r)),
        1 => I::ReserveAssetDeposited(assets(r)),
        2 => I::ReceiveTeleportedAsset(assets(r)),
        3 => I::QueryResponse {
            query_id: r.u64(),
            response: {
                let v = r.below(RESPONSE_VARIANTS);
                response(r, v)
            },
            max_weight: weight(r),
            querier: r.option(location),
        },
        4 => I::TransferAsset {
            assets: assets(r),
            beneficiary: location(r),
        },
        5 => I::TransferReserveAsset {
            assets: assets(r),
            dest: location(r),
            xcm: program(r, nesting + 1),
        },
        6 => I::Transact {
            origin_kind: origin_kind(r),
            fallback_max_weight: r.option(weight),
            call: r.bytes(80).into(),
        },
        7 => I::HrmpNewChannelOpenRequest {
            sender: r.u32(),
            max_message_size: r.u32(),
            max_capacity: r.u32(),
        },
        8 => I::HrmpChannelAccepted { recipient: r.u32() },
        9 => I::HrmpChannelClosing {
            initiator: r.u32(),
            sender: r.u32(),
            recipient: r.u32(),
        },
        10 => I::ClearOrigin,
        11 => I::DescendOrigin(junctions(r)),
        12 => I::ReportError(query_response_info(r)),
        13 => I::DepositAsset {
            assets: asset_filter(r),
            beneficiary: location(r),
        },
        14 => I::DepositReserveAsset {
            assets: asset_filter(r),
            dest: location(r),
            xcm: program(r, nesting + 1),
        },
        15 => I::ExchangeAsset {
            give: asset_filter(r),
            want: assets(r),
            maximal: r.flag(),
        },
        16 => I::InitiateReserveWithdraw {
            assets: asset_filter(r),
            reserve: location(r),
            xcm: program(r, nesting + 1),
        },
        17 => I::InitiateTeleport {
            assets: asset_filter(r),
            dest: location(r),
            xcm: program(r, nesting + 1),
        },
        18 => I::ReportHolding {
            response_info: query_response_info(r),
            assets: asset_filter(r),
        },
        19 => I::BuyExecution {
            fees: asset(r),
            weight_limit: weight_limit(r),
        },
        20 => I::RefundSurplus,
        21 => I::SetErrorHandler(program(r, nesting + 1)),
        22 => I::SetAppendix(program(r, nesting + 1)),
        23 => I::ClearError,
        24 => I::ClaimAsset {
            assets: assets(r),
            ticket: location(r),
        },
        25 => I::Trap(r.u64()),
        26 => I::SubscribeVersion {
            query_id: r.u64(),
            max_response_weight: weight(r),
        },
        27 => I::UnsubscribeVersion,
        28 => I::BurnAsset(assets(r)),
        29 => I::ExpectAsset(assets(r)),
        30 => I::ExpectOrigin(r.option(location)),
        31 => I::ExpectError(r.option(|r| (r.u32(), xcm_error(r)))),
        32 => I::ExpectTransactStatus(maybe_error_code(r)),
        33 => I::QueryPallet {
            module_name: r.bytes(48),
            response_info: query_response_info(r),
        },
        34 => I::ExpectPallet {
            index: r.u32(),
            name: r.bytes(48),
            module_name: r.bytes(48),
            crate_major: r.u32(),
            min_crate_minor: r.u32(),
        },
        35 => I::ReportTransactStatus(query_response_info(r)),
        36 => I::ClearTransactStatus,
        37 => I::UniversalOrigin(any_junction(r)),
        38 => I::ExportMessage {
            network: any_network_id(r),
            destination: junctions(r),
            xcm: program(r, nesting + 1),
        },
        39 => I::LockAsset {
            asset: asset(r),
            unlocker: location(r),
        },
        40 => I::UnlockAsset {
            asset: asset(r),
            target: location(r),
        },
        41 => I::NoteUnlockable {
            asset: asset(r),
            owner: location(r),
        },
        42 => I::RequestUnlock {
            asset: asset(r),
            locker: location(r),
        },
        43 => I::SetFeesMode {
            jit_withdraw: r.flag(),
        },
        44 => I::SetTopic(r.array()),
        45 => I::ClearTopic,
        46 => I::AliasOrigin(location(r)),
        47 => I::UnpaidExecution {
            weight_limit: weight_limit(r),
            check_origin: r.option(location),
        },
        48 => I::PayFees { asset: asset(r) },
        49 => I::InitiateTransfer {
            destination: location(r),
            remote_fees: r.option(asset_transfer_filter),
            preserve_origin: r.flag(),
            assets: {
                let length = r.below(4);
                let filters: Vec<_> = (0..length).map(|_| asset_transfer_filter(r)).collect();
                filters.try_into().expect("at most 6 filters")
            },
            remote_xcm: program(r, nesting + 1),
        },
        50 => I::ExecuteWithOrigin {
            descendant_origin: r.option(junctions),
            xcm: program(r, nesting + 1),
        },
        _ => I::SetHints {
            hints: {
                let hints = if r.flag() {
                    vec![Hint::AssetClaimer {
                        location: location(r),
                    }]
                } else {
                    vec![]
                };
                hints.try_into().expect("at most one hint")
            },
        },
    }
}

macro_rules! fields {
    ($($field:expr),*) => {{
        #[allow(unused_mut)]
        let mut out = Vec::<u8>::new();
        $(out.extend($field.encode().encode());)*
        out
    }};
}

fn instruction_fields(value: &Instruction<()>) -> Vec<u8> {
    use Instruction as I;
    match value {
        I::WithdrawAsset(a)
        | I::ReserveAssetDeposited(a)
        | I::ReceiveTeleportedAsset(a)
        | I::BurnAsset(a)
        | I::ExpectAsset(a) => fields![a],
        I::QueryResponse {
            query_id,
            response,
            max_weight,
            querier,
        } => fields![query_id, response, max_weight, querier],
        I::TransferAsset {
            assets,
            beneficiary,
        } => fields![assets, beneficiary],
        I::TransferReserveAsset { assets, dest, xcm } => fields![assets, dest, xcm],
        I::Transact {
            origin_kind,
            fallback_max_weight,
            call,
        } => fields![origin_kind, fallback_max_weight, call],
        I::HrmpNewChannelOpenRequest {
            sender,
            max_message_size,
            max_capacity,
        } => fields![sender, max_message_size, max_capacity],
        I::HrmpChannelAccepted { recipient } => fields![recipient],
        I::HrmpChannelClosing {
            initiator,
            sender,
            recipient,
        } => fields![initiator, sender, recipient],
        I::ClearOrigin
        | I::RefundSurplus
        | I::ClearError
        | I::UnsubscribeVersion
        | I::ClearTransactStatus
        | I::ClearTopic => fields![],
        I::DescendOrigin(interior) => fields![interior],
        I::ReportError(info) | I::ReportTransactStatus(info) => fields![info],
        I::DepositAsset {
            assets,
            beneficiary,
        } => fields![assets, beneficiary],
        I::DepositReserveAsset { assets, dest, xcm } => fields![assets, dest, xcm],
        I::ExchangeAsset {
            give,
            want,
            maximal,
        } => fields![give, want, maximal],
        I::InitiateReserveWithdraw {
            assets,
            reserve,
            xcm,
        } => fields![assets, reserve, xcm],
        I::InitiateTeleport { assets, dest, xcm } => fields![assets, dest, xcm],
        I::ReportHolding {
            response_info,
            assets,
        } => fields![response_info, assets],
        I::BuyExecution { fees, weight_limit } => fields![fees, weight_limit],
        I::SetErrorHandler(xcm) | I::SetAppendix(xcm) => fields![xcm],
        I::ClaimAsset { assets, ticket } => fields![assets, ticket],
        I::Trap(code) => fields![code],
        I::SubscribeVersion {
            query_id,
            max_response_weight,
        } => fields![query_id, max_response_weight],
        I::ExpectOrigin(origin) => fields![origin],
        I::ExpectError(error) => fields![error],
        I::ExpectTransactStatus(status) => fields![status],
        I::QueryPallet {
            module_name,
            response_info,
        } => fields![module_name, response_info],
        I::ExpectPallet {
            index,
            name,
            module_name,
            crate_major,
            min_crate_minor,
        } => fields![index, name, module_name, crate_major, min_crate_minor],
        I::UniversalOrigin(junction) => fields![junction],
        I::ExportMessage {
            network,
            destination,
            xcm,
        } => fields![network, destination, xcm],
        I::LockAsset { asset, unlocker } => fields![asset, unlocker],
        I::UnlockAsset { asset, target } => fields![asset, target],
        I::NoteUnlockable { asset, owner } => fields![asset, owner],
        I::RequestUnlock { asset, locker } => fields![asset, locker],
        I::SetFeesMode { jit_withdraw } => fields![jit_withdraw],
        I::SetTopic(topic) => fields![topic],
        I::AliasOrigin(location) => fields![location],
        I::UnpaidExecution {
            weight_limit,
            check_origin,
        } => fields![weight_limit, check_origin],
        I::PayFees { asset } => fields![asset],
        I::InitiateTransfer {
            destination,
            remote_fees,
            preserve_origin,
            assets,
            remote_xcm,
        } => fields![
            destination,
            remote_fees,
            preserve_origin,
            assets,
            remote_xcm
        ],
        I::ExecuteWithOrigin {
            descendant_origin,
            xcm,
        } => fields![descendant_origin, xcm],
        I::SetHints { hints } => fields![hints],
    }
}

fn junction_fields(value: &Junction) -> Vec<u8> {
    use Junction as J;
    match value {
        J::Parachain(id) => fields![id],
        J::AccountId32 { network, id } => fields![network, id],
        J::AccountIndex64 { network, index } => fields![network, index],
        J::AccountKey20 { network, key } => fields![network, key],
        J::PalletInstance(instance) => fields![instance],
        J::GeneralIndex(index) => fields![index],
        J::GeneralKey { length, data } => fields![length, data],
        J::OnlyChild => fields![],
        J::Plurality { id, part } => fields![id, part],
        J::GlobalConsensus(network) => fields![network],
    }
}

fn network_id_fields(value: &NetworkId) -> Vec<u8> {
    use NetworkId as N;
    match value {
        N::ByGenesis(hash) => fields![hash],
        N::ByFork {
            block_number,
            block_hash,
        } => fields![block_number, block_hash],
        N::Ethereum { chain_id } => fields![chain_id],
        N::Polkadot | N::Kusama | N::BitcoinCore | N::BitcoinCash | N::PolkadotBulletin => {
            fields![]
        }
    }
}

fn response_fields(value: &Response) -> Vec<u8> {
    match value {
        Response::Null => fields![],
        Response::Assets(assets) => fields![assets],
        Response::ExecutionResult(result) => fields![result],
        Response::Version(version) => fields![version],
        Response::PalletsInfo(pallets) => fields![pallets],
        Response::DispatchResult(result) => fields![result],
    }
}

/// Encodes with the reference codec, checking that it decodes the result back to the same value.
fn encode_checked<T: Encode + Decode + PartialEq + core::fmt::Debug>(value: &T) -> Vec<u8> {
    let encoded = value.encode();
    // The same nesting limit that applies to a `VersionedXcm` received on chain.
    let decoded = T::decode_all_with_depth_limit(MAX_XCM_DECODE_DEPTH, &mut &encoded[..])
        .unwrap_or_else(|error| panic!("{value:?} does not decode: {error}"));
    assert_eq!(&decoded, value, "reference round-trip failed");
    encoded
}

struct Section {
    name: &'static str,
    encoded: Vec<Vec<u8>>,
    fields: Vec<Vec<u8>>,
}

fn section<T: Encode + Decode + PartialEq + core::fmt::Debug>(
    name: &'static str,
    count: usize,
    mut make: impl FnMut(usize) -> T,
    fields_of: impl Fn(&T) -> Vec<u8>,
) -> Section {
    let mut out = Section {
        name,
        encoded: Vec::new(),
        fields: Vec::new(),
    };
    for case in 0..count {
        // Values nested too deeply for the reference decoder are generated again.
        let value = loop {
            let candidate = make(case);
            let encoded = candidate.encode();
            if T::decode_all_with_depth_limit(MAX_XCM_DECODE_DEPTH, &mut &encoded[..]).is_ok() {
                break candidate;
            }
        };
        out.encoded.push(encode_checked(&value));
        out.fields.push(fields_of(&value));
    }
    out
}

fn json_array(items: &[Vec<u8>]) -> String {
    let quoted: Vec<_> = items
        .iter()
        .map(|item| format!("      \"0x{}\"", hex::encode(item)))
        .collect();
    format!("[\n{}\n    ]", quoted.join(",\n"))
}

/// Renders the fixtures as JSON. The same seed always gives the same output.
pub fn fixtures(seed: u64) -> String {
    let mut r = Rng(seed);
    let sections = [
        section(
            "instructions",
            INSTRUCTION_VARIANTS * CASES_PER_VARIANT,
            |case| instruction(&mut r, case / CASES_PER_VARIANT, 0),
            instruction_fields,
        ),
        section(
            "junctions",
            JUNCTION_VARIANTS * CASES_PER_VARIANT,
            |case| junction(&mut r, case / CASES_PER_VARIANT),
            junction_fields,
        ),
        section(
            "networkIds",
            NETWORK_VARIANTS * CASES_PER_VARIANT,
            |case| network_id(&mut r, case / CASES_PER_VARIANT),
            network_id_fields,
        ),
        section(
            "responses",
            RESPONSE_VARIANTS * CASES_PER_VARIANT,
            |case| response(&mut r, case / CASES_PER_VARIANT),
            response_fields,
        ),
        section("programs", PROGRAMS, |_| program(&mut r, 0), |_| Vec::new()),
    ];

    let body: Vec<_> = sections
        .iter()
        .map(|s| {
            format!(
                "  \"{}\": {{\n    \"encoded\": {},\n    \"fields\": {}\n  }}",
                s.name,
                json_array(&s.encoded),
                json_array(&s.fields)
            )
        })
        .collect();
    format!("{{\n  \"seed\": \"{seed}\",\n{}\n}}\n", body.join(",\n"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fixtures_are_reproducible() {
        assert_eq!(fixtures(DEFAULT_SEED), fixtures(DEFAULT_SEED));
    }
}
