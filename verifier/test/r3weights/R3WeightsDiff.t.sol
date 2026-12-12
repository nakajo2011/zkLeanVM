// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test } from "forge-std/Test.sol";
import { LeanVmWhir as NWhir } from "../../src/leanvm/LeanVmWhir.sol";
import { LeanVmWhirWeight as NWeight } from "../../src/leanvm/LeanVmWhirWeight.sol";
import { LeanVmWhir as OWhir } from "./orig/leanvm/LeanVmWhir.sol";
import { LeanVmWhirWeight as OWeight } from "./orig/leanvm/LeanVmWhirWeight.sol";
import { KoalaBearPackedField as Packed } from "../../src/field/KoalaBearPackedField.sol";

/// One statement of the harness input. `share` != 0 reuses the point ARRAY (same pointer) of
/// the statement `share - 1` in the flattened order (groups 0, 1, 2), as the verifier does.
struct WSpec {
    uint256 variables;
    uint256[] point;
    uint256[] selectors;
    uint256 valuesLength;
    bool isNext;
    uint256 share;
}

struct WInput {
    WSpec[] a;
    WSpec[] b;
    WSpec[] c;
    uint256 gamma;
    uint256 theta;
    uint256 thetaPower;
    uint256[] point;
}

/// Candidate (src) evaluateThreeGroupWeights.
contract NThree {
    function run(bytes calldata blob) external pure returns (uint256) {
        WInput memory input = abi.decode(blob, (WInput));
        NWhir.Statement[][3] memory groups;
        uint256[][] memory points = new uint256[][](input.a.length + input.b.length + input.c.length);
        uint256 at;
        (groups[0], at) = build(input.a, points, at);
        (groups[1], at) = build(input.b, points, at);
        (groups[2], at) = build(input.c, points, at);
        return NWhir.evaluateThreeGroupWeights(
            groups, input.gamma, input.theta, input.thetaPower, input.point
        );
    }

    function build(WSpec[] memory s, uint256[][] memory points, uint256 at)
        internal
        pure
        returns (NWhir.Statement[] memory out, uint256)
    {
        out = new NWhir.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory p = s[i].share != 0 && s[i].share <= at ? points[s[i].share - 1] : s[i].point;
            points[at++] = p;
            out[i] = NWhir.Statement(
                s[i].variables, p, s[i].selectors, new uint256[](s[i].valuesLength), s[i].isNext
            );
        }
        return (out, at);
    }
}

/// Byte-identical pre-change copy (test/r3weights/orig) of the same function.
contract OThree {
    function run(bytes calldata blob) external pure returns (uint256) {
        WInput memory input = abi.decode(blob, (WInput));
        OWhir.Statement[][3] memory groups;
        uint256[][] memory points = new uint256[][](input.a.length + input.b.length + input.c.length);
        uint256 at;
        (groups[0], at) = build(input.a, points, at);
        (groups[1], at) = build(input.b, points, at);
        (groups[2], at) = build(input.c, points, at);
        return OWhir.evaluateThreeGroupWeights(
            groups, input.gamma, input.theta, input.thetaPower, input.point
        );
    }

    function build(WSpec[] memory s, uint256[][] memory points, uint256 at)
        internal
        pure
        returns (OWhir.Statement[] memory out, uint256)
    {
        out = new OWhir.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory p = s[i].share != 0 && s[i].share <= at ? points[s[i].share - 1] : s[i].point;
            points[at++] = p;
            out[i] = OWhir.Statement(
                s[i].variables, p, s[i].selectors, new uint256[](s[i].valuesLength), s[i].isNext
            );
        }
        return (out, at);
    }
}

