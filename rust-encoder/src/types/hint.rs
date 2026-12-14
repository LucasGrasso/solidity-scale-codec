use staging_xcm::v5::{Hint, Location};

use super::common::{Example, encode_example};

pub fn samples() -> Vec<Example> {
    vec![encode_example(
        "hint_asset_claimer",
        Hint::AssetClaimer {
            location: Location::parent(),
        },
    )]
}
