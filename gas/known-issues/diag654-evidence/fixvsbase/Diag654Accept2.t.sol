// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { R3AuditE2ETest } from "../r3audit/R3AuditE2E.t.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmConstraints as OrigC } from "../base0/leanvm/LeanVmConstraints.sol";

/// The points group is re-encoded past the canonical encoding after `pad` bytes, with points[4]
/// at a relative offset that is a multiple of 256, and points[j]'s offset set to `rel` (e.g. 159:
/// the low byte of head word 4, then the top bytes of points[0]'s length word).
contract Diag654Accept2 is R3AuditE2ETest {
    function word(bytes memory d, uint256 pos) internal pure returns (uint256 v) { assembly ("memory-safe") { v := mload(add(add(d, 36), pos)) } }
    function setWord(bytes memory d, uint256 pos, uint256 v) internal pure { assembly ("memory-safe") { mstore(add(add(d, 36), pos), v) } }

    function craft(Input memory x, uint256 j, uint256 rel, uint256 pad) internal pure returns (bytes memory out) {
        bytes memory e = abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point));
        uint256 claims = word(e, 22 * 32);
        uint256 size = 160;
        for (uint256 k; k < 4; ++k) size += 32 + 32 * x.c.points[k].length;
        size = (size + 255) / 256 * 256;
        uint256 off4 = size;
        size += 32 + 32 * x.c.points[4].length;
        uint256 pg = e.length - 4 + pad;
        out = new bytes(e.length + pad + size);
        for (uint256 i; i < e.length; ++i) out[i] = e[i];
        setWord(out, claims + 32, pg - claims);
        uint256 at = 160;
        for (uint256 k; k < 5; ++k) {
            if (k == 4) at = off4;
            setWord(out, pg + 32 * k, at);
            uint256[] memory a = x.c.points[k];
            setWord(out, pg + at, a.length);
            for (uint256 i; i < a.length; ++i) setWord(out, pg + at + 32 + 32 * i, a[i]);
            at += 32 + 32 * a.length;
        }
        if (rel != type(uint256).max) setWord(out, pg + 32 * j, rel);
    }

    uint256[5] internal cnt; // both accept, (of which different return), new only, orig only, both reject
    uint256 internal shown;
    bytes32 internal validRet;

    function one(address a, address b, bytes memory d, string memory tag) internal {
        (bool o1, bytes memory r1) = a.call{ gas: 30_000_000 }(d);
        (bool o2, bytes memory r2) = b.call{ gas: 30_000_000 }(d);
        if (o1 && o2) { ++cnt[0]; if (keccak256(r1) != keccak256(r2)) ++cnt[1]; }
        else if (o1) ++cnt[2]; else if (o2) ++cnt[3]; else ++cnt[4];
        if (o1 != o2 && shown < 3) {
            ++shown;
            emit log(string.concat(tag, " new ", vm.toString(o1), " orig ", vm.toString(o2), " accepted-return==valid-return ", vm.toString(keccak256(o1 ? r1 : r2) == validRet)));
            emit log_named_bytes("  rejecting side revert data", o1 ? r2 : r1);
        }
    }

    function sweep(address a, address b, uint256 nInputs, uint256 relLo, uint256 relHi) internal {
        uint256 inputs;
        for (uint256 seed = 1; inputs < nInputs && seed < 5000; ++seed) {
            Input memory x = valid(rnd(seed, 778));
            uint256 j = 9;
            for (uint256 k; k < 4; ++k) if (x.l.heights[k] == 0) { j = k; break; }
            if (j == 9) continue;
            (bool okv, bytes memory rv) = b.call(abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point)));
            if (!okv) continue;
            validRet = keccak256(rv);
            ++inputs;
            for (uint256 rel = relLo; rel < relHi; ++rel) for (uint256 pad; pad < 256; pad += 32) {
                uint256 f;
                assembly ("memory-safe") { f := mload(0x40) }
                one(a, b, craft(x, j, rel, pad), string.concat("seed ", vm.toString(seed), " j ", vm.toString(j), " rel ", vm.toString(rel), " pad ", vm.toString(pad)));
                assembly ("memory-safe") { mstore(0x40, f) }
            }
        }
        emit log_named_uint("inputs", inputs);
        emit log_named_uint("both accept", cnt[0]); emit log_named_uint("  with different return", cnt[1]);
        emit log_named_uint("new accepts only", cnt[2]); emit log_named_uint("orig accepts only", cnt[3]); emit log_named_uint("both reject", cnt[4]);
    }

    function testCrafted() external {
        sweep(address(new NewC()), address(new OrigC()), vm.envOr("NIN", uint256(4)), vm.envOr("RLO", uint256(159)), vm.envOr("RHI", uint256(160)));
    }
}
contract FixVsBase is Diag654Accept2 {
    function testSeed654() external {
        uint256 s = rnd(654, 0x5eed + 13); Input memory x = valid(s); bytes memory d = mutate(x, s, s % 5);
        (bool o1, bytes memory r1) = address(new NewC()).call(d);
        (bool o2, bytes memory r2) = address(new OrigC()).call(d);
        emit log_named_string("fix", string.concat(vm.toString(o1), " ", vm.toString(r1)));
        emit log_named_string("base e03a000", string.concat(vm.toString(o2), " ", vm.toString(r2)));
    }
}
