// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// End-to-end differential fuzz of LeanVmConstraints.evaluate: src (v/r3-checks) vs the byte-identical
// HEAD~1 copy in test/r3checks/orig. Each fuzz run checks CASES inputs of one of six categories;
// success and the full return/revert data must agree. Category 5 (non-canonical lanes) is in its
// own test so that a divergence there is reported separately from the others.

import { Test } from "forge-std/Test.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";
import { LeanVmGroupedLogUp as G } from "../../src/leanvm/LeanVmGroupedLogUp.sol";

contract R3AuditE2ETest is Test {
    uint256 private constant P = 2_130_706_433;
    uint256 internal constant CASES = 50;
    NewC private fresh;
    OrigC private orig;
    CanonProbe private probe;

    struct Input {
        G.Layout l;
        G.Claims c;
        G.Challenges h;
        uint256[] point;
    }

    function setUp() external {
        fresh = new NewC();
        orig = new OrigC();
        probe = new CanonProbe();
    }

    function rnd(uint256 seed, uint256 salt) internal pure returns (uint256) {
        return uint256(keccak256(abi.encode(seed, salt)));
    }

    function element(uint256 seed) internal pure returns (uint256 out) {
        for (uint256 i; i < 5; ++i) {
            uint256 c = rnd(seed, i);
            out = (out << 32) | (c % 11 == 0 ? P - 1 : (c % 13 == 0 ? 0 : c % P));
        }
        out <<= 96;
    }

    function elements(uint256 seed, uint256 n) internal pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) out[i] = element(rnd(seed, 1000 + i));
    }

    function valid(uint256 seed) internal pure returns (Input memory x) {
        uint256[5] memory heights;
        for (uint256 i; i < 5; ++i) heights[i] = rnd(seed, 50 + i) % (rnd(seed, 49) % 4 == 0 ? 27 : 8);
        uint256[5] memory order = [uint256(0), 1, 2, 3, 4];
        for (uint256 i; i < 5; ++i) {
            for (uint256 j = i + 1; j < 5; ++j) {
                uint256 a = order[i];
                uint256 b = order[j];
                if (heights[b] > heights[a] || (heights[a] == heights[b] && b < a)) (order[i], order[j]) = (b, a);
            }
        }
        x.l.heights = heights;
        x.l.order = order;
        x.l.maximum = heights[order[0]];
        for (uint256 kind; kind < 5; ++kind) {
            x.c.values[kind] = elements(rnd(seed, 60 + kind), G.claimCount(kind));
            x.c.points[kind] = elements(rnd(seed, 70 + kind), heights[kind]);
        }
        x.h.gamma = element(rnd(seed, 80));
        x.h.betaEq = elements(rnd(seed, 81), 16);
        x.h.equality = elements(rnd(seed, 82), x.l.maximum);
        x.h.alpha = element(rnd(seed, 83));
        x.h.balance = element(rnd(seed, 84));
        x.point = elements(rnd(seed, 85), x.l.maximum + rnd(seed, 86) % 3);
    }

    function resized(uint256[] memory a, uint256 n, uint256 seed) internal pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) out[i] = i < a.length ? a[i] : element(rnd(seed, i));
    }

    function boundary(uint256 seed, uint256 v) internal pure returns (uint256) {
        unchecked {
        uint256 r = seed % 16;
        if (r == 0) return 0;
        if (r == 1) return v + 1;
        if (r == 2) return v == 0 ? 0 : v - 1;
        if (r == 3) return 5;
        if (r == 4) return 28 + seed % 4;
        if (r == 5) return 255 + seed % 3;
        if (r == 6) return 300;
        if (r == 7) return type(uint256).max;
        if (r == 8) return uint256(1) << 255;
        if (r == 9) return uint256(1) << 64;
        if (r == 10) return v + 32;
        if (r == 11) return v == 0 ? 0 : v - 32 * (1 + seed % 3);
        if (r == 12) return seed >> 200;
        return (seed >> 8) % 600;
        }
    }

    /// 1: shape (one array's length), 2: layout fields, 3: raw ABI word, 4: combination of 1..3.
    function mutate(Input memory x, uint256 seed, uint256 cat) internal pure returns (bytes memory data) {
        if (cat == 1 || cat == 4) {
            uint256 which = rnd(seed, 1) % 14;
            uint256 len;
            if (which < 5) {
                len = boundary(rnd(seed, 2), x.c.values[which].length) % 160;
                x.c.values[which] = resized(x.c.values[which], len, seed);
            } else if (which < 10) {
                len = boundary(rnd(seed, 2), x.c.points[which - 5].length) % 280;
                x.c.points[which - 5] = resized(x.c.points[which - 5], len, seed);
            } else if (which == 10) {
                x.h.betaEq = resized(x.h.betaEq, rnd(seed, 2) % 20, seed);
            } else if (which == 11) {
                x.h.equality = resized(x.h.equality, boundary(rnd(seed, 2), x.h.equality.length) % 40, seed);
            } else {
                x.point = resized(x.point, boundary(rnd(seed, 2), x.point.length) % 40, seed);
            }
        }
        if (cat == 2 || cat == 4) {
            uint256 f = rnd(seed, 3) % 12;
            uint256 v = rnd(seed, 4);
            if (f < 5) x.l.heights[f] = boundary(v, x.l.heights[f]);
            else if (f < 10) x.l.order[f - 5] = v % 3 == 0 ? boundary(v, 0) : v % 5;
            else if (f == 10) x.l.maximum = boundary(v, x.l.maximum);
            else {
                // a consistent re-layout with one height pushed to 29..31 or 256 (kinds 0/1 fromBase path)
                uint256 k = v % 2;
                uint256 h = [uint256(29), 30, 31, 256][(v >> 8) % 4];
                x.l.heights[k] = h;
                x.c.points[k] = elements(v, (v >> 16) % 2 == 0 ? 3 : 32 + (v >> 24) % 3);
            }
        }
        data = abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point));
        if (cat == 3 || cat == 4) {
            uint256 words = (data.length - 4) / 32;
            uint256 n = 1 + rnd(seed, 5) % 3;
            for (uint256 t; t < n; ++t) {
                uint256 w = rnd(seed, 6 + t) % words;
                uint256 old;
                assembly ("memory-safe") { old := mload(add(add(data, 36), shl(5, w))) }
                uint256 nv = rnd(seed, 20 + t) % 4 == 0 ? (old ^ (uint256(1) << (rnd(seed, 30 + t) % 256))) : boundary(rnd(seed, 40 + t), old);
                assembly ("memory-safe") { mstore(add(add(data, 36), shl(5, w)), nv) }
            }
            if (rnd(seed, 9) % 8 == 0) {
                uint256 cut = rnd(seed, 10) % data.length;
                assembly ("memory-safe") { mstore(data, cut) }
            }
        }
    }

    /// One random lane (or the unused low 96 bits) of one input element made non-canonical.
    function nonCanonical(Input memory x, uint256 seed) internal pure returns (bytes memory) {
        uint256 which = rnd(seed, 1) % 15;
        uint256 v = rnd(seed, 2);
        uint256[] memory arr;
        if (which < 5) arr = x.c.values[which];
        else if (which < 10) arr = x.c.points[which - 5];
        else if (which == 10) arr = x.h.betaEq;
        else if (which == 11) arr = x.h.equality;
        else if (which == 12) arr = x.point;
        uint256 target;
        if (arr.length > 0) target = arr[v % arr.length];
        else target = which == 13 ? x.h.gamma : x.h.alpha;
        uint256 lane = (v >> 8) % 6;
        uint256 bad;
        if (lane == 5) {
            bad = target | (1 + (v >> 16) % type(uint96).max);
        } else {
            uint256 shiftBits = 224 - 32 * lane;
            // in [P, 2^32): P itself, 2^32 - 1, or random
            uint256 r = (v >> 32) % 4;
            uint256 laneVal = r == 0 ? P : (r == 1 ? 0xffffffff : P + (v >> 40) % ((uint256(1) << 32) - P));
            bad = (target & ~(uint256(0xffffffff) << shiftBits)) | (laneVal << shiftBits);
        }
        if (arr.length > 0) arr[v % arr.length] = bad;
        else if (which == 13) x.h.gamma = bad;
        else x.h.alpha = bad;
        if ((v >> 64) % 4 == 0) x.h.balance = x.h.balance | 1;
        return abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point));
    }

    function same(bytes memory data) internal returns (bool ok) {
        bytes memory out;
        (ok, out) = address(fresh).call{ gas: 200_000_000 }(data);
        (bool ok2, bytes memory out2) = address(orig).call{ gas: 200_000_000 }(data);
        assertEq(ok, ok2, "success differs");
        assertEq(out, out2, "return/revert data differs");
    }

    function testFuzzE2E(uint256 seed) external {
        for (uint256 i; i < CASES; ++i) {
            uint256 s = rnd(seed, 0x5eed + i);
            Input memory x = valid(s);
            uint256 cat = s % 5;
            if (cat == 0) assertTrue(same(abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point))), "valid rejected");
            else {
                bytes memory data = mutate(x, s, cat);
                if (!diverges(data)) continue;
                // Only acceptable when the decoded input holds a non-canonical element.
                (bool ok, bytes memory out) = address(probe).staticcall(data);
                assertTrue(ok && abi.decode(out, (uint256)) == 0, "divergence on canonical input");
            }
        }
    }

    function diverges(bytes memory data) internal returns (bool) {
        (bool ok, bytes memory out) = address(fresh).call{ gas: 200_000_000 }(data);
        (bool ok2, bytes memory out2) = address(orig).call{ gas: 200_000_000 }(data);
        return ok != ok2 || keccak256(out) != keccak256(out2);
    }

    /// Maps where non-canonical inputs make the builds differ (by input array; 13 = gamma, 14 = alpha).
    function nonCanonicalMap(uint256 base, uint256 n) internal {
        uint256[15] memory total;
        uint256[15] memory diff;
        uint256 bothAccept;
        uint256 fmp;
        assembly ("memory-safe") { fmp := mload(0x40) }
        for (uint256 i; i < n; ++i) {
            uint256 s = rnd(base, i);
            assembly ("memory-safe") { mstore(0x40, fmp) }
            uint256 which = rnd(s, 1) % 15;
            bytes memory data = nonCanonical(valid(s), s);
            ++total[which];
            if (diverges(data)) ++diff[which];
            (bool ok,) = address(orig).call{ gas: 200_000_000 }(data);
            if (ok) ++bothAccept;
        }
        for (uint256 w; w < 15; ++w) emit log_named_string(vm.toString(w), string.concat(vm.toString(diff[w]), " / ", vm.toString(total[w])));
        emit log_named_uint("orig accepts (returns a value)", bothAccept);
    }

    function testNonCanonicalMapA() external { nonCanonicalMap(1, 1500); }
    function testNonCanonicalMapB() external { nonCanonicalMap(2, 1500); }
}

