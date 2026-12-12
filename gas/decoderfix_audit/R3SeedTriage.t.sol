// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { R3AuditE2ETest } from "../r3audit/R3AuditE2E.t.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";
import { OrigBodyAbiDecoded } from "../decoderfix/OrigAbi.sol";
import { LeanVmGroupedLogUp as G } from "../../src/leanvm/LeanVmGroupedLogUp.sol";
/// Triage of R3AuditE2E.testFuzzE2E seeds (run with --match-contract R3SeedTriage and
/// CODE_<NAME> env vars holding runtime bytecode from gas/decoderfix_audit/build/).
contract R3SeedTriage is R3AuditE2ETest {
    string[] internal names;
    address[] internal targets;

    function add(string memory name, address a) internal {
        names.push(name);
        targets.push(a);
    }

    function etched(string memory name) internal returns (address a) {
        a = address(uint160(uint256(keccak256(bytes(name)))));
        vm.etch(a, vm.envBytes(string.concat("CODE_", name)));
    }

    function setUpTargets() internal {
        add("base", etched("BASE"));
        add("base_dbg", etched("BASE_DBG"));
        add("fix", etched("FIX"));
        add("ref", etched("REF"));
        add("fix_dbg", etched("FIX_DBG"));
        add("parent", etched("PARENT"));
        add("parent_dbg", etched("PARENT_DBG"));
        add("src", address(new NewC()));
        add("r3orig", address(new OrigC()));
        add("r3orig_abi", address(new OrigBodyAbiDecoded()));
        add("canon_abi", address(new CanonAbi()));
    }

    function cell(address a, bytes memory data) internal returns (string memory) {
        (bool ok, bytes memory out) = a.call{ gas: 200_000_000 }(data);
        return string.concat(ok ? "ok:" : "rv:", out.length == 0 ? "-" : vm.toString(bytes4(keccak256(out))), out.length > 0 && out.length <= 36 ? string.concat("=", vm.toString(out)) : "");
    }

    function triage(uint256 seed) internal {
        if (targets.length == 0) setUpTargets();
        emit log_named_uint("seed", seed);
        for (uint256 i; i < CASES; ++i) {
            uint256 s = rnd(seed, 0x5eed + i);
            Input memory x = valid(s);
            uint256 cat = s % 5;
            bytes memory data = cat == 0 ? abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point)) : mutate(x, s, cat);
            (bool a, bytes memory oa) = targets[7].call{ gas: 200_000_000 }(data);
            (bool b, bytes memory ob) = targets[vm.envOr("TRIAGE_REF", uint256(8))].call{ gas: 200_000_000 }(data);
            if (a == b && keccak256(oa) == keccak256(ob)) continue;
            emit log_named_uint("case", i);
            emit log_named_uint("cat", cat);
            emit log_named_bytes("data", data);
            for (uint256 t; t < targets.length; ++t) emit log_named_string(names[t], cell(targets[t], data));
        }
    }

    function testTriageSeed1743() external { triage(1743); }
    function testTriageSeedBig() external { triage(5440638018232271337435742926321333304961747061970); }
    function testTriageRange() external { for (uint256 s = vm.envOr("TR_FROM", uint256(0)); s < vm.envOr("TR_TO", uint256(10)); ++s) triage(s); }
}

/// 1 iff every field element upstream's ABI decoder hands to Grouped.evaluate is canonical.
contract CanonAbi {
    function canon(uint256 x) internal pure returns (bool) {
        if (x & type(uint96).max != 0) return false;
        for (uint256 k; k < 5; ++k) if ((x >> (96 + 32 * k)) & 0xffffffff >= 2_130_706_433) return false;
        return true;
    }

    function all(uint256[] memory a) internal pure returns (bool) {
        for (uint256 i; i < a.length; ++i) if (!canon(a[i])) return false;
        return true;
    }

    function evaluate(G.Layout memory, G.Claims memory c, G.Challenges memory h, uint256[] memory p) external pure returns (uint256) {
        bool ok = canon(h.gamma) && canon(h.alpha) && canon(h.balance) && all(h.betaEq) && all(h.equality) && all(p);
        for (uint256 k; k < 5; ++k) ok = ok && all(c.values[k]) && all(c.points[k]);
        return ok ? 1 : 0;
    }
}
