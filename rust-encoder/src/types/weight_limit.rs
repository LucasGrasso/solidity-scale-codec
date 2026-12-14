use staging_xcm::v5::{Weight, WeightLimit};

use super::common::{Example, encode_example};

pub fn samples() -> Vec<Example> {
    vec![
        encode_example("weight_limit_unlimited", WeightLimit::Unlimited),
        encode_example(
            "weight_limit_limited",
            WeightLimit::Limited(Weight::from_parts(12, 34)),
        ),
    ]
}
