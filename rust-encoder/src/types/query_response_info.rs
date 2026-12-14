use staging_xcm::v5::{Location, QueryResponseInfo, Weight};

use super::common::{Example, encode_example};

pub fn samples() -> Vec<Example> {
    vec![encode_example(
        "query_response_info",
        QueryResponseInfo {
            destination: Location::parent(),
            query_id: 7,
            max_weight: Weight::from_parts(5, 11),
        },
    )]
}
