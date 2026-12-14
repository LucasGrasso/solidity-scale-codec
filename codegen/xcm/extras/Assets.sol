// Handwritten functions appended to the generated `Assets.sol`.

/// @notice Creates an `Assets` wrapper from a single `Asset`.
/// @param asset The asset to include.
/// @return An `Assets` struct containing one item.
function fromAsset(Asset memory asset) pure returns (Assets memory) {
    Asset[] memory items = new Asset[](1);
    items[0] = asset;
    return Assets({items: items});
}

/// @notice Creates an `Assets` wrapper from an asset array.
/// @param assets The assets to include.
/// @return An `Assets` struct containing `assets`.
function fromAssets(Asset[] memory assets) pure returns (Assets memory) {
    return Assets({items: assets});
}
