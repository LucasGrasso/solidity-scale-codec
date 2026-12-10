// Handwritten functions appended to the generated `Xcm.sol`.

/// @notice Creates an empty `Xcm` instance.
/// @return An `Xcm` value with no instructions.
function newXcm() pure returns (Xcm memory) {
    return Xcm({instructions: new Instruction[](0)});
}

/// @notice Creates an `Xcm` from an instruction array.
/// @param instructions The ordered instruction list.
/// @return An `Xcm` wrapper around `instructions`.
function fromInstructions(
    Instruction[] memory instructions
) pure returns (Xcm memory) {
    return Xcm({instructions: instructions});
}
