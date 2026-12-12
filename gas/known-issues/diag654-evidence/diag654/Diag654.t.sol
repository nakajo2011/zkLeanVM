// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { R3AuditE2ETest } from "../r3audit/R3AuditE2E.t.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmGroupedLogUp as G } from "../../src/leanvm/LeanVmGroupedLogUp.sol";
import { Vm } from "forge-std/Vm.sol";
import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";
contract Diag654Base is R3AuditE2ETest {
    function data654() internal pure returns (bytes memory valid_, bytes memory data) {
        uint256 s = rnd(654, 0x5eed + 13);
        Input memory x = valid(s);
        valid_ = abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point));
        data = mutate(x, s, s % 5);
    }
}
contract Diag654 is Diag654Base {
    function testDump() external {
        (bytes memory v, bytes memory d) = data654();
        emit log_named_bytes("V", v);
        emit log_named_bytes("D", d);
    }
}
contract Diag654Trace is Diag654Base {
    function testTraceNew() external {
        (, bytes memory d) = data654();
        NewC a = new NewC();
        (bool ok, bytes memory o) = address(a).call{ gas: 200_000_000 }(d);
        emit log_named_uint("ok", ok ? 1 : 0); emit log_named_bytes("o", o);
    }
    function testTraceOrig() external {
        (, bytes memory d) = data654();
        OrigC a = new OrigC();
        (bool ok, bytes memory o) = address(a).call{ gas: 200_000_000 }(d);
        emit log_named_uint("ok", ok ? 1 : 0); emit log_named_bytes("o", o);
    }
}

contract LenProbe {
    function canon(uint256 x) internal pure returns (bool) {
        if (x & type(uint96).max != 0) return false;
        for (uint256 k; k < 5; ++k) if ((x >> (96 + 32 * k)) & 0xffffffff >= 2_130_706_433) return false;
        return true;
    }

    function all(uint256[] memory a) internal pure returns (bool) {
        for (uint256 i; i < a.length; ++i) if (!canon(a[i])) return false;
        return true;
    }

    function evaluate(
        G.Layout calldata layout,
        G.Claims calldata claims,
        G.Challenges calldata challenges,
        uint256[] calldata point
    ) external pure returns (uint256) {
        G.Layout memory l;
        G.Claims memory c;
        G.Challenges memory h;
        uint256[] memory p;
            assembly ("memory-safe") {
                // A dynamic array `relative` bytes past `base`, inside [.., end).
                function array(base, relative, end) -> pointer {
                    if gt(relative, 0xffffffffffffffff) { revert(0, 0) }
                    pointer := add(base, relative)
                    if gt(add(pointer, 0x20), end) { revert(0, 0) }
                    let length := mload(pointer)
                    if gt(length, 0xffffffffffffffff) { revert(0, 0) }
                    if gt(add(add(pointer, 0x20), shl(5, length)), end) { revert(0, 0) }
                }
                // A tuple head of `words` words `relative` bytes past `base`, inside [.., end).
                function head(base, relative, words, end) -> pointer {
                    if gt(relative, 0xffffffffffffffff) { revert(0, 0) }
                    pointer := add(base, relative)
                    if gt(add(pointer, shl(5, words)), end) { revert(0, 0) }
                }
                let m := mload(0x40)
                let size := sub(calldatasize(), 4)
                calldatacopy(m, 4, size)
                let end := add(m, size)
                l := and(add(end, 31), not(31))
                mstore(0x40, add(l, 0x100))
                let base := add(m, sub(layout, 4))
                mstore(l, base)
                mstore(add(l, 0x20), add(base, 0xa0))
                mstore(add(l, 0x40), add(base, 0x140))
                mstore(add(l, 0x60), add(base, 0x1e0))
                mstore(add(l, 0x80), mload(add(base, 0x240)))
                mstore(add(l, 0xa0), mload(add(base, 0x260)))
                mstore(add(l, 0xc0), mload(add(base, 0x280)))
                mstore(add(l, 0xe0), mload(add(base, 0x2a0)))
                // Claims {uint256[][5] values, uint256[][5] points}
                c := head(m, sub(claims, 4), 2, end)
                for { let k := 0 } lt(k, 0x40) { k := add(k, 0x20) } {
                    let group := head(c, mload(add(c, k)), 5, end)
                    mstore(add(c, k), group)
                    for { let i := 0 } lt(i, 0xa0) { i := add(i, 0x20) } {
                        mstore(add(group, i), array(group, mload(add(group, i)), end))
                    }
                }
                // Challenges {gamma, betaEq, equality, alpha, balance}
                h := head(m, sub(challenges, 4), 5, end)
                mstore(add(h, 0x20), array(h, mload(add(h, 0x20)), end))
                mstore(add(h, 0x40), array(h, mload(add(h, 0x40)), end))
                p := sub(add(m, sub(point.offset, 4)), 0x20)
        }
        l;
        uint256 r;
        for (uint256 k; k < 5; ++k) r = (r << 16) | c.values[k].length;
        for (uint256 k; k < 5; ++k) r = (r << 16) | c.points[k].length;
        r = (r << 16) | h.betaEq.length; r = (r << 16) | h.equality.length; r = (r << 16) | p.length;
        return r;
    }
}