/// rangeSumFrom against the original rangeSum, over a sequence of calls that share one
/// selector cache and (candidate only) one suffix table per depth.
contract RangeHarness {
    uint256 internal constant ONE = uint256(1) << 224;

    /// calls[i] = (first, count, depth, runningGamma). Returns, per call, the original
    /// (runningGamma * rangeSum, runningGamma * gamma^count) and the candidate pair, or reverts
    /// with the first failing call's data. `which` 0 = original, 1 = candidate.
    function run(uint256 which, uint256[] memory point, uint256 gamma, uint256[4][] memory calls)
        external
        pure
        returns (uint256[] memory out)
    {
        uint256[8] memory gs;
        gs[0] = gamma;
        for (uint256 k = 1; k < 8; ++k) gs[k] = Packed.mul(gs[k - 1], gs[k - 1]);
        out = new uint256[](2 * calls.length);
        uint256 cacheDepth = point.length > 6 ? 6 : point.length;
        if (which == 0) {
            OWeight.Cache memory cache = OWeight.initialize(cacheDepth);
            for (uint256 i; i < calls.length; ++i) {
                uint256 inner = OWeight.rangeSum(cache, point, calls[i][0], calls[i][1], calls[i][2], gs);
                uint256 power = calls[i][3];
                uint256 count = calls[i][1];
                for (uint256 k; count != 0; ++k) {
                    if (count & 1 != 0) power = Packed.mul(power, gs[k]);
                    count >>= 1;
                }
                out[2 * i] = Packed.mul(calls[i][3], inner);
                out[2 * i + 1] = power;
            }
        } else {
            NWeight.Cache memory cache = NWeight.initialize(cacheDepth);
            uint256[9][] memory tables = new uint256[9][](256);
            for (uint256 i; i < calls.length; ++i) {
                uint256 depth = calls[i][2];
                uint256[9] memory table = tables[depth % 256];
                if (table[1] == 0) table[1] = ONE;
                (out[2 * i], out[2 * i + 1]) = NWeight.rangeSumFrom(
                    cache, point, calls[i][0], calls[i][1], depth, gs, table, calls[i][3]
                );
            }
        }
    }
}

