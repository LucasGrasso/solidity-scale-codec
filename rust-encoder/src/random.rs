//! Seeded random XCM v5 values for the differential tests in `test/Xcm/Differential*.t.sol`.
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
const ASSET_PAIRS: usize = 1200;
const INSTRUCTION_VARIANTS: usize = 52;
const JUNCTION_VARIANTS: usize = 10;
const NETWORK_VARIANTS: usize = 8;
const RESPONSE_VARIANTS: usize = 6;
const XCM_ERROR_VARIANTS: usize = 41;
const ASSET_INSTANCE_VARIANTS: usize = 6;
const WILD_ASSET_VARIANTS: usize = 4;
const ASSET_TRANSFER_FILTER_VARIANTS: usize = 3;
const BODY_ID_VARIANTS: usize = 10;
const BODY_PART_VARIANTS: usize = 5;
/// Nesting below the outermost program. Kept small so that cases stay within decoding limits.
const MAX_NESTING: usize = 2;

/// SplitMix64: tiny, and stable across dependency upgrades, so the fixtures are reproducible.
struct Rng {
    state: u64,
    draws: u64,
    /// Replaces the result of one draw, given by its index, to make a near copy of a value.
    altered: Option<(u64, u64)>,
}

impl Rng {
    fn new(seed: u64) -> Self {
        Rng {
            state: seed,
            draws: 0,
            altered: None,
        }
    }