contract R3AuditDebug is R3AuditE2ETest {
    function testDebugSeed() external {
        uint256 seed = vm.envOr("DSEED", uint256(77));
        for (uint256 i; i < CASES; ++i) {
            uint256 s = rnd(seed, 0x5eed + i);
            Input memory x = valid(s);
            uint256 cat = s % 5;
            bytes memory data = cat == 0 ? abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point)) : mutate(x, s, cat);
            if (diverges(data)) {
                emit log_named_uint("case", i);
                emit log_named_uint("cat", cat);
                emit log_named_uint("which(shape)", rnd(s, 1) % 14);
                emit log_named_uint("field(layout)", rnd(s, 3) % 12);
                emit log_named_bytes("data", data);
                Input memory y = valid(s);
                emit log_named_bytes("valid", abi.encodeCall(NewC.evaluate, (y.l, y.c, y.h, y.point)));
                return;
            }
        }
    }
}

/// Decodes evaluate() calldata with LeanVmConstraints' own in-place decoder (copied verbatim) and
/// returns whether every field element it would hand to Grouped.evaluate is canonical (five lanes
/// < p, low 96 bits zero). Used to classify a divergence as "non-canonical input only".
contract CanonProbe {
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
            // Heads of l (8 words), c (2), its two groups (5 + 5) and h (5) lie past the copy,
            // which is never written: what an array reads depends only on the calldata.
            l := and(add(end, 31), not(31))
            mstore(0x40, add(l, 0x320))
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
            let source := head(m, sub(claims, 4), 2, end)
            c := add(l, 0x100)
            for { let k := 0 } lt(k, 0x40) { k := add(k, 0x20) } {
                let group := head(source, mload(add(source, k)), 5, end)
                let table := add(add(c, 0x40), mul(k, 5))
                mstore(add(c, k), table)
                for { let i := 0 } lt(i, 0xa0) { i := add(i, 0x20) } {
                    mstore(add(table, i), array(group, mload(add(group, i)), end))
                }
            }
            // Challenges {gamma, betaEq, equality, alpha, balance}
            source := head(m, sub(challenges, 4), 5, end)
            h := add(c, 0x180)
            mstore(h, mload(source))
            mstore(add(h, 0x20), array(source, mload(add(source, 0x20)), end))
            mstore(add(h, 0x40), array(source, mload(add(source, 0x40)), end))
            mstore(add(h, 0x60), mload(add(source, 0x60)))
            mstore(add(h, 0x80), mload(add(source, 0x80)))
            p := sub(add(m, sub(point.offset, 4)), 0x20)
        }
        l;
        bool ok = canon(h.gamma) && canon(h.alpha) && canon(h.balance) && all(h.betaEq) && all(h.equality) && all(p);
        for (uint256 k; k < 5; ++k) ok = ok && all(c.values[k]) && all(c.points[k]);
        return ok ? 1 : 0;
    }
}
