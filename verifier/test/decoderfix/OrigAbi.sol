// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { LeanVmGroupedLogUp as OG } from "../r3checks/orig/leanvm/LeanVmGroupedLogUp.sol";

/// The pre-round-3 evaluation body (test/r3checks/orig) behind solc's own ABI decoder, i.e.
/// upstream's decoding: the reference R3AuditE2E's `orig` should have been once LeanVmConstraints
/// stopped decoding in place incorrectly (see gas/decoderfix_audit/run.sh).
contract OrigBodyAbiDecoded {
    function evaluate(
        OG.Layout calldata layout,
        OG.Claims calldata claims,
        OG.Challenges calldata challenges,
        uint256[] calldata point
    ) external pure returns (uint256) {
        return OG.evaluate(layout, claims, challenges, point);
    }
}