contract Diag654Len is Diag654Base {
    function testLens() external {
        (bytes memory v, bytes memory d) = data654();
        LenProbe pr = new LenProbe();
        (bool ok, bytes memory o) = address(pr).staticcall(v);
        emit log_named_uint("vok", ok ? 1 : 0); if (ok) emit log_named_bytes("v", o);
        (ok, o) = address(pr).staticcall(d);
        emit log_named_uint("dok", ok ? 1 : 0); if (ok) emit log_named_bytes("d", o);
    }
}

contract Diag654Steps is Diag654Base {
    function run(address a, bytes memory d) internal {
        vm.startDebugTraceRecording();
        (bool ok,) = a.call{ gas: 200_000_000 }(d);
        Vm.DebugStep[] memory st = vm.stopAndReturnDebugTraceRecording();
        uint256 n; uint256 first; 
        for (uint256 i; i < st.length; ++i) if (st[i].contractAddr == a) { if (n == 0) first = i; ++n; }
        emit log_named_uint("ok", ok ? 1 : 0);
        emit log_named_uint("steps in callee", n);
        uint256 shown;
        for (uint256 i = first; i < st.length && shown < 1100; ++i) {
            Vm.DebugStep memory s = st[i];
            if (s.contractAddr != a) continue;
            ++shown;
            if (s.opcode != 0x51 && s.opcode != 0x37 && s.opcode != 0x11 && s.opcode != 0xfd) continue;
            string memory line = vm.toString(uint256(s.opcode));
            for (uint256 j; j < s.stack.length && j < 4; ++j) line = string.concat(line, " ", vm.toString(bytes32(s.stack[j])));
            emit log(line);
        }
    }
    function testStepsNew() external { (, bytes memory d) = data654(); run(address(new NewC()), d); }
    function testStepsOrig() external { (, bytes memory d) = data654(); run(address(new OrigC()), d); }
}
contract Diag654Gas is Diag654Base {
    function testGasSweep() external {
        (, bytes memory d) = data654();
        address a = address(new NewC()); address b = address(new OrigC());
        uint256[8] memory lims = [uint256(30_000), 60_000, 100_000, 200_000, 300_000, 1_000_000, 200_000_000, 1_000_000_000];
        for (uint256 i; i < 8; ++i) {
            uint256 g0 = gasleft(); (bool ok, bytes memory o) = a.call{ gas: lims[i] }(d); uint256 g1 = gasleft();
            (bool ok2, bytes memory o2) = b.call{ gas: lims[i] }(d); uint256 g2 = gasleft();
            emit log(string.concat(vm.toString(lims[i]), " new ", vm.toString(ok), " ", vm.toString(o.length), " ", vm.toString(g0 - g1),
                " | orig ", vm.toString(ok2), " ", vm.toString(o2.length), " ", vm.toString(g1 - g2)));
        }
    }
}
contract Reverter { fallback() external { revert(); } }
contract Diag654Ctl is Diag654Base {
    function testCtl() external {
        (, bytes memory d) = data654();
        address a = address(new Reverter());
        uint256[3] memory lims = [uint256(60_000), 300_000, 200_000_000];
        for (uint256 i; i < 3; ++i) {
            uint256 g0 = gasleft(); (bool ok,) = a.call{ gas: lims[i] }(d); uint256 g1 = gasleft();
            (ok,) = a.call{ gas: lims[i] }(""); uint256 g2 = gasleft();
            emit log(string.concat(vm.toString(lims[i]), " big ", vm.toString(g0 - g1), " empty ", vm.toString(g1 - g2)));
        }
    }
}
contract Meter {
    function m(address a, bytes calldata d, uint256 lim) external returns (bool ok, uint256 used, uint256 outLen) {
        bytes memory dd = d; bytes memory o;
        uint256 g0 = gasleft(); (ok, o) = a.call{ gas: lim }(dd); used = g0 - gasleft(); outLen = o.length;
    }
}
contract Diag654Gas2 is Diag654Base {
    function testGasSweep2() external {
        (, bytes memory d) = data654();
        address a = address(new NewC()); address b = address(new OrigC()); address r = address(new Reverter());
        Meter mt = new Meter();
        uint256[9] memory lims = [uint256(5_000), 20_000, 40_000, 60_000, 100_000, 1_000_000, 10_000_000, 200_000_000, 1_000_000_000];
        for (uint256 i; i < 9; ++i) {
            (bool ok, uint256 u, uint256 l) = mt.m(a, d, lims[i]);
            (bool ok2, uint256 u2, uint256 l2) = mt.m(b, d, lims[i]);
            (, uint256 u3,) = mt.m(r, d, lims[i]);
            emit log(string.concat(vm.toString(lims[i]), " new ", vm.toString(ok), " ", vm.toString(l), " ", vm.toString(u),
                " | orig ", vm.toString(ok2), " ", vm.toString(l2), " ", vm.toString(u2), " | reverter ", vm.toString(u3)));
        }
    }
}
