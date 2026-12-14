// Handwritten functions appended to the generated `Location.sol`.
import {here} from "../Junctions/Junctions.sol";

/// @notice Creates a `Location` struct representing the parent location (i.e., one level up in the hierarchy).
/// @return A `Location` struct with `parents` set to 1 and an empty `interior`.
function parent() pure returns (Location memory) {
    return Location({parents: 1, interior: here()});
}
