//! The limits polkadot-sdk enforces when decoding XCM, read from `staging-xcm` itself.
//! The Solidity code generator reads them from `codegen/xcm/limits.json`, which CI regenerates
//! with `cargo run --release --locked -- limits` and compares byte for byte.

use bounded_collections::Get;
use staging_xcm::v5::{
    HintNumVariants, MAX_ITEMS_IN_ASSETS, MaxAssetTransferFilters, MaxDispatchErrorLen,
    MaxPalletNameLen, MaxPalletsInfo,
};
use staging_xcm::{MAX_INSTRUCTIONS_TO_DECODE, MAX_XCM_DECODE_DEPTH};

/// Prints the limits as JSON, keyed by their name in `staging-xcm`.
pub fn print() {
    let limits: [(&str, u64); 8] = [
        ("MAX_XCM_DECODE_DEPTH", MAX_XCM_DECODE_DEPTH.into()),
        (
            "MAX_INSTRUCTIONS_TO_DECODE",
            MAX_INSTRUCTIONS_TO_DECODE.into(),
        ),
        ("MAX_ITEMS_IN_ASSETS", MAX_ITEMS_IN_ASSETS as u64),
        ("MaxPalletNameLen", MaxPalletNameLen::get().into()),
        ("MaxPalletsInfo", MaxPalletsInfo::get().into()),
        (
            "MaxAssetTransferFilters",
            MaxAssetTransferFilters::get().into(),
        ),
        ("MaxDispatchErrorLen", MaxDispatchErrorLen::get().into()),
        ("HintNumVariants", HintNumVariants::get().into()),
    ];
    println!("{{");
    for (i, (name, value)) in limits.iter().enumerate() {
        let comma = if i + 1 < limits.len() { "," } else { "" };
        println!("  \"{name}\": {value}{comma}");
    }
    println!("}}");
}
