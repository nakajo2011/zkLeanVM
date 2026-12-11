// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// Independent audit of the round-3 initial-weights change (commit "Initial weights: carry running
// gamma through rangeSum, one suffix table per depth").
//  * NaiveWeights: the definition, with no cache, no range splitting, no suffix table, no
//    squares table: sum over every claim (group g, statement t, selector j) of
//      thetaPower * theta^g * gamma^(P_t + j) * sel(selectors[j], depth_t) * common_t
//    where P_t = sum of the selector counts of the earlier statements of group g,
//    sel(i, d) = prod_{e<d} (bit_{d-1-e}(i) ? x_e : 1 - x_e) over the evaluation point x,
//    common_t = prod_k eq(claim_k, x_{depth+k}) (eq = 1 - a - b + 2ab) or, for isNext,
//    Poly.next(claim, x[depth..]). gamma^e is a running product (one mul per claim).
//  * Boolean points make every sel/eq exactly 0 or 1, so the result is a sum of distinct
//    monomials theta^g gamma^e: agreement with the oracle at a random gamma, theta proves the
//    multiset of (g, e) per matched claim is identical except with probability < 2^-140
//    (Schwartz-Zippel, degree < 2^12 over a field of size p^5 ~ 2^155).
//  * Bulk differential old (byte-identical HEAD~1 copy) vs new on adversarial shapes.
import { R3WeightsDiffTest, WSpec, WInput, NThree, OThree } from "../r3weights/R3WeightsDiff.t.sol";
import { KoalaBearExt5 as EF } from "../../src/field/KoalaBearExt5.sol";
import { KoalaBearPackedField as Packed } from "../../src/field/KoalaBearPackedField.sol";
import { LeanVmPolynomial as Poly } from "../../src/leanvm/LeanVmPolynomial.sol";

contract NaiveWeights {
    uint256 internal constant ONE = uint256(1) << 224;

    function run(bytes calldata blob) external pure returns (uint256 out) {
        WInput memory in_ = abi.decode(blob, (WInput));
        WSpec[][3] memory groups = [in_.a, in_.b, in_.c];
        uint256[][] memory points = new uint256[][](in_.a.length + in_.b.length + in_.c.length);
        uint256 at;
        uint256 tp = in_.thetaPower;
        uint256[] memory x = in_.point;
        for (uint256 g; g < 3; ++g) {
            uint256 gp = ONE; // gamma^(P_t + j), advanced once per claim
            for (uint256 t; t < groups[g].length; ++t) {
                WSpec memory s = groups[g][t];
                uint256[] memory p = s.share != 0 && s.share <= at ? points[s.share - 1] : s.point;
                points[at++] = p;
                uint256 depth = x.length - p.length;
                uint256 common;
                if (s.isNext) {
                    uint256[] memory y = new uint256[](p.length);
                    for (uint256 k; k < p.length; ++k) y[k] = x[depth + k];
                    common = Poly.next(p, y);
                } else {
                    common = ONE;
                    for (uint256 k; k < p.length; ++k) {
                        uint256 a = p[k];
                        uint256 b = x[depth + k];
                        uint256 ab = EF.mulReference(a, b);
                        common = EF.mulReference(common, EF.add(EF.sub(EF.sub(ONE, a), b), EF.add(ab, ab)));
                    }
                }
                for (uint256 j; j < s.selectors.length; ++j) {
                    uint256 sel = ONE;
                    uint256 idx = s.selectors[j];
                    for (uint256 e; e < depth; ++e) {
                        uint256 bit = (idx >> (depth - 1 - e)) & 1;
                        sel = EF.mulReference(sel, bit == 1 ? x[e] : EF.sub(ONE, x[e]));
                    }
                    out = EF.add(out, EF.mulReference(EF.mulReference(tp, gp), EF.mulReference(sel, common)));
                    gp = EF.mulReference(gp, in_.gamma);
                }
            }
            tp = EF.mulReference(tp, in_.theta);
        }
    }
}

