// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev Memory array access without solc's bounds check (Panic 0x32). Every call site states
/// why its index is below the array length; nothing here checks it.
library LeanVmUnchecked {
    function at(uint256[] memory values, uint256 index) internal pure returns (uint256 value) {
        assembly ("memory-safe") {
            value := mload(add(add(values, 32), shl(5, index)))
        }
    }

    function put(uint256[] memory values, uint256 index, uint256 value) internal pure {
        assembly ("memory-safe") {
            mstore(add(add(values, 32), shl(5, index)), value)
        }
    }
}
