// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { R3AuditE2ETest } from "../r3audit/R3AuditE2E.t.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";

/// Crafted aliasing inputs: points[j] (height 0) gets the misaligned offset 32*(j-1)+31, so its
/// length word is the low byte of the already-rewritten absolute pointer of points[j-1] followed by
/// zero bytes. points[j-1] is relocated past the canonical encoding after `pad` bytes.
contract Diag654Accept is R3AuditE2ETest {
    function word(bytes memory d, uint256 pos) internal pure returns (uint256 v) { assembly { v := mload(add(add(d, 36), pos)) } }
    function setWord(bytes memory d, uint256 pos, uint256 v) internal pure { assembly { mstore(add(add(d, 36), pos), v) } }

    function craft(Input memory x, uint256 j, uint256 pad) internal view returns (bytes memory out) {
        bytes memory d = abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point));
        uint256 claims = word(d, 22 * 32);
        uint256 pg = claims + word(d, claims + 32); // points group (args-relative)
        uint256 src = pg + word(d, pg + 32 * (j - 1));
        uint256 len = 32 + 32 * word(d, src);
        uint256 newpos = d.length - 4 + pad;
        out = new bytes(d.length + pad + len);
        for (uint256 i; i < d.length; ++i) out[i] = d[i];
        for (uint256 i; i < len; ++i) out[4 + newpos + i] = d[4 + src + i];
        setWord(out, pg + 32 * (j - 1), newpos - pg);
        if (!noMis) setWord(out, pg + 32 * j, 32 * (j - 1) + 31);
    }
    bool internal noMis;

    function testAcceptReject() external {
        NewC a = new NewC(); OrigC b = new OrigC();
        uint256 found; uint256 cases; uint256[4] memory cnt; // [both ok, new only, orig only, both reject]
        uint256 sameRet;
        for (uint256 seed = 1; found < 12 && seed < 4000; ++seed) {
            Input memory x = valid(rnd(seed, 777));
            uint256 j;
            for (uint256 k = 1; k < 5; ++k) if (x.l.heights[k] == 0) { j = k; break; }
            if (j == 0) continue;
            (bool okv, bytes memory ov) = address(b).call(abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point)));
            if (!okv) continue;
            ++found;
            for (uint256 pad; pad < 256; ++pad) {
                bytes memory d = craft(x, j, pad);
                (bool o1, bytes memory r1) = address(a).call{ gas: 200_000_000 }(d);
                (bool o2, bytes memory r2) = address(b).call{ gas: 200_000_000 }(d);
                ++cases;
                if (o1 && o2) { ++cnt[0]; if (keccak256(r1) == keccak256(r2)) ++sameRet; }
                else if (o1) ++cnt[1]; else if (o2) ++cnt[2]; else ++cnt[3];
                if (o1 != o2 && cnt[1] + cnt[2] <= 2) {
                    emit log_named_uint("divergent seed", seed); emit log_named_uint("j", j); emit log_named_uint("pad", pad);
                    emit log_named_uint("new ok", o1 ? 1 : 0); emit log_named_uint("orig ok", o2 ? 1 : 0);
                    emit log_named_bytes("returned", o1 ? r1 : r2); emit log_named_bytes("valid-input return", ov);
                }
            }
        }
        emit log_named_uint("inputs", found); emit log_named_uint("cases", cases);
        emit log_named_uint("both accept", cnt[0]); emit log_named_uint("  same return", sameRet);
        emit log_named_uint("new accepts only", cnt[1]); emit log_named_uint("orig accepts only", cnt[2]); emit log_named_uint("both reject", cnt[3]);
    }
}
contract Diag654AcceptDbg is Diag654Accept {
    function testDbg() external {
        NewC a = new NewC(); OrigC b = new OrigC();
        for (uint256 seed = 1; seed < 4000; ++seed) {
            Input memory x = valid(rnd(seed, 777));
            uint256 j;
            for (uint256 k = 1; k < 5; ++k) if (x.l.heights[k] == 0) { j = k; break; }
            if (j == 0) continue;
            emit log_named_uint("seed", seed); emit log_named_uint("j", j);
            noMis = true;
            { (bool q1,) = address(a).call(craft(x, j, 0)); (bool q2,) = address(b).call(craft(x, j, 0)); emit log_named_uint("reloc only ok", (q1 ? 1 : 0) + (q2 ? 2 : 0)); }
            noMis = false;
            for (uint256 pad; pad < 64; pad += 1) {
                bytes memory d = craft(x, j, pad);
                (bool o1, bytes memory r1) = address(a).call{ gas: 200_000_000 }(d);
                (bool o2, bytes memory r2) = address(b).call{ gas: 200_000_000 }(d);
                if (r1.length > 0 || r2.length > 0) { emit log_named_uint("pad", pad); emit log_named_bytes("r1", r1); emit log_named_bytes("r2", r2); }
                o1; o2;
            }
            return;
        }
    }
}
import { Vm } from "forge-std/Vm.sol";
contract Diag654AcceptSteps is Diag654Accept {
    function testSteps2() external {
        Input memory x = valid(rnd(1, 777));
        address a = address(new NewC());
        for (uint256 pad; pad < 256; pad += 32) {
        bytes memory d = craft(x, 2, pad);
        vm.startDebugTraceRecording();
        (bool ok,) = a.call(d);
        Vm.DebugStep[] memory st = vm.stopAndReturnDebugTraceRecording();
        uint256 n;
        for (uint256 i; i < st.length; ++i) if (st[i].contractAddr == a) ++n;
        emit log(string.concat("pad ", vm.toString(pad), " ok ", vm.toString(ok), " steps ", vm.toString(n)));
        if (pad == 0) for (uint256 i; i < st.length; ++i) {
            Vm.DebugStep memory s = st[i];
            if (s.contractAddr != a || (s.opcode != 0x11 && s.opcode != 0x37)) continue;
            emit log(string.concat(vm.toString(uint256(s.opcode)), " ", vm.toString(bytes32(s.stack[0])), " ", vm.toString(bytes32(s.stack[1]))));
            if (--n < 1) break;
        }
        }
    }
}
contract Diag654AcceptPads is Diag654Accept {
    function testPads() external {
        Input memory x = valid(rnd(1, 777));
        NewC a = new NewC(); OrigC b = new OrigC();
        for (uint256 pad = 96; pad < 256; pad += 32) {
            bytes memory d = craft(x, 2, pad);
            (bool o1, bytes memory r1) = address(a).call(d);
            (bool o2, bytes memory r2) = address(b).call(d);
            emit log(string.concat("pad ", vm.toString(pad), " new ", vm.toString(o1), " ", vm.toString(r1), " orig ", vm.toString(o2), " ", vm.toString(r2)));
        }
    }
}