    fn next(&mut self) -> u64 {
        self.state = self.state.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.state;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        z ^= z >> 31;
        if let Some((index, salt)) = self.altered {
            if index == self.draws {
                z ^= salt;
            }
        }
        self.draws += 1;
        z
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
    let variant = r.below(BODY_ID_VARIANTS);
    body_id_of(r, variant)
}

fn body_id_of(r: &mut Rng, variant: usize) -> BodyId {
    match variant {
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
    let variant = r.below(BODY_PART_VARIANTS);
    body_part_of(r, variant)
}

fn body_part_of(r: &mut Rng, variant: usize) -> BodyPart {
    match variant {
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
    let variant = r.below(ASSET_INSTANCE_VARIANTS);
    asset_instance_of(r, variant)
}

fn asset_instance_of(r: &mut Rng, variant: usize) -> AssetInstance {
    match variant {
        0 => AssetInstance::Undefined,
        1 => AssetInstance::Index(r.u128()),
        2 => AssetInstance::Array4(r.array()),
        3 => AssetInstance::Array8(r.array()),
        4 => AssetInstance::Array16(r.array()),
        _ => AssetInstance::Array32(r.array()),
    }
}

fn fungibility_of(r: &mut Rng, variant: usize) -> Fungibility {
    match variant {
        // A fungible amount of zero is invalid.
        0 => Fungibility::Fungible(r.u128().max(1)),
        _ => Fungibility::NonFungible(asset_instance(r)),
    }
}

fn asset(r: &mut Rng) -> Asset {
    let id = AssetId(location(r));
    let variant = if r.flag() { 0 } else { 1 };
    let fun = fungibility_of(r, variant);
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

fn wild_asset_of(r: &mut Rng, variant: usize) -> WildAsset {
    match variant {
        0 => WildAsset::All,
        1 => WildAsset::AllOf {
            id: AssetId(location(r)),
            fun: wild_fungibility(r),
        },
        2 => WildAsset::AllCounted(r.u32()),
        _ => WildAsset::AllOfCounted {
            id: AssetId(location(r)),
            fun: wild_fungibility(r),
            count: r.u32(),
        },
    }
}

fn asset_filter_of(r: &mut Rng, variant: usize) -> AssetFilter {
    match variant {
        0 => AssetFilter::Definite(assets(r)),
        _ => {
            let wild = r.below(WILD_ASSET_VARIANTS);
            AssetFilter::Wild(wild_asset_of(r, wild))
        }
    }
}

fn asset_filter(r: &mut Rng) -> AssetFilter {
    // Wild filters have four kinds, so they are drawn more often.
    let variant = usize::from(r.below(5) != 0);
    asset_filter_of(r, variant)
}

fn asset_transfer_filter(r: &mut Rng) -> AssetTransferFilter {
    let variant = r.below(ASSET_TRANSFER_FILTER_VARIANTS);
    asset_transfer_filter_of(r, variant)
}

fn asset_transfer_filter_of(r: &mut Rng, variant: usize) -> AssetTransferFilter {
    match variant {
        0 => AssetTransferFilter::Teleport(asset_filter(r)),
        1 => AssetTransferFilter::ReserveDeposit(asset_filter(r)),
        _ => AssetTransferFilter::ReserveWithdraw(asset_filter(r)),
    }
}

fn weight(r: &mut Rng) -> Weight {
    Weight::from_parts(r.u64(), r.u64())
}

fn weight_limit(r: &mut Rng) -> WeightLimit {
    let variant = r.below(2);
    weight_limit_of(r, variant)
}

fn weight_limit_of(r: &mut Rng, variant: usize) -> WeightLimit {
    match variant {
        0 => WeightLimit::Unlimited,
        _ => WeightLimit::Limited(weight(r)),
    }
}

fn hint(r: &mut Rng) -> Hint {
    Hint::AssetClaimer {
        location: location(r),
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
    let variant = r.below(XCM_ERROR_VARIANTS);
    xcm_error_of(r, variant)
}

/// `variant` is the wire index. The last five have no explicit index in the Rust definition, so
/// they follow `TooManyAssets` (35).
fn xcm_error_of(r: &mut Rng, variant: usize) -> XcmError {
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
        UnhandledXcmVersion,
        WeightLimitReached(weight(r)),
        Barrier,
        WeightNotComputable,
        ExceedsStackLimit,
    ];
    assert_eq!(all.len(), XCM_ERROR_VARIANTS);
    let error = all[variant].clone();
    assert_eq!(
        error.encode()[0] as usize,
        variant,
        "{error:?} is not at index {variant}"
    );
    error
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
                let hints = if r.flag() { vec![hint(r)] } else { vec![] };
                hints.try_into().expect("at most one hint")
            },
        },
    }
}

// ===== Asset ordering =====
//
// Independent random assets almost never share a path, so they would barely exercise the ordering
// rule. These come from a tiny domain, where pairs often differ in a single field. The numbers are
// chosen so that comparing little-endian or compact bytes would give a different order than
// comparing values.

const NEARBY_NUMBERS: [u32; 6] = [1, 2, 255, 256, 16_384, 1 << 30];

fn nearby(r: &mut Rng) -> u32 {
    NEARBY_NUMBERS[r.below(NEARBY_NUMBERS.len())]
}

fn nearby_bytes<const N: usize>(r: &mut Rng) -> [u8; N] {
    // Only the ends vary. Opposite changes to them show that the first byte takes precedence.
    let mut out = [0; N];
    out[0] = r.below(2) as u8;
    out[N - 1] = r.below(2) as u8;
    out
}

fn nearby_network(r: &mut Rng) -> NetworkId {
    match r.below(5) {
        0 => NetworkId::ByGenesis(nearby_bytes(r)),
        1 => NetworkId::ByFork {
            block_number: nearby(r).into(),
            block_hash: nearby_bytes(r),
        },
        2 => NetworkId::Ethereum {
            chain_id: nearby(r).into(),
        },
        3 => NetworkId::Polkadot,
        _ => NetworkId::PolkadotBulletin,
    }
}

fn nearby_body_part(r: &mut Rng) -> BodyPart {
    let (nom, denom) = (nearby(r), nearby(r));
    match r.below(5) {
        0 => BodyPart::Voice,
        1 => BodyPart::Members { count: nom },
        2 => BodyPart::Fraction { nom, denom },
        3 => BodyPart::AtLeastProportion { nom, denom },
        _ => BodyPart::MoreThanProportion { nom, denom },
    }
}

fn nearby_junction(r: &mut Rng, variant: usize) -> Junction {
    match variant {
        0 => Junction::Parachain(nearby(r)),
        1 => Junction::AccountId32 {
            network: r.option(nearby_network),
            id: nearby_bytes(r),
        },
        2 => Junction::AccountIndex64 {
            network: r.option(nearby_network),
            index: nearby(r).into(),
        },
        3 => Junction::AccountKey20 {
            network: r.option(nearby_network),
            key: nearby_bytes(r),
        },
        4 => Junction::PalletInstance(r.below(3) as u8),
        5 => Junction::GeneralIndex(nearby(r).into()),
        6 => Junction::GeneralKey {
            length: 1 + r.below(2) as u8,
            data: nearby_bytes(r),
        },
        7 => Junction::OnlyChild,
        8 => Junction::Plurality {
            id: match r.below(3) {
                0 => BodyId::Moniker(nearby_bytes(r)),
                1 => BodyId::Index(nearby(r)),
                _ => BodyId::Unit,
            },
            part: nearby_body_part(r),
        },
        _ => Junction::GlobalConsensus(nearby_network(r)),
    }
}

fn nearby_fungibility(r: &mut Rng) -> Fungibility {
    if r.flag() {
        return Fungibility::Fungible(nearby(r).into());
    }
    Fungibility::NonFungible(match r.below(6) {
        0 => AssetInstance::Undefined,
        1 => AssetInstance::Index(nearby(r).into()),
        2 => AssetInstance::Array4(nearby_bytes(r)),
        3 => AssetInstance::Array8(nearby_bytes(r)),
        4 => AssetInstance::Array16(nearby_bytes(r)),
        _ => AssetInstance::Array32(nearby_bytes(r)),
    })
}

/// A location, usually with one junction of the given variant, so that its fields decide the order.
fn nearby_location(r: &mut Rng, variant: usize) -> Location {
    let mut path = Junctions::Here;
    let length = [0, 1, 1, 1, 1, 1, 1, 2][r.below(8)];
    for _ in 0..length {
        path.push(nearby_junction(r, variant)).expect("short path");
    }
    Location::new(u8::from(r.below(8) == 0), path)
}

/// Builds the same value twice, the second time with one random choice altered. The two usually
/// differ in a single field, which then decides their order.
fn near_copies<T>(r: &mut Rng, make: impl Fn(&mut Rng) -> T) -> (T, T) {
    let seed = r.next();
    let mut original = Rng::new(seed);
    let first = make(&mut original);
    let mut copy = Rng::new(seed);
    // A salt that is not a multiple of small bounds, so that the altered choice usually changes.
    copy.altered = Some((r.next() % original.draws.max(1), r.next()));
    (first, make(&mut copy))
}

fn asset_pair(r: &mut Rng, variant: usize) -> [Asset; 2] {
    let (first_location, second_location) = match r.below(4) {
        // Unrelated paths, often with different kinds of junction.
        0 => {
            let other = r.below(JUNCTION_VARIANTS);
            (nearby_location(r, variant), nearby_location(r, other))
        }
        // The same ID, which has rules of its own.
        1 => {
            let location = nearby_location(r, variant);
            (location.clone(), location)
        }
        _ => near_copies(r, |r| nearby_location(r, variant)),
    };
    let (first_fun, second_fun) = if r.flag() {
        near_copies(r, nearby_fungibility)
    } else {
        (nearby_fungibility(r), nearby_fungibility(r))
    };
    [
        Asset {
            id: AssetId(first_location),
            fun: first_fun,
        },
        Asset {
            id: AssetId(second_location),
            fun: second_fun,
        },
    ]
}

// Random pairs cannot be relied on to isolate every field, so these lists do it by construction.
// In each tuple the two values differ in what is being compared, and the first orders lower.
// Numbers are 1 and 256, whose little-endian bytes sort the other way round. Where there are two
// fields, they change in opposite directions, which shows that the first one takes precedence.

/// `[1, 0, .., 0]` orders above `[0, .., 0, 1]`.
fn ends<const N: usize>(first: u8, last: u8) -> [u8; N] {
    let mut out = [0; N];
    out[0] = first;
    out[N - 1] = last;
    out
}

fn ordered_networks() -> Vec<(NetworkId, NetworkId)> {
    use NetworkId::*;
    let fork = |block_number, block_hash| ByFork {
        block_number,
        block_hash,
    };
    vec![
        (ByGenesis(ends(0, 1)), ByGenesis(ends(1, 0))),
        (fork(1, ends(1, 0)), fork(256, ends(0, 1))),
        (fork(1, ends(0, 1)), fork(1, ends(1, 0))),
        (Ethereum { chain_id: 1 }, Ethereum { chain_id: 256 }),
        (ByGenesis([0xff; 32]), fork(0, [0; 32])),
        (fork(256, [0xff; 32]), Polkadot),
        (Kusama, Ethereum { chain_id: 0 }),
        (Ethereum { chain_id: 256 }, BitcoinCore),
        (BitcoinCash, PolkadotBulletin),
    ]
}

fn ordered_body_parts() -> Vec<(BodyPart, BodyPart)> {
    use BodyPart::*;
    let fraction = |nom, denom| Fraction { nom, denom };
    let at_least = |nom, denom| AtLeastProportion { nom, denom };
    let more_than = |nom, denom| MoreThanProportion { nom, denom };
    vec![
        (Members { count: 1 }, Members { count: 256 }),
        (fraction(1, 256), fraction(256, 1)),
        (fraction(1, 1), fraction(1, 256)),
        (at_least(1, 256), at_least(256, 1)),
        (at_least(1, 1), at_least(1, 256)),
        (more_than(1, 256), more_than(256, 1)),
        (more_than(1, 1), more_than(1, 256)),
        (Voice, Members { count: 0 }),
    ]
}

fn ordered_junctions() -> Vec<(Junction, Junction)> {
    use Junction::*;
    let id32 = |network, id| AccountId32 { network, id };
    let index64 = |network, index| AccountIndex64 { network, index };
    let key20 = |network, key| AccountKey20 { network, key };
    let general_key = |length, data| GeneralKey { length, data };
    let plurality = |id, part| Plurality { id, part };
    let low = Some(NetworkId::Polkadot);
    let high = Some(NetworkId::Kusama);

    let mut pairs = vec![
        (Parachain(1), Parachain(256)),
        (id32(low, ends(1, 0)), id32(high, ends(0, 1))),
        (id32(None, ends(1, 0)), id32(low, ends(0, 1))),
        (id32(low, ends(0, 1)), id32(low, ends(1, 0))),
        (index64(low, 256), index64(high, 1)),
        (index64(None, 256), index64(low, 1)),
        (index64(low, 1), index64(low, 256)),
        (key20(low, ends(1, 0)), key20(high, ends(0, 1))),
        (key20(None, ends(1, 0)), key20(low, ends(0, 1))),
        (key20(low, ends(0, 1)), key20(low, ends(1, 0))),
        (PalletInstance(1), PalletInstance(2)),
        (GeneralIndex(1), GeneralIndex(256)),
        (general_key(1, ends(1, 0)), general_key(2, ends(0, 1))),
        (general_key(1, ends(0, 1)), general_key(1, ends(1, 0))),
        (
            plurality(BodyId::Moniker(ends(0, 1)), BodyPart::Voice),
            plurality(BodyId::Moniker(ends(1, 0)), BodyPart::Voice),
        ),
        (
            plurality(BodyId::Index(1), BodyPart::Voice),
            plurality(BodyId::Index(256), BodyPart::Voice),
        ),
        (
            plurality(BodyId::Unit, BodyPart::Members { count: 1 }),
            plurality(BodyId::Executive, BodyPart::Voice),
        ),
        // Different kinds of junction order by kind.
        (Parachain(256), PalletInstance(0)),
    ];
    pairs.extend(
        ordered_body_parts()
            .into_iter()
            .map(|(a, b)| (plurality(BodyId::Unit, a), plurality(BodyId::Unit, b))),
    );
    for (a, b) in ordered_networks() {
        pairs.push((GlobalConsensus(a), GlobalConsensus(b)));
        pairs.push((id32(Some(a), ends(1, 0)), id32(Some(b), ends(0, 1))));
        pairs.push((index64(Some(a), 256), index64(Some(b), 1)));
        pairs.push((key20(Some(a), ends(1, 0)), key20(Some(b), ends(0, 1))));
    }
    pairs
}

fn ordered_instances() -> Vec<(AssetInstance, AssetInstance)> {
    use AssetInstance::*;
    vec![
        (Index(1), Index(256)),
        (Array4(ends(0, 1)), Array4(ends(1, 0))),
        (Array8(ends(0, 1)), Array8(ends(1, 0))),
        (Array16(ends(0, 1)), Array16(ends(1, 0))),
        (Array32(ends(0, 1)), Array32(ends(1, 0))),
        (Undefined, Index(0)),
        (Index(256), Array4([0; 4])),
    ]
}

fn ordered_assets() -> Vec<(Asset, Asset)> {
    let asset = |parents, path: Junctions, fun| Asset {
        id: AssetId(Location::new(parents, path)),
        fun,
    };
    let one = || Fungibility::Fungible(1);
    let path = |junctions: &[Junction]| {
        let mut path = Junctions::Here;
        for junction in junctions {
            path.push(*junction).expect("short path");
        }
        path
    };
    let mut pairs = Vec::new();
    // Fungible assets are accepted exactly when their IDs increase.
    for (a, b) in ordered_junctions() {
        pairs.push((asset(0, path(&[a]), one()), asset(0, path(&[b]), one())));
    }
    let (low, high) = (Junction::Parachain(1), Junction::Parachain(256));
    pairs.push((
        asset(0, path(&[high]), one()),
        asset(1, path(&[low]), one()),
    ));
    pairs.push((
        asset(0, path(&[high]), one()),
        asset(0, path(&[low, low]), one()),
    ));
    pairs.push((
        asset(0, path(&[low, high]), one()),
        asset(0, path(&[high, low]), one()),
    ));
    pairs.push((
        asset(0, path(&[low, low]), one()),
        asset(0, path(&[low, high]), one()),
    ));
    // Non-fungibles with the same ID are ordered by instance.
    for (a, b) in ordered_instances() {
        pairs.push((
            asset(0, Junctions::Here, Fungibility::NonFungible(a)),
            asset(0, Junctions::Here, Fungibility::NonFungible(b)),
        ));
    }
    pairs
}

/// Two-element lists as sent on the wire, in any order. The "fields" entry of each is the
/// reference verdict: whether the list decodes.
fn asset_lists(r: &mut Rng) -> Section {
    let mut out = Section {
        name: "assetLists",
        encoded: Vec::new(),
        fields: Vec::new(),
    };
    // Every pair from the fixed table, in both orders.
    let mut lists: Vec<[Asset; 2]> = ordered_assets()
        .into_iter()
        .flat_map(|(a, b)| [[a.clone(), b.clone()], [b, a]])
        .collect();
    lists.extend((0..ASSET_PAIRS).map(|case| asset_pair(r, case % JUNCTION_VARIANTS)));
    for pair in lists {
        // A `Vec` has the same encoding as `Assets`, but keeps the given order.
        let encoded = pair.to_vec().encode();
        let accepted = Assets::decode(&mut &encoded[..]).is_ok();
        out.encoded.push(encoded);
        out.fields.push(vec![u8::from(accepted)]);
    }
    out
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

fn asset_instance_fields(value: &AssetInstance) -> Vec<u8> {
    use AssetInstance as A;
    match value {
        A::Undefined => fields![],
        A::Index(index) => fields![index],
        A::Array4(bytes) => fields![bytes],
        A::Array8(bytes) => fields![bytes],
        A::Array16(bytes) => fields![bytes],
        A::Array32(bytes) => fields![bytes],
    }
}

fn fungibility_fields(value: &Fungibility) -> Vec<u8> {
    match value {
        Fungibility::Fungible(amount) => fields![amount],
        Fungibility::NonFungible(instance) => fields![instance],
    }
}

fn wild_asset_fields(value: &WildAsset) -> Vec<u8> {
    use WildAsset as W;
    match value {
        W::All => fields![],
        W::AllOf { id, fun } => fields![id, fun],
        W::AllCounted(count) => fields![count],
        W::AllOfCounted { id, fun, count } => fields![id, fun, count],
    }
}

fn asset_filter_fields(value: &AssetFilter) -> Vec<u8> {
    match value {
        AssetFilter::Definite(assets) => fields![assets],
        AssetFilter::Wild(wild) => fields![wild],
    }
}

fn asset_transfer_filter_fields(value: &AssetTransferFilter) -> Vec<u8> {
    use AssetTransferFilter as T;
    match value {
        T::Teleport(filter) | T::ReserveDeposit(filter) | T::ReserveWithdraw(filter) => {
            fields![filter]
        }
    }
}

fn body_id_fields(value: &BodyId) -> Vec<u8> {
    match value {
        BodyId::Moniker(name) => fields![name],
        BodyId::Index(index) => fields![index],
        _ => fields![],
    }
}

fn body_part_fields(value: &BodyPart) -> Vec<u8> {
    use BodyPart as B;
    match value {
        B::Voice => fields![],
        B::Members { count } => fields![count],
        B::Fraction { nom, denom }
        | B::AtLeastProportion { nom, denom }
        | B::MoreThanProportion { nom, denom } => fields![nom, denom],
    }
}

fn hint_fields(value: &Hint) -> Vec<u8> {
    match value {
        Hint::AssetClaimer { location } => fields![location],
    }
}

fn weight_limit_fields(value: &WeightLimit) -> Vec<u8> {
    match value {
        WeightLimit::Unlimited => fields![],
        WeightLimit::Limited(weight) => fields![weight],
    }
}

fn xcm_error_fields(value: &XcmError) -> Vec<u8> {
    match value {
        XcmError::Trap(code) => fields![code],
        XcmError::WeightLimitReached(weight) => fields![weight],
        _ => fields![],
    }
}

// ===== Limits and depth, decided by the reference decoder =====
//
// Each case is a program and the reference verdict: whether `Xcm` decodes with the depth limit
// that applies on chain. The "fields" entry is `[accepted, label]`, where the label names the case
// so that the Solidity test can expect the right error.

fn x1() -> Junctions {
    Junctions::from([Junction::Parachain(1)])
}

fn here_asset(index: u32) -> Asset {
    Asset {
        id: AssetId(Location::new(0, [Junction::Parachain(index)])),
        fun: Fungibility::Fungible(1),
    }
}

fn verdict(program: &[u8]) -> bool {
    Xcm::<()>::decode_all_with_depth_limit(MAX_XCM_DECODE_DEPTH, &mut &program[..]).is_ok()
}

/// A program of one instruction, given as its encoding.
fn single(instruction: Vec<u8>) -> Vec<u8> {
    let mut out = parity_scale_codec::Compact(1u32).encode();
    out.extend(instruction);
    out
}

/// List limits that the Rust types enforce only when decoding, at the limit and one above.
/// Labels: 0 `MAX_ITEMS_IN_ASSETS`, 1 `MaxAssetTransferFilters`, 2 `HintNumVariants`.
fn limit_cases() -> Section {
    let mut out = Section {
        name: "limits",
        encoded: Vec::new(),
        fields: Vec::new(),
    };
    let mut push = |label: u8, program: Vec<u8>, expected: bool| {
        let accepted = verdict(&program);
        assert_eq!(
            accepted, expected,
            "limit case {label} has an unexpected verdict"
        );
        out.encoded.push(program);
        out.fields.push(vec![u8::from(accepted), label]);
    };
    let max_assets = staging_xcm::v5::MAX_ITEMS_IN_ASSETS;
    for count in [max_assets - 1, max_assets, max_assets + 1] {
        // A `Vec` encodes as `Assets` does, without its bound. Distinct, sorted IDs.
        let list: Vec<Asset> = (0..count as u32).map(here_asset).collect();
        let program = single([vec![0u8], list.encode()].concat());
        push(0, program, count <= max_assets);
    }
    let max_filters =
        <staging_xcm::v5::MaxAssetTransferFilters as bounded_collections::Get<u32>>::get();
    for count in [max_filters, max_filters + 1] {
        let filters: Vec<AssetTransferFilter> = (0..count)
            .map(|_| AssetTransferFilter::Teleport(AssetFilter::Wild(WildAsset::All)))
            .collect();
        let instruction = [
            vec![49u8],
            Location::parent().encode(),
            None::<AssetTransferFilter>.encode(),
            false.encode(),
            filters.encode(),
            Xcm::<()>(vec![]).encode(),
        ]
        .concat();
        push(1, single(instruction), count <= max_filters);
    }
    let max_hints = <staging_xcm::v5::HintNumVariants as bounded_collections::Get<u32>>::get();
    for count in [max_hints, max_hints + 1] {
        let hints: Vec<Hint> = (0..count)
            .map(|_| Hint::AssetClaimer {
                location: Location::here(),
            })
            .collect();
        push(
            2,
            single([vec![51u8], hints.encode()].concat()),
            count <= max_hints,
        );
    }
    out
}

/// `DescendOrigin(X1(GeneralKey { length, .. }))` with lengths in and outside 1 to 32. The reference
/// decodes any `length`; the Solidity library rejects lengths outside 1 to 32 (see `rules.json`).
fn general_key_cases() -> Section {
    let mut out = Section {
        name: "generalKeys",
        encoded: Vec::new(),
        fields: Vec::new(),
    };
    for length in [0u8, 1, 31, 32, 33, 255] {
        let key = Junction::GeneralKey {
            length,
            data: [0xab; 32],
        };
        let program = Xcm::<()>(vec![Instruction::DescendOrigin([key].into())]).encode();
        let accepted = verdict(&program);
        assert!(accepted, "the reference accepts any GeneralKey length");
        out.encoded.push(program);
        out.fields.push(vec![u8::from(accepted), length]);
    }
    out
}

/// Instructions that add decoding levels in different ways, each holding no program.
fn depth_leaves() -> Vec<Instruction<()>> {
    use Instruction as I;
    let asset = here_asset(1);
    let location = Location::new(0, x1());
    let wild = AssetFilter::Wild(WildAsset::AllOf {
        id: AssetId(location.clone()),
        fun: WildFungibility::Fungible,
    });
    vec![
        I::ClearOrigin,
        I::DescendOrigin(x1()),
        I::WithdrawAsset(vec![asset.clone()].into()),
        I::SetHints {
            hints: vec![Hint::AssetClaimer {
                location: location.clone(),
            }]
            .try_into()
            .expect("one hint"),
        },
        I::InitiateTransfer {
            destination: Location::here(),
            remote_fees: Some(AssetTransferFilter::Teleport(wild.clone())),
            preserve_origin: false,
            assets: Default::default(),
            remote_xcm: Xcm(vec![]),
        },
        I::InitiateTransfer {
            destination: Location::here(),
            remote_fees: None,
            preserve_origin: false,
            assets: vec![AssetTransferFilter::ReserveDeposit(AssetFilter::Definite(
                vec![asset.clone()].into(),
            ))]
            .try_into()
            .expect("one filter"),
            remote_xcm: Xcm(vec![]),
        },
        I::ExecuteWithOrigin {
            descendant_origin: Some(x1()),
            xcm: Xcm(vec![]),
        },
        I::ExportMessage {
            network: NetworkId::Polkadot,
            destination: x1(),
            xcm: Xcm(vec![]),
        },
        I::DepositAsset {
            assets: wild.clone(),
            beneficiary: location.clone(),
        },
        I::QueryResponse {
            query_id: 0,
            response: Response::Assets(vec![asset.clone()].into()),
            max_weight: Weight::zero(),
            querier: Some(location.clone()),
        },
        I::QueryResponse {
            query_id: 0,
            response: Response::PalletsInfo(Default::default()),
            max_weight: Weight::zero(),
            querier: None,
        },
        I::ExpectOrigin(Some(location.clone())),
        I::UnpaidExecution {
            weight_limit: WeightLimit::Unlimited,
            check_origin: Some(location.clone()),
        },
        I::BuyExecution {
            fees: asset.clone(),
            weight_limit: WeightLimit::Unlimited,
        },
        I::ExchangeAsset {
            give: AssetFilter::Definite(vec![asset.clone()].into()),
            want: vec![asset].into(),
            maximal: false,
        },
        I::UniversalOrigin(Junction::Plurality {
            id: BodyId::Unit,
            part: BodyPart::Voice,
        }),
        I::ReportError(QueryResponseInfo {
            destination: location.clone(),
            query_id: 0,
            max_weight: Weight::zero(),
        }),
        I::ReportHolding {
            response_info: QueryResponseInfo {
                destination: Location::here(),
                query_id: 0,
                max_weight: Weight::zero(),
            },
            assets: wild,
        },
    ]
}

/// Instructions that hold a program, wrapping `inner`.
fn depth_wrappers() -> Vec<fn(Xcm<()>) -> Instruction<()>> {
    use Instruction as I;
    vec![
        I::SetAppendix,
        I::SetErrorHandler,
        |xcm| I::ExecuteWithOrigin {
            descendant_origin: Some(x1()),
            xcm,
        },
        |xcm| I::ExecuteWithOrigin {
            descendant_origin: None,
            xcm,
        },
        |xcm| I::ExportMessage {
            network: NetworkId::Polkadot,
            destination: Junctions::Here,
            xcm,
        },
        |remote_xcm| I::InitiateTransfer {
            destination: Location::here(),
            remote_fees: None,
            preserve_origin: false,
            assets: Default::default(),
            remote_xcm,
        },
        |xcm| I::TransferReserveAsset {
            assets: Assets::new(),
            dest: Location::here(),
            xcm,
        },
        |xcm| I::DepositReserveAsset {
            assets: AssetFilter::Wild(WildAsset::All),
            dest: Location::here(),
            xcm,
        },
        |xcm| I::InitiateReserveWithdraw {
            assets: AssetFilter::Wild(WildAsset::All),
            reserve: Location::here(),
            xcm,
        },
        |xcm| I::InitiateTeleport {
            assets: AssetFilter::Wild(WildAsset::All),
            dest: Location::here(),
            xcm,
        },
    ]
}

/// Programs around the depth limit: each leaf nested in `levels` `SetAppendix`es, and each wrapper
/// nested in itself around `ClearOrigin`. Labels number the shapes: leaves first, then wrappers.
/// Every shape is checked to switch from accepted to rejected exactly once.
fn depth_cases() -> Section {
    let mut out = Section {
        name: "depth",
        encoded: Vec::new(),
        fields: Vec::new(),
    };
    let leaves = depth_leaves();
    let wrappers = depth_wrappers();
    let mut shapes: Vec<Box<dyn Fn(usize) -> Xcm<()>>> = Vec::new();
    for leaf in leaves {
        shapes.push(Box::new(move |levels| {
            let mut program = Xcm(vec![leaf.clone()]);
            for _ in 0..levels {
                program = Xcm(vec![Instruction::SetAppendix(program)]);
            }
            program
        }));
    }
    for wrap in wrappers {
        shapes.push(Box::new(move |levels| {
            let mut program = Xcm(vec![Instruction::ClearOrigin]);
            for _ in 0..levels {
                program = Xcm(vec![wrap(program)]);
            }
            program
        }));
    }
    for (label, shape) in shapes.iter().enumerate() {
        let mut previous = true;
        let mut switched = false;
        for levels in 0..=(MAX_XCM_DECODE_DEPTH as usize + 1) {
            let program = shape(levels).encode();
            let accepted = verdict(&program);
            assert!(
                previous || !accepted,
                "shape {label} is accepted again at {levels}"
            );
            switched |= previous && !accepted;
            previous = accepted;
            out.encoded.push(program);
            out.fields.push(vec![u8::from(accepted), label as u8]);
        }
        assert!(switched, "shape {label} is never rejected");
    }
    out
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
    let mut r = Rng::new(seed);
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
        asset_lists(&mut r),
        section(
            "xcmErrors",
            XCM_ERROR_VARIANTS * CASES_PER_VARIANT,
            |case| xcm_error_of(&mut r, case / CASES_PER_VARIANT),
            xcm_error_fields,
        ),
        section(
            "assetInstances",
            ASSET_INSTANCE_VARIANTS * CASES_PER_VARIANT,
            |case| asset_instance_of(&mut r, case / CASES_PER_VARIANT),
            asset_instance_fields,
        ),
        section(
            "fungibilities",
            2 * CASES_PER_VARIANT,
            |case| fungibility_of(&mut r, case / CASES_PER_VARIANT),
            fungibility_fields,
        ),
        section(
            "wildAssets",
            WILD_ASSET_VARIANTS * CASES_PER_VARIANT,
            |case| wild_asset_of(&mut r, case / CASES_PER_VARIANT),
            wild_asset_fields,
        ),
        section(
            "assetFilters",
            2 * CASES_PER_VARIANT,
            |case| asset_filter_of(&mut r, case / CASES_PER_VARIANT),
            asset_filter_fields,
        ),
        section(
            "assetTransferFilters",
            ASSET_TRANSFER_FILTER_VARIANTS * CASES_PER_VARIANT,
            |case| asset_transfer_filter_of(&mut r, case / CASES_PER_VARIANT),
            asset_transfer_filter_fields,
        ),
        section(
            "bodyIds",
            BODY_ID_VARIANTS * CASES_PER_VARIANT,
            |case| body_id_of(&mut r, case / CASES_PER_VARIANT),
            body_id_fields,
        ),
        section(
            "bodyParts",
            BODY_PART_VARIANTS * CASES_PER_VARIANT,
            |case| body_part_of(&mut r, case / CASES_PER_VARIANT),
            body_part_fields,
        ),
        section("hints", CASES_PER_VARIANT, |_| hint(&mut r), hint_fields),
        section(
            "weightLimits",
            2 * CASES_PER_VARIANT,
            |case| weight_limit_of(&mut r, case / CASES_PER_VARIANT),
            weight_limit_fields,
        ),
        limit_cases(),
        depth_cases(),
        general_key_cases(),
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
