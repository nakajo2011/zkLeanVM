// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { DecoderFixGen } from "../decoderfix/DecoderFixGen.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";

/// Re-run of the diag654 crafted corpus (Diag654Accept2.sweep: NIN inputs x rel x 8 pads) on deploy
/// bytecode: PARENT (defect) and FIX against REF. Prints every case where PARENT and REF disagree.
/// Copied into verifier/test/decoderfix_bulk/ by run.sh; env CODE_*, NIN, RLO, RHI.
contract CraftSweep is DecoderFixGen {
    function etched(string memory name) internal returns (address a) {
        a = address(uint160(uint256(keccak256(bytes(name)))));
        vm.etch(a, vm.envBytes(string.concat("CODE_", name)));
    }

    function testCraftSweep() external {
        address fix = etched("FIX");
        address ref = etched("REF");
        address parent = etched("PARENT");
        uint256 nIn = vm.envOr("NIN", uint256(2));
        uint256 lo = vm.envOr("RLO", uint256(0));
        uint256 hi = vm.envOr("RHI", uint256(256));
        uint256 inputs;
        uint256[4] memory n; // cases, parent!=ref, fix!=ref, ref accepts
        for (uint256 seed = 1; inputs < nIn && seed < 5000; ++seed) {
            Input memory x = valid(rnd(seed, 778));
            uint256 j = 9;
            for (uint256 k; k < 4; ++k) if (x.l.heights[k] == 0) { j = k; break; }
            if (j == 9) continue;
            (bool okv,) = ref.call(abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point)));
            if (!okv) continue;
            ++inputs;
            for (uint256 rel = lo; rel < hi; ++rel) for (uint256 pad; pad < 256; pad += 32) {
                uint256 f;
                assembly ("memory-safe") { f := mload(0x40) }
                bytes memory d = craft(x, j, rel, pad);
                (bool oR, bytes memory rR) = ref.call{ gas: 30_000_000 }(d);
                (bool oF, bytes memory rF) = fix.call{ gas: 30_000_000 }(d);
                (bool oP, bytes memory rP) = parent.call{ gas: 30_000_000 }(d);
                ++n[0];
                if (oR) ++n[3];
                if (oP != oR || (oR && keccak256(rP) != keccak256(rR))) {
                    ++n[1];
                    emit log(string.concat("parent differs: seed ", vm.toString(seed), " j ", vm.toString(j), " rel ", vm.toString(rel), " pad ", vm.toString(pad), " ref ", oR ? "accepts" : "rejects"));
                }
                if (oF != oR || (oR && keccak256(rF) != keccak256(rR))) ++n[2];
                assembly ("memory-safe") { mstore(0x40, f) }
            }
        }
        emit log_named_uint("cases", n[0]);
        emit log_named_uint("REF accepts", n[3]);
        emit log_named_uint("PARENT != REF", n[1]);
        emit log_named_uint("FIX != REF", n[2]);
        assertEq(n[2], 0);
    }
}
