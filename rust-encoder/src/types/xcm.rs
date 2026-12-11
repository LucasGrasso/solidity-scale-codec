use staging_xcm::{
    VersionedXcm,
    v5::{
        Asset, AssetFilter, AssetId, Instruction, Junction, Location, WeightLimit, WildAsset,
        WildFungibility, Xcm,
    },
};

use super::common::{Example, encode_example};

pub fn samples() -> Vec<Example> {
    let fee = || Asset::from((Location::parent(), 1_200_000_000u128));
    let beneficiary = Location::new(
        0,
        [Junction::AccountId32 {
            network: None,
            id: hex::decode("368e8759910dab756d344995f1d3c79374ca8f70066d3a709e48029f6bf0ee7e")
                .expect("hex")
                .try_into()
                .expect("32 bytes"),
        }],
    );
    vec![
        encode_example(
            "xcm_single_instruction",
            Xcm::<()>(vec![Instruction::ClearOrigin]),
        ),
        encode_example(
            "xcm_two_instructions",
            Xcm::<()>(vec![
                Instruction::ClearOrigin,
                Instruction::SetFeesMode { jit_withdraw: true },
            ]),
        ),
        // Withdraw, buy execution and deposit: a typical transfer.
        encode_example(
            "versioned_xcm_v5_transfer",
            VersionedXcm::<()>::V5(Xcm(vec![
                Instruction::WithdrawAsset(vec![fee()].into()),
                Instruction::BuyExecution {
                    fees: fee(),
                    weight_limit: WeightLimit::Unlimited,
                },
                Instruction::DepositAsset {
                    assets: AssetFilter::Wild(WildAsset::AllOf {
                        id: AssetId(Location::parent()),
                        fun: WildFungibility::Fungible,
                    }),
                    beneficiary,
                },
            ])),
        ),
    ]
}