contract R3WeightsDiffTest is Test {
    uint256 internal constant P = 0x7f000001;
    address internal o;
    address internal n;
    RangeHarness internal range;

    function setUp() external {
        o = address(new OThree());
        n = address(new NThree());
        range = new RangeHarness();
    }

    // ---------------------------------------------------------------- generators

    function rnd(uint256 seed, uint256 salt) internal pure returns (uint256) {
        return uint256(keccak256(abi.encode(seed, salt)));
    }

    function element(uint256 seed) internal pure returns (uint256 v) {
        for (uint256 i; i < 5; ++i) {
            v |= (rnd(seed, i) % P) << (224 - 32 * i);
        }
    }

    function elements(uint256 seed, uint256 len) internal pure returns (uint256[] memory out) {
        out = new uint256[](len);
        for (uint256 i; i < len; ++i) {
            // Coordinates 0 and 1 occur in real statements (boundary points); mix them in.
            uint256 r = rnd(seed, 1000 + i) % 16;
            out[i] = r == 0 ? 0 : (r == 1 ? uint256(1) << 224 : element(rnd(seed, 2000 + i)));
        }
    }

    /// Random elements only (no 0/1 coordinates that could zero a whole weight).
    function randomElements(uint256 seed, uint256 len) internal pure returns (uint256[] memory out) {
        out = new uint256[](len);
        for (uint256 i; i < len; ++i) out[i] = element(rnd(seed, 2000 + i));
    }

    function consecutive(uint256 first, uint256 count) internal pure returns (uint256[] memory s) {
        s = new uint256[](count);
        for (uint256 i; i < count; ++i) s[i] = first + i;
    }

    /// Well-formed sharing: a statement reuses the point array of an earlier one of equal length.
    function shareEqualLengths(WInput memory in_, uint256 seed) internal pure {
        WSpec[] memory all = new WSpec[](in_.a.length + in_.b.length + in_.c.length);
        uint256 at;
        for (uint256 i; i < in_.a.length; ++i) all[at++] = in_.a[i];
        for (uint256 i; i < in_.b.length; ++i) all[at++] = in_.b[i];
        for (uint256 i; i < in_.c.length; ++i) all[at++] = in_.c[i];
        for (uint256 i = 1; i < all.length; ++i) {
            if (rnd(seed, 900 + i) % 2 != 0) continue;
            for (uint256 j; j < i; ++j) {
                if (all[j].point.length == all[i].point.length && all[j].share == 0) {
                    all[i].share = j + 1;
                    break;
                }
            }
        }
    }

    /// Range shapes: count >= 4 (the consecutive path), first aligned / unaligned, ending at
    /// the limit, counts up to 255, and invalid ones (first + count > 2^depth).
    function rangeShape(uint256 r, uint256 depth) internal pure returns (uint256 first, uint256 count) {
        uint256 limit = depth >= 9 ? 512 : (uint256(1) << depth);
        uint256 mode = r % 9;
        uint256 maxCount = limit > 255 ? 255 : limit;
        if (maxCount < 4) maxCount = 4;
        if (mode == 0) count = maxCount;
        else if (mode == 1) count = uint256(1) << (2 + (r >> 8) % 6);
        else if (mode == 2) count = 4 + (r >> 8) % 4;
        else count = 4 + (r >> 8) % (maxCount - 3);
        if (count > 255) count = 255;
        uint256 room = limit > count ? limit - count : 0;
        uint256 fm = (r >> 16) % 6;
        if (fm == 0) first = 0;
        else if (fm == 1) first = room; // ends exactly at the limit
        else if (fm == 2) first = room + 1 + (r >> 24) % 3; // one past: SELECTOR revert
        else if (fm == 3) first = (room == 0 ? 0 : ((r >> 24) % (room + 1)) | 1); // odd
        else first = room == 0 ? 0 : (r >> 24) % (room + 1);
    }

    function spec(uint256 seed, uint256 pointLen, uint256 index) internal pure returns (WSpec memory s) {
        uint256 r = rnd(seed, 77 + index);
        // Odd seeds: well-formed statements only (no injected shape errors).
        bool wellFormed = seed % 2 == 1;
        s.variables = (!wellFormed && r % 61 == 0) ? pointLen + 1 : pointLen;
        uint256 kind = (r >> 8) % 8;
        uint256 len;
        if (kind == 0) len = pointLen; // depth 0
        else if (kind == 1) len = 0; // depth = pointLen
        else len = pointLen == 0 ? 0 : (r >> 16) % (pointLen + 1);
        if (!wellFormed && (r >> 24) % 71 == 0) len = pointLen + 1; // WEIGHT_DIM
        s.point = elements(rnd(r, 1), len);
        uint256 depth = len > pointLen ? 0 : pointLen - len;
        uint256 sk = (r >> 32) % 10;
        if (sk < 5) {
            (uint256 first, uint256 count) = rangeShape(r >> 40, depth);
            if (wellFormed && count > (uint256(1) << depth)) (first, count) = (0, uint256(1) << depth);
            if (wellFormed && first + count > (uint256(1) << depth)) first = (uint256(1) << depth) - count;
            s.selectors = consecutive(first, count);
            if ((r >> 100) % 13 == 0 && count > 4) s.selectors[count / 2] += 1; // almost consecutive
        } else if (sk == 5) {
            // Interleaved cube (needs depth >= 4) or a near miss.
            uint256 base = depth >= 4 ? ((r >> 48) % (uint256(1) << (depth - 4))) << 4 : 16;
            s.selectors = new uint256[](16);
            for (uint256 j; j < 8; ++j) {
                s.selectors[2 * j] = base + j;
                s.selectors[2 * j + 1] = base + 8 + j;
            }
            if ((r >> 56) % 5 == 0) s.selectors[(r >> 60) % 16] ^= 1;
        } else {
            uint256 count = (r >> 48) % 6; // 0..5, includes 0 and 1
            s.selectors = new uint256[](count);
            uint256 lim = depth >= 64 ? type(uint64).max : (uint256(1) << depth);
            for (uint256 j; j < count; ++j) {
                s.selectors[j] = (!wellFormed && rnd(r, 50 + j) % 23 == 0) ? lim : rnd(r, 50 + j) % lim;
            }
        }
        s.valuesLength = s.selectors.length;
        uint256 vm = wellFormed ? 2 : (r >> 120) % 29;
        if (vm == 0) s.valuesLength += 1;
        else if (vm == 1 && s.valuesLength != 0) s.valuesLength -= 1;
        s.isNext = (r >> 128) % 6 == 0;
        // Share an earlier point (same pointer), as the verifier's statements do.
        s.share = !wellFormed && (r >> 136) % 3 == 0 && index != 0 ? 1 + (r >> 144) % index : 0;
    }

    function input(uint256 seed, uint256 pointLen, uint256 na, uint256 nb, uint256 nc)
        internal
        pure
        returns (WInput memory in_)
    {
        in_.point = elements(rnd(seed, 3), pointLen);
        in_.a = new WSpec[](na);
        in_.b = new WSpec[](nb);
        in_.c = new WSpec[](nc);
        uint256 at;
        for (uint256 i; i < na; ++i) in_.a[i] = spec(seed, pointLen, at++);
        for (uint256 i; i < nb; ++i) in_.b[i] = spec(seed, pointLen, at++);
        for (uint256 i; i < nc; ++i) in_.c[i] = spec(seed, pointLen, at++);
        if (seed % 2 == 1) shareEqualLengths(in_, seed);
        in_.gamma = element(rnd(seed, 4));
        in_.theta = element(rnd(seed, 5));
        in_.thetaPower = element(rnd(seed, 6));
    }

    /// (success, keccak of returndata or revert data) of both versions, which must agree. The
    /// frame's memory is released afterwards: nothing allocated here outlives the call.
    function same(WInput memory in_) internal view returns (bool, bytes32) {
        uint256 freeBefore;
        assembly ("memory-safe") { freeBefore := mload(0x40) }
        bytes memory data = abi.encodeCall(NThree.run, (abi.encode(in_)));
        (bool so, bytes memory ro) = o.staticcall(data);
        (bool sn, bytes memory rn) = n.staticcall(data);
        assertEq(so, sn, "accept/reject differs");
        bytes32 h = keccak256(ro);
        assertEq(h, keccak256(rn), "returndata / revert data differs");
        assembly ("memory-safe") { mstore(0x40, freeBefore) }
        return (so, h);
    }

    function freePointer() internal pure returns (uint256 m) {
        assembly ("memory-safe") { m := mload(0x40) }
    }

    /// Test-frame only: drops this iteration's inputs, which nothing reads afterwards.
    function release(uint256 m) internal pure {
        assembly ("memory-safe") { mstore(0x40, m) }
    }

    // ---------------------------------------------------------------- differential

    function testRandomShapes() external view {
        uint256 accepted;
        for (uint256 seed; seed < 400; ++seed) {
            uint256 r = rnd(seed, 0);
            uint256 pointLen = r % 4 == 0 ? (r >> 8) % 24 : (r >> 8) % 12;
            uint256 m = freePointer();
            (bool ok,) = same(input(seed, pointLen, (r >> 16) % 13, (r >> 24) % 5, (r >> 32) % 7));
            if (ok) ++accepted;
            release(m);
        }
        // Non-vacuity: a good share of the cases must reach the end.
        assertGt(accepted, 60, "too few accepted cases");
    }

    function testFuzzShapes(uint256 seed, uint8 len, uint8 na, uint8 nb, uint8 nc) external view {
        same(input(seed, len % 24, na % 13, nb % 6, nc % 8));
    }

    /// Only range statements, all valid, many per depth (table reuse across statements and
    /// across groups), including count 255, unaligned starts and blocks ending at the limit.
    function testRangeOnly() external view {
        for (uint256 seed; seed < 120; ++seed) {
            uint256 r = rnd(seed, 9);
            uint256 pointLen = 8 + r % 16;
            uint256 m = freePointer();
            WInput memory in_;
            in_.point = elements(rnd(seed, 3), pointLen);
            in_.gamma = element(rnd(seed, 4));
            in_.theta = element(rnd(seed, 5));
            in_.thetaPower = element(rnd(seed, 6));
            in_.a = rangeGroup(seed, pointLen, 1 + r % 12, 0);
            in_.b = rangeGroup(seed ^ 1, pointLen, (r >> 8) % 4, 1);
            in_.c = rangeGroup(seed ^ 2, pointLen, (r >> 16) % 6, 2);
            (bool ok,) = same(in_);
            assertTrue(ok, "valid range shapes must be accepted");
            release(m);
        }
    }

    function rangeGroup(uint256 seed, uint256 pointLen, uint256 count, uint256 tag)
        internal
        pure
        returns (WSpec[] memory s)
    {
        s = new WSpec[](count);
        for (uint256 i; i < count; ++i) {
            uint256 r = rnd(seed, 500 + i + 100 * tag);
            // Depths 8..min(pointLen, 12), few distinct values so tables are shared.
            uint256 depth = 8 + r % 3;
            if (depth > pointLen) depth = pointLen;
            uint256 limit = uint256(1) << depth;
            uint256 cnt = (r >> 8) % 4 == 0 ? 255 : 4 + (r >> 16) % 200;
            if (cnt > limit) cnt = limit;
            uint256 first = (r >> 32) % (limit - cnt + 1);
            s[i].variables = pointLen;
            s[i].point = elements(rnd(r, 7), pointLen - depth);
            s[i].selectors = consecutive(first, cnt);
            s[i].valuesLength = cnt;
        }
    }

    /// Group-size corner cases: empty groups, single statements, count 0/1 statements.
    function testCorners() external view {
        for (uint256 seed; seed < 60; ++seed) {
            uint256 m = freePointer();
            same(input(seed, seed % 9, seed % 2, (seed >> 1) % 2, (seed >> 2) % 2));
            WInput memory in_ = input(seed, 6, 1, 0, 0);
            in_.a[0].share = 0;
            in_.a[0].point = new uint256[](0);
            in_.a[0].variables = 6;
            in_.a[0].selectors = consecutive(64 - 4 - seed % 5, 4 + seed % 5); // ends at limit 64
            in_.a[0].valuesLength = in_.a[0].selectors.length;
            same(in_);
            in_.a[0].selectors = new uint256[](seed % 2); // count 0 or 1
            in_.a[0].valuesLength = seed % 2;
            same(in_);
            release(m);
        }
    }

    /// The verifier's own shape (from the GroupedLogupKeccakPow28T6 statements: 23 variables,
    /// group sizes 11/3/5, counts 110, 29, 25, 20, 13, 10, 8, 8, 5, 5, 5, shared points).
    function realistic(uint256 seed) internal pure returns (WInput memory in_) {
        in_.point = randomElements(rnd(seed, 3), 23);
        in_.gamma = element(rnd(seed, 4));
        in_.theta = element(rnd(seed, 5));
        in_.thetaPower = element(rnd(seed, 6));
        uint256[] memory r = randomElements(rnd(seed, 8), 18);
        in_.a = new WSpec[](11);
        in_.a[0] = st(prefix(r, 3), single(0), false, 0);
        in_.a[1] = st(prefix(randomElements(rnd(seed, 9), 8), 8), single(16), false, 0);
        uint256[] memory inter = new uint256[](16);
        for (uint256 j; j < 8; ++j) { inter[2 * j] = j; inter[2 * j + 1] = 8 + j; }
        in_.a[2] = st(prefix(r, 16), inter, false, 0);
        in_.a[3] = st(prefix(r, 14), consecutive(64, 8), false, 0);
        in_.a[4] = st(new uint256[](0), single(1179648), false, 0);
        in_.a[5] = st(new uint256[](0), single(1310719), false, 0);
        uint256[] memory two = new uint256[](2);
        two[0] = 9; two[1] = 10;
        in_.a[6] = st(prefix(r, 17), two, true, 0);
        in_.a[7] = st(prefix(r, 17), consecutive(9, 20), false, 7);
        in_.a[8] = st(prefix(r, 16), consecutive(58, 13), true, 3);
        in_.a[9] = st(prefix(r, 16), consecutive(58, 29), false, 3);
        in_.a[10] = st(prefix(r, 13), consecutive(696, 110), false, 0);
        in_.b = new WSpec[](3);
        uint256[] memory full = randomElements(rnd(seed, 10), 23);
        full[0] = 0;
        in_.b[0] = st(full, single(0), false, 0);
        uint256[] memory full2 = randomElements(rnd(seed, 11), 23);
        full2[0] = uint256(1) << 224;
        in_.b[1] = st(full2, single(0), false, 0);
        in_.b[2] = st(randomElements(rnd(seed, 12), 18), consecutive(24, 8), false, 0);
        in_.c = new WSpec[](5);
        in_.c[0] = st(prefix(r, 17), consecutive(0, 5), false, 7);
        in_.c[1] = st(prefix(r, 16), consecutive(10, 5), false, 3);
        in_.c[2] = st(prefix(r, 16), consecutive(15, 10), false, 3);
        in_.c[3] = st(prefix(r, 14), consecutive(100, 5), false, 4);
        in_.c[4] = st(prefix(r, 13), consecutive(210, 25), false, 11);
        for (uint256 i; i < 11; ++i) in_.a[i].variables = 23;
        for (uint256 i; i < 3; ++i) in_.b[i].variables = 23;
        for (uint256 i; i < 5; ++i) in_.c[i].variables = 23;
    }

    function st(uint256[] memory point, uint256[] memory selectors, bool isNext, uint256 share)
        internal
        pure
        returns (WSpec memory s)
    {
        s.point = point;
        s.selectors = selectors;
        s.valuesLength = selectors.length;
        s.isNext = isNext;
        s.share = share;
    }

    function prefix(uint256[] memory r, uint256 len) internal pure returns (uint256[] memory p) {
        p = new uint256[](len);
        for (uint256 i; i < len; ++i) p[i] = r[i];
    }

    function single(uint256 v) internal pure returns (uint256[] memory s) {
        s = new uint256[](1);
        s[0] = v;
    }

    function testRealistic() external view {
        for (uint256 seed; seed < 8; ++seed) {
            (bool ok,) = same(realistic(seed));
            assertTrue(ok, "realistic shape must be accepted");
        }
    }

    /// Perturbing any single selector, evaluation-point coordinate or statement-point coordinate
    /// changes the result, identically in both versions (or both revert identically).
    function testPerturbEachInput() external view {
        WInput memory in_ = realistic(1);
        (, bytes32 base) = same(in_);
        uint256 changed;
        uint256 total;
        WSpec[][3] memory groups = [in_.a, in_.b, in_.c];
        for (uint256 g; g < 3; ++g) {
            for (uint256 i; i < groups[g].length; ++i) {
                (uint256 c, uint256 t) = perturbStatement(in_, groups[g][i], base);
                changed += c;
                total += t;
            }
        }
        for (uint256 j; j < in_.point.length; ++j) {
            ++total;
            if (perturbCoordinate(in_, in_.point, j, base)) ++changed;
        }
        // Shared points are perturbed through their owner (the same array), so every
        // perturbation must change the result.
        assertEq(changed, total, "a perturbation left the result unchanged");
        assertGt(total, 200);
    }

    function perturbStatement(WInput memory in_, WSpec memory s, bytes32 base)
        internal
        view
        returns (uint256 changed, uint256 total)
    {
        for (uint256 j; j < s.selectors.length; ++j) {
            uint256 old = s.selectors[j];
            s.selectors[j] = old ^ 1;
            (bool ok, bytes32 ret) = same(in_);
            ++total;
            if (!ok || ret != base) ++changed;
            s.selectors[j] = old;
        }
        // A sharer's own point is replaced by the shared array: perturb the owner only.
        for (uint256 j; s.share == 0 && j < s.point.length; ++j) {
            ++total;
            if (perturbCoordinate(in_, s.point, j, base)) ++changed;
        }
        // Values only contribute their length: changing it must revert in both.
        s.valuesLength += 1;
        (bool okv,) = same(in_);
        assertFalse(okv, "values length mismatch accepted");
        s.valuesLength -= 1;
    }

    function perturbCoordinate(WInput memory in_, uint256[] memory point, uint256 j, bytes32 base)
        internal
        view
        returns (bool changed)
    {
        uint256 old = point[j];
        point[j] = Packed.add(old, uint256(1) << 224);
        (bool ok, bytes32 ret) = same(in_);
        assertTrue(ok);
        changed = ret != base;
        point[j] = old;
    }

    // ---------------------------------------------------------------- rangeSumFrom unit

    function testRangeSumFromSequence() external view {
        for (uint256 seed; seed < 80; ++seed) {
            uint256 r = rnd(seed, 31);
            uint256 pointLen = 1 + r % 23;
            uint256[] memory point = elements(rnd(seed, 32), pointLen);
            uint256 ncalls = 1 + (r >> 8) % 10;
            uint256[4][] memory calls = new uint256[4][](ncalls);
            for (uint256 i; i < ncalls; ++i) {
                uint256 c = rnd(seed, 40 + i);
                uint256 depth = (c % 5 == 0) ? pointLen + (c >> 8) % 2 : pointLen - (c >> 8) % (pointLen < 4 ? pointLen + 1 : 4);
                (calls[i][0], calls[i][1]) = rangeShape(c >> 16, depth);
                if ((c >> 200) % 17 == 0) calls[i][1] = 256; // count bound
                calls[i][2] = depth;
                calls[i][3] = (c >> 210) % 3 == 0 ? uint256(1) << 224 : element(c);
            }
            uint256 gamma = element(rnd(seed, 33));
            (bool so, bytes memory ro) =
                address(range).staticcall(abi.encodeCall(RangeHarness.run, (0, point, gamma, calls)));
            (bool sn, bytes memory rn) =
                address(range).staticcall(abi.encodeCall(RangeHarness.run, (1, point, gamma, calls)));
            assertEq(so, sn, "rangeSumFrom accept/reject differs");
            assertEq(keccak256(ro), keccak256(rn), "rangeSumFrom result differs");
        }
    }
}
