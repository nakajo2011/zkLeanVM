// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { LeanVmWhirArithmetic as NA } from "../../src/leanvm/LeanVmWhirArithmetic.sol";
import { LeanVmPolynomial as NP } from "../../src/leanvm/LeanVmPolynomial.sol";
import { LeanVmWhirArithmetic as OA } from "../r4whir/orig/leanvm/LeanVmWhirArithmetic.sol";
import { LeanVmPolynomial as OP } from "../r4whir/orig/leanvm/LeanVmPolynomial.sol";

/// Batch entry points for gas/r4whiraudit/eq_ref.py (big-integer reference driven over anvil).
contract R4EqBatch {
    uint256 internal constant CANARY = 0xc0ffee00c0ffee01c0ffee02c0ffee03c0ffee04c0ffee05c0ffee06c0ffee07;

    /// Case c: point = flat[c*v .. c*v+v). New: one cache for the whole point, evaluated from pair
    /// `pairs` (evaluateBaseEq when pairs = 0). Old: HEAD~1 prepare + evaluate on the suffix.
    function eqBatch(uint256[] calldata flat, uint256 v, uint256 pairs, uint256[] calldata xs)
        external
        pure
        returns (uint256[] memory newOut, uint256[] memory oldOut)
    {
        newOut = new uint256[](xs.length);
        oldOut = new uint256[](xs.length);
        uint256 rest = v - 2 * pairs;
        for (uint256 c; c < xs.length; ++c) {
            uint256 mark;
            assembly ("memory-safe") { mark := mload(0x40) }
            uint256[] memory point = flat[c * v:c * v + v];
            uint256[] memory suffix = flat[c * v + 2 * pairs:c * v + v];
            uint256[] memory cache = NA.prepareBaseEq(point, 0, v);
            _canary(8);
            newOut[c] = pairs == 0
                ? NA.evaluateBaseEq(cache, v, xs[c])
                : NA.evaluateBaseEqFrom(cache, pairs, rest, xs[c]);
            uint256[] memory oc = OA.prepareBaseEq(suffix, 0, rest);
            oldOut[c] = OA.evaluateBaseEq(oc, rest, xs[c]);
            assembly ("memory-safe") { mstore(0x40, mark) }
        }
    }

    /// One coefficient vector, many points with expected values: (new ok, old ok).
    function hornerBatch(uint256[] calldata c, uint256[] calldata pts, uint256[] calldata e)
        external
        pure
        returns (bool okNew, bool okOld)
    {
        uint256[] memory cm = c;
        uint256[] memory pm = pts;
        uint256[] memory em = e;
        uint256 mark;
        assembly ("memory-safe") { mark := mload(0x40) }
        _canary(2 * c.length + 600);
        okNew = NP.hornerBaseAllEqual(cm, pm, em);
        assembly ("memory-safe") { mstore(0x40, mark) }
        _canary(2 * c.length + 600);
        okOld = OP.hornerBaseAllEqual(cm, pm, em);
    }

    function _canary(uint256 words) internal pure {
        assembly ("memory-safe") {
            let p := mload(0x40)
            for { let i := 0 } lt(i, words) { i := add(i, 1) } { mstore(add(p, shl(5, i)), CANARY) }
        }
    }
}