contract R3WeightsOracleTest is R3WeightsDiffTest {
    NaiveWeights internal naive;

    function setUpOracle() internal {
        if (address(naive) == address(0)) naive = new NaiveWeights();
    }

    function lane0One(uint256 v) internal pure returns (uint256) {
        return (v & ~(uint256(0xffffffff) << 224)) | (uint256(1) << 224);
    }

    /// old == new == naive whenever old accepts.
    function oracleCase(WInput memory in_) internal returns (bool ok) {
        bytes32 h;
        (ok, h) = same(in_);
        if (!ok) return false;
        uint256 m = freePointer();
        bytes memory data = abi.encodeCall(NThree.run, (abi.encode(in_)));
        (bool sv, bytes memory rv) = address(naive).staticcall(data);
        assertTrue(sv, "naive reverted on an accepted shape");
        assertEq(keccak256(rv), h, "new/old differ from the naive oracle");
        release(m);
    }

    function boolify(uint256[] memory v, uint256 seed) internal pure {
        for (uint256 i; i < v.length; ++i) v[i] = rnd(seed, 7000 + i) % 2 == 0 ? 0 : ONE_;
    }

    uint256 internal constant ONE_ = uint256(1) << 224;

    function boolifyAll(WInput memory in_, uint256 seed) internal pure {
        boolify(in_.point, seed);
        WSpec[][3] memory gs = [in_.a, in_.b, in_.c];
        for (uint256 g; g < 3; ++g) {
            for (uint256 i; i < gs[g].length; ++i) boolify(gs[g][i].point, rnd(seed, 100 * g + i));
        }
    }

    function oracleCount() internal view returns (uint256) {
        return vm.envOr("R3AUDIT_FULL", uint256(0)) == 0 ? 300 : 1500;
    }

    function testOracleAuthorShapes() external {
        setUpOracle();
        uint256 accepted;
        // 1500 shapes need `--gas-limit 9e18` (R3AUDIT_FULL=1 in gas/r3audit/run.sh); 300 by default.
        for (uint256 seed; seed < oracleCount(); ++seed) {
            uint256 r = rnd(seed, 0);
            uint256 pointLen = r % 4 == 0 ? (r >> 8) % 24 : (r >> 8) % 12;
            uint256 m = freePointer();
            WInput memory in_ = input(seed, pointLen, (r >> 16) % 13, (r >> 24) % 5, (r >> 32) % 7);
            if ((r >> 40) % 3 == 0) boolifyAll(in_, seed);
            if (oracleCase(in_)) ++accepted;
            release(m);
        }
        assertGt(accepted, (oracleCount() * 4) / 15, "too few accepted");
    }

    function testOracleRealistic() external {
        setUpOracle();
        for (uint256 seed; seed < 8; ++seed) {
            WInput memory in_ = realistic(seed);
            assertTrue(oracleCase(in_), "realistic accepted");
            boolifyAll(in_, seed);
            assertTrue(oracleCase(in_), "realistic boolean accepted");
        }
    }

    function testOracleAdversarial() external {
        setUpOracle();
        uint256 accepted;
        // 1500 shapes need `--gas-limit 9e18` (R3AUDIT_FULL=1 in gas/r3audit/run.sh); 300 by default.
        for (uint256 seed; seed < oracleCount(); ++seed) {
            uint256 m = freePointer();
            WInput memory in_ = adv(seed, true);
            if (oracleCase(in_)) ++accepted;
            release(m);
        }
        assertGt(accepted, (oracleCount() * 14) / 15, "adversarial well-formed shapes must be accepted");
    }

    // ------------------------------------------------------------ adversarial generator

    function coord(uint256 seed) internal pure returns (uint256 v) {
        uint256 r = seed % 8;
        if (r == 0) return 0;
        if (r == 1) return ONE_;
        v = element(rnd(seed, 1));
        if (r == 2) v = lane0One(v); // lane 0 == 1, other lanes random: not ONE
    }

    function coords(uint256 seed, uint256 len, bool boolean) internal pure returns (uint256[] memory out) {
        out = new uint256[](len);
        for (uint256 i; i < len; ++i) {
            out[i] = boolean ? (rnd(seed, i) % 2 == 0 ? 0 : ONE_) : coord(rnd(seed, i));
        }
    }

    function adv(uint256 seed, bool wellFormed) internal pure returns (WInput memory in_) {
        uint256 r = rnd(seed, 0xad);
        uint256 mode = r % 5; // 0 random, 1 all distinct depths, 2 one depth, 3 two depths, 4 boolean
        uint256 pointLen = (r >> 8) % 3 == 0 ? (r >> 16) % 6 : 8 + (r >> 16) % 25;
        bool boolean = mode == 4;
        in_.point = coords(rnd(seed, 1), pointLen, boolean);
        in_.gamma = element(rnd(seed, 4));
        in_.theta = element(rnd(seed, 5));
        in_.thetaPower = element(rnd(seed, 6));
        uint256[3] memory n = [(r >> 24) % 9, (r >> 28) % 6, (r >> 32) % 7];
        WSpec[][3] memory gs;
        uint256 at;
        uint256 total = n[0] + n[1] + n[2];
        uint256[] memory depths = new uint256[](total);
        for (uint256 i; i < total; ++i) {
            uint256 q = rnd(seed, 300 + i);
            if (mode == 1) depths[i] = pointLen >= total ? pointLen - i : q % (pointLen + 1);
            else if (mode == 2) depths[i] = pointLen >= 8 ? 8 : pointLen;
            else if (mode == 3) depths[i] = q % 2 == 0 ? pointLen : (pointLen >= 9 ? 9 : pointLen / 2);
            else depths[i] = q % (pointLen + 1);
        }
        for (uint256 g; g < 3; ++g) {
            gs[g] = new WSpec[](n[g]);
            for (uint256 i; i < n[g]; ++i) {
                gs[g][i] = advSpec(rnd(seed, 500 + at), pointLen, depths[at], boolean, at, gs, g, i);
                ++at;
            }
        }
        in_.a = gs[0];
        in_.b = gs[1];
        in_.c = gs[2];
        if (!wellFormed) malform(in_, rnd(seed, 0xbad));
    }

    function advSpec(
        uint256 q,
        uint256 pointLen,
        uint256 depth,
        bool boolean,
        uint256 at,
        WSpec[][3] memory gs,
        uint256 g,
        uint256 i
    ) internal pure returns (WSpec memory s) {
        s.variables = pointLen;
        s.point = coords(rnd(q, 1), pointLen - depth, boolean);
        uint256 limit = uint256(1) << depth;
        uint256 kind = (q >> 8) % 8;
        if (kind < 4 && limit >= 4) {
            uint256 cm = (q >> 12) % 5;
            uint256 maxC = limit > 255 ? 255 : limit;
            uint256 count = cm == 0 ? maxC : cm == 1 ? (uint256(1) << (2 + (q >> 16) % 6)) : 4 + (q >> 16) % (maxC - 3);
            if (count > maxC) count = maxC;
            uint256 room = limit - count;
            uint256 fm = (q >> 24) % 5;
            uint256 first = fm == 0 ? 0 : fm == 1 ? room : fm == 2 ? ((q >> 32) % (room + 1)) | 1 : (q >> 32) % (room + 1);
            if (fm == 4) first = first & ~uint256(3) | 2; // unaligned by 2
            if (first > room) first = room;
            s.selectors = consecutive(first, count);
        } else if (kind == 4 && depth >= 4) {
            uint256 base = ((q >> 48) % (uint256(1) << (depth - 4))) << 4;
            s.selectors = new uint256[](16);
            for (uint256 j; j < 8; ++j) {
                s.selectors[2 * j] = base + j;
                s.selectors[2 * j + 1] = base + 8 + j;
            }
        } else {
            uint256 count = (q >> 48) % 4; // 0..3 (non-range: < 4)
            if (kind == 5) count = 1;
            if (kind == 6 && limit >= 4) count = 4 + (q >> 52) % (limit >= 8 ? 3 : 1); // 4..6, not consecutive
            s.selectors = new uint256[](count);
            for (uint256 j; j < count; ++j) s.selectors[j] = rnd(q, 50 + j) % limit;
            if (kind == 6 && count >= 4) {
                // descending consecutive run: fails the consecutive test, Horner path
                uint256 f = (q >> 60) % (limit - count + 1);
                for (uint256 j; j < count; ++j) s.selectors[j] = f + count - 1 - j;
            }
        }
        s.valuesLength = s.selectors.length;
        s.isNext = (q >> 100) % 5 == 0;
        // Point sharing: reuse an earlier point of the same length (same pointer), sometimes.
        if ((q >> 110) % 3 == 0) {
            uint256 idx;
            for (uint256 gg; gg <= g; ++gg) {
                uint256 lim = gg == g ? i : gs[gg].length;
                for (uint256 ii; ii < lim; ++ii) {
                    ++idx;
                    if (gs[gg][ii].point.length == s.point.length && gs[gg][ii].share == 0) {
                        s.share = idx;
                    }
                }
            }
            if (s.share > at) s.share = 0;
        }
    }

    function malform(WInput memory in_, uint256 q) internal pure {
        WSpec[][3] memory gs = [in_.a, in_.b, in_.c];
        uint256 g = q % 3;
        if (gs[g].length == 0) return;
        WSpec memory s = gs[g][(q >> 8) % gs[g].length];
        uint256 how = (q >> 16) % 7;
        uint256 depth = in_.point.length >= s.point.length ? in_.point.length - s.point.length : 0;
        if (how == 0) s.valuesLength += 1; // STATEMENT_LENGTH
        else if (how == 1) s.variables += 1; // WEIGHT_DIM
        else if (how == 2 && s.selectors.length != 0) s.selectors[s.selectors.length - 1] += uint256(1) << depth; // SELECTOR (range end past limit / non-range)
        else if (how == 3) { s.selectors = consecutive((q >> 24) % 8, 256); s.valuesLength = 256; } // count 256
        else if (how == 4 && s.selectors.length >= 4 && s.selectors[0] + s.selectors.length <= (uint256(1) << depth)) { // shift range one past the limit
            uint256 limit = uint256(1) << depth;
            uint256 shift = limit - s.selectors[0] - s.selectors.length + 1;
            for (uint256 j; j < s.selectors.length; ++j) s.selectors[j] += shift;
        }
        else if (how == 5) { // interleaved with depth < 4
            s.selectors = new uint256[](16);
            for (uint256 j; j < 8; ++j) { s.selectors[2 * j] = j; s.selectors[2 * j + 1] = 8 + j; }
            s.valuesLength = 16;
            s.point = new uint256[](in_.point.length >= 3 ? in_.point.length - 3 : 0);
            s.share = 0;
        } else {
            s.point = new uint256[](in_.point.length + 1); // WEIGHT_DIM
            s.share = 0;
        }
    }

    // ------------------------------------------------------------ bulk differential

    function bulk(uint256 lo, uint256 hi) internal view {
        // Full 10k-shape shards need `--gas-limit 9e18` (gas/r3audit/run.sh sets R3AUDIT_FULL=1);
        // the default suite runs the first 300 shapes of each shard.
        if (vm.envOr("R3AUDIT_FULL", uint256(0)) == 0) hi = lo + 300;
        uint256 accepted;
        for (uint256 seed = lo; seed < hi; ++seed) {
            uint256 m = freePointer();
            (bool ok,) = same(adv(seed, seed % 4 != 0));
            if (ok) ++accepted;
            release(m);
        }
        assertGt(accepted, (hi - lo) / 2, "too few accepted");
    }

    function bulkAuthor(uint256 lo, uint256 hi) internal view {
        // Full 10k-shape shards need `--gas-limit 9e18` (gas/r3audit/run.sh sets R3AUDIT_FULL=1);
        // the default suite runs the first 300 shapes of each shard.
        if (vm.envOr("R3AUDIT_FULL", uint256(0)) == 0) hi = lo + 300;
        for (uint256 seed = lo; seed < hi; ++seed) {
            uint256 r = rnd(seed, 0);
            uint256 pointLen = r % 4 == 0 ? (r >> 8) % 24 : (r >> 8) % 12;
            uint256 m = freePointer();
            same(input(seed, pointLen, (r >> 16) % 13, (r >> 24) % 5, (r >> 32) % 7));
            release(m);
        }
    }

    uint256 internal constant B = 10000;

    function testBulk00() external view { bulk(1e6 + 0 * B, 1e6 + 1 * B); }
    function testBulk01() external view { bulk(1e6 + 1 * B, 1e6 + 2 * B); }
    function testBulk02() external view { bulk(1e6 + 2 * B, 1e6 + 3 * B); }
    function testBulk03() external view { bulk(1e6 + 3 * B, 1e6 + 4 * B); }
    function testBulk04() external view { bulk(1e6 + 4 * B, 1e6 + 5 * B); }
    function testBulk05() external view { bulk(1e6 + 5 * B, 1e6 + 6 * B); }
    function testBulk06() external view { bulk(1e6 + 6 * B, 1e6 + 7 * B); }
    function testBulk07() external view { bulk(1e6 + 7 * B, 1e6 + 8 * B); }
    function testBulk08() external view { bulk(1e6 + 8 * B, 1e6 + 9 * B); }
    function testBulk09() external view { bulk(1e6 + 9 * B, 1e6 + 10 * B); }
    function testBulk10() external view { bulk(1e6 + 10 * B, 1e6 + 11 * B); }
    function testBulk11() external view { bulk(1e6 + 11 * B, 1e6 + 12 * B); }
    function testBulk12() external view { bulk(1e6 + 12 * B, 1e6 + 13 * B); }
    function testBulk13() external view { bulk(1e6 + 13 * B, 1e6 + 14 * B); }
    function testBulk14() external view { bulk(1e6 + 14 * B, 1e6 + 15 * B); }
    function testBulk15() external view { bulk(1e6 + 15 * B, 1e6 + 16 * B); }
    function testBulk16() external view { bulk(1e6 + 16 * B, 1e6 + 17 * B); }
    function testBulk17() external view { bulk(1e6 + 17 * B, 1e6 + 18 * B); }
    function testBulk18() external view { bulk(1e6 + 18 * B, 1e6 + 19 * B); }
    function testBulk19() external view { bulk(1e6 + 19 * B, 1e6 + 20 * B); }
    function testBulkA0() external view { bulkAuthor(2e6 + 0 * B, 2e6 + 1 * B); }
    function testBulkA1() external view { bulkAuthor(2e6 + 1 * B, 2e6 + 2 * B); }
    function testBulkA2() external view { bulkAuthor(2e6 + 2 * B, 2e6 + 3 * B); }
    function testBulkA3() external view { bulkAuthor(2e6 + 3 * B, 2e6 + 4 * B); }
    function testBulkA4() external view { bulkAuthor(2e6 + 4 * B, 2e6 + 5 * B); }
    function testBulkA5() external view { bulkAuthor(2e6 + 5 * B, 2e6 + 6 * B); }
    function testBulkA6() external view { bulkAuthor(2e6 + 6 * B, 2e6 + 7 * B); }
    function testBulkA7() external view { bulkAuthor(2e6 + 7 * B, 2e6 + 8 * B); }
    function testBulkA8() external view { bulkAuthor(2e6 + 8 * B, 2e6 + 9 * B); }
    function testBulkA9() external view { bulkAuthor(2e6 + 9 * B, 2e6 + 10 * B); }

    /// Quick smoke versions for fault injection (same generators, fewer seeds).
    function testQuickAdversarial() external view { bulk(0, 3000); }
}
