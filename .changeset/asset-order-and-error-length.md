---
"solidity-scale-codec": major
---

Two more decoding rules now match `polkadot-sdk`, so input that was previously accepted can revert:

- `Assets` lists must be sorted and deduplicated, by the same rule as `Assets::from_sorted_and_deduplicated` (`AssetsNotSortedAndDeduplicated`). `AssetsCodec.encode` still writes lists in the order given.
- `MaybeErrorCode` error data is limited to `MAX_DISPATCH_ERROR_LEN` (128) bytes when decoding, as it already was when building (`MaybeErrorCodeTooLong`).
