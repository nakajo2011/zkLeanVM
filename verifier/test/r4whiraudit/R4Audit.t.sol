// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test } from "forge-std/Test.sol";
import { LeanVmWhir as NW } from "../../src/leanvm/LeanVmWhir.sol";
import { LeanVmWhirArithmetic as NA } from "../../src/leanvm/LeanVmWhirArithmetic.sol";
import { LeanVmWhirWeight as NWt } from "../../src/leanvm/LeanVmWhirWeight.sol";
import { LeanVmPolynomial as NP } from "../../src/leanvm/LeanVmPolynomial.sol";
import { LeanVmWhir as OW } from "../r4whir/orig/leanvm/LeanVmWhir.sol";
import { LeanVmWhirArithmetic as OA } from "../r4whir/orig/leanvm/LeanVmWhirArithmetic.sol";
import { LeanVmWhirWeight as OWt } from "../r4whir/orig/leanvm/LeanVmWhirWeight.sol";
import { LeanVmPolynomial as OP } from "../r4whir/orig/leanvm/LeanVmPolynomial.sol";
import { KoalaBearExt5 as OEF } from "../r4whir/orig/field/KoalaBearExt5.sol";

/// Independent audit of the round-4 WHIR change (3de643f) against the byte-identical HEAD~1
/// copies in test/r4whir/orig. Every comparison is success + return/revert data. Memory after
/// every input array and past the free pointer is filled with a canary (CANARY), so an
/// out-of-bounds read yields a visible value, never zero.

struct St {
    uint256 variables;
    uint256[] point;
    uint256[] selectors;
    uint256[] values;
    bool isNext;
    uint256 shareWith; // 0: own point array; k: share the point array of statement k-1 (same group order)
}

interface IA {
    function selectorSeq(uint256[] calldata point, uint256 depth, uint256[] calldata idx, uint256[] calldata cnt)
        external pure returns (uint256[] memory);
    function groups(St[][3] calldata g, uint256 gamma, uint256 theta, uint256 thetaPower, uint256[] calldata point)
        external pure returns (uint256);
    function cont(uint256[] calldata gammas, St[][] calldata st, uint256[][] calldata bp, uint256[][] calldata folding,
        uint256[] calldata point) external pure returns (uint256);
    function concat(uint256[][] calldata rows, uint256 length) external pure returns (uint256[] memory, uint256);
    function horner(uint256[] calldata c, uint256[] calldata pts, uint256[] calldata e) external pure returns (bool);
    function eqRaw(uint256[] calldata cache, uint256 pairs, uint256 variables, uint256 x) external pure returns (uint256);
}

abstract contract AB {
    uint256 internal constant CANARY = 0xc0ffee00c0ffee01c0ffee02c0ffee03c0ffee04c0ffee05c0ffee06c0ffee07;

    function _canary(uint256 words) internal pure {
        assembly ("memory-safe") {
            let p := mload(0x40)
            for { let i := 0 } lt(i, words) { i := add(i, 1) } { mstore(add(p, shl(5, i)), CANARY) }
        }
    }

    /// Copy with two canary words after it (inside the allocation, so later allocations do not
    /// overwrite them).
    function _cp(uint256[] calldata a) internal pure returns (uint256[] memory out) {
        out = a;
        assembly ("memory-safe") {
            let e := add(add(out, 32), shl(5, mload(out)))
            mstore(e, CANARY)
            mstore(add(e, 32), CANARY)
            mstore(0x40, add(e, 64))
        }
    }
}

contract NewA is IA, AB {
    function selectorSeq(uint256[] calldata point, uint256 depth, uint256[] calldata idx, uint256[] calldata cnt)
        external pure returns (uint256[] memory out)
    {
        uint256[] memory p = _cp(point);
        out = new uint256[](idx.length);
        NWt.Cache memory cache = NWt.initialize(depth);
        _canary(64);
        for (uint256 i; i < idx.length; ++i) out[i] = NWt.selector(cache, p, idx[i], cnt[i]);
    }

    function _st(St[] calldata s) internal pure returns (NW.Statement[] memory out) {
        out = new NW.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory pt = s[i].shareWith != 0 && s[i].shareWith <= i ? out[s[i].shareWith - 1].point : _cp(s[i].point);
            out[i] = NW.Statement(s[i].variables, pt, _cp(s[i].selectors), _cp(s[i].values), s[i].isNext);
        }
    }

    function groups(St[][3] calldata g, uint256 gamma, uint256 theta, uint256 thetaPower, uint256[] calldata point)
        external pure returns (uint256)
    {
        NW.Statement[][3] memory m;
        for (uint256 i; i < 3; ++i) m[i] = _st(g[i]);
        uint256[] memory p = _cp(point);
        _canary(128);
        return NW.evaluateThreeGroupWeights(m, gamma, theta, thetaPower, p);
    }

    function cont(uint256[] calldata gammas, St[][] calldata st, uint256[][] calldata bp, uint256[][] calldata folding,
        uint256[] calldata point) external pure returns (uint256)
    {
        NW.Constraints[] memory c = new NW.Constraints[](gammas.length);
        for (uint256 i; i < gammas.length; ++i) {
            c[i].gamma = gammas[i];
            c[i].statements = _st(st[i]);
            c[i].basePoints = _cp(bp[i]);
        }
        uint256[][] memory f = new uint256[][](folding.length);
        for (uint256 i; i < folding.length; ++i) f[i] = _cp(folding[i]);
        uint256[] memory p = _cp(point);
        _canary(512);
        return NW.sumContinuationWeights(c, f, p);
    }

    function concat(uint256[][] calldata rows, uint256 length) external pure returns (uint256[] memory, uint256) {
        uint256[][] memory r = new uint256[][](rows.length);
        for (uint256 i; i < rows.length; ++i) r[i] = _cp(rows[i]);
        _canary(64);
        return NW.concatenate(r, length);
    }

    function horner(uint256[] calldata c, uint256[] calldata pts, uint256[] calldata e) external pure returns (bool) {
        uint256[] memory cm = _cp(c);
        uint256[] memory pm = _cp(pts);
        uint256[] memory em = _cp(e);
        _canary(2 * c.length + 600);
        return NP.hornerBaseAllEqual(cm, pm, em);
    }

    function eqRaw(uint256[] calldata cache, uint256 pairs, uint256 variables, uint256 x) external pure returns (uint256) {
        uint256[] memory cm = _cp(cache);
        _canary(16);
        return NA.evaluateBaseEqFrom(cm, pairs, variables, x);
    }
}

contract OrigA is IA, AB {
    function selectorSeq(uint256[] calldata point, uint256 depth, uint256[] calldata idx, uint256[] calldata cnt)
        external pure returns (uint256[] memory out)
    {
        uint256[] memory p = _cp(point);
        out = new uint256[](idx.length);
        OWt.Cache memory cache = OWt.initialize(depth);
        _canary(64);
        for (uint256 i; i < idx.length; ++i) out[i] = OWt.selector(cache, p, idx[i], cnt[i]);
    }

    function _st(St[] calldata s) internal pure returns (OW.Statement[] memory out) {
        out = new OW.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory pt = s[i].shareWith != 0 && s[i].shareWith <= i ? out[s[i].shareWith - 1].point : _cp(s[i].point);
            out[i] = OW.Statement(s[i].variables, pt, _cp(s[i].selectors), _cp(s[i].values), s[i].isNext);
        }
    }

    function groups(St[][3] calldata g, uint256 gamma, uint256 theta, uint256 thetaPower, uint256[] calldata point)
        external pure returns (uint256)
    {
        OW.Statement[][3] memory m;
        for (uint256 i; i < 3; ++i) m[i] = _st(g[i]);
        uint256[] memory p = _cp(point);
        _canary(128);
        return OW.evaluateThreeGroupWeights(m, gamma, theta, thetaPower, p);
    }

    function cont(uint256[] calldata gammas, St[][] calldata st, uint256[][] calldata bp, uint256[][] calldata folding,
        uint256[] calldata point) external pure returns (uint256 sum)
    {
        OW.Constraints[] memory c = new OW.Constraints[](gammas.length);
        for (uint256 i; i < gammas.length; ++i) {
            c[i].gamma = gammas[i];
            c[i].statements = _st(st[i]);
            c[i].basePoints = _cp(bp[i]);
        }
        uint256[][] memory f = new uint256[][](folding.length);
        for (uint256 i; i < folding.length; ++i) f[i] = _cp(folding[i]);
        uint256[] memory p = _cp(point);
        _canary(512);
        // Verbatim the HEAD~1 loop of threeCommitmentRounds.
        uint256 skipped = f[0].length;
        for (uint256 i; i < c.length; ++i) {
            uint256[] memory rp = OP.slice(p, skipped, p.length - skipped);
            sum = OEF.add(sum, OW.evaluateContinuationWeights(c[i], rp));
            skipped += f[i + 1].length;
        }
    }

    function concat(uint256[][] calldata rows, uint256 length) external pure returns (uint256[] memory out, uint256 written) {
        uint256[][] memory r = new uint256[][](rows.length);
        for (uint256 i; i < rows.length; ++i) r[i] = _cp(rows[i]);
        _canary(64);
        // Verbatim the HEAD~1 loop of threeCommitmentRounds.
        out = new uint256[](length);
        for (uint256 i; i < r.length; ++i) {
            for (uint256 j; j < r[i].length; ++j) {
                out[written++] = r[i][j];
            }
        }
    }

    function horner(uint256[] calldata c, uint256[] calldata pts, uint256[] calldata e) external pure returns (bool) {
        uint256[] memory cm = _cp(c);
        uint256[] memory pm = _cp(pts);
        uint256[] memory em = _cp(e);
        _canary(2 * c.length + 600);
        return OP.hornerBaseAllEqual(cm, pm, em);
    }

    /// HEAD~1 evaluateBaseEq on the cache suffix that starts at pair `pairs` (the same words).
    function eqRaw(uint256[] calldata cache, uint256 pairs, uint256 variables, uint256 x) external pure returns (uint256) {
        uint256 from = 5 * pairs;
        if (from > cache.length) from = cache.length; // the new code's length require rejects these anyway
        uint256[] memory cm = _cp(cache[from:]);
        _canary(16);
        return OA.evaluateBaseEq(cm, variables, x);
    }
}

contract R4AuditTest is Test {
    uint256 internal constant P = 2_130_706_433;
    uint256 internal constant ONE = uint256(1) << 224;
    IA internal n;
    IA internal o;
    uint256 internal seed = 0xa0d17;
    uint256 internal compared;
    uint256 internal reverts;

    function setUp() public {
        n = new NewA();
        o = new OrigA();
    }

    function _r() internal returns (uint256) {
        seed = uint256(keccak256(abi.encode(seed)));
        return seed;
    }

    function _pack(uint256 a, uint256 b, uint256 c, uint256 d, uint256 e) internal pure returns (uint256) {
        return (a << 224) | (b << 192) | (c << 160) | (d << 128) | (e << 96);
    }

    function _ext() internal returns (uint256) {
        uint256 r = _r();
        if (r % 7 == 0) {
            uint256[4] memory L = [uint256(0), 1, P - 2, P - 1];
            return _pack(L[(r >> 8) & 3], L[(r >> 10) & 3], L[(r >> 12) & 3], L[(r >> 14) & 3], L[(r >> 16) & 3]);
        }
        return _pack(r % P, (r >> 40) % P, (r >> 80) % P, (r >> 120) % P, (r >> 160) % P);
    }

    function _same(bytes memory cd) internal returns (bool ok, bytes memory ret) {
        (bool okN, bytes memory rN) = address(n).staticcall(cd);
        (bool okO, bytes memory rO) = address(o).staticcall(cd);
        assertEq(okN, okO, "success differs");
        assertEq(rN, rO, "return/revert data differs");
        ++compared;
        if (!okN) ++reverts;
        return (okN, rN);
    }

    function _rep() internal {
        emit log_named_uint("compared", compared);
        emit log_named_uint("of which reverted", reverts);
    }

    function _pt(uint256 len) internal returns (uint256[] memory p) {
        p = new uint256[](len);
        for (uint256 i; i < len; ++i) p[i] = _ext();
    }

    // ------------------------------------------------ Weight.selector: key and --depth walk

    /// Every cache depth 0..10, every count 0..point.length+1, indices at and around 2^count,
    /// random call orders so the walk starts from every partially filled cache state.
    function testSelectorWalk() public {
        for (uint256 depth; depth <= 11; ++depth) {
            for (uint256 plen = 0; plen <= 12; plen += 1 + (depth & 1)) {
                uint256[] memory point = _pt(plen);
                uint256 calls = 40;
                uint256[] memory idx = new uint256[](calls);
                uint256[] memory cnt = new uint256[](calls);
                for (uint256 i; i < calls; ++i) {
                    uint256 r = _r();
                    cnt[i] = r % (plen + 2);
                    uint256 lim = cnt[i] >= 256 ? 0 : uint256(1) << cnt[i];
                    uint256 kind = (r >> 8) % 8;
                    idx[i] = kind == 0 ? lim : kind == 1 ? (lim == 0 ? 0 : lim - 1) : kind == 2 ? type(uint256).max
                        : (lim == 0 ? 0 : (r >> 16) % lim);
                }
                // Valid-only sequence (fills the cache), then the mixed one (stops at its first revert).
                uint256[] memory vIdx = new uint256[](calls);
                uint256[] memory vCnt = new uint256[](calls);
                uint256 v;
                for (uint256 i; i < calls; ++i) {
                    if (cnt[i] <= plen && idx[i] < (uint256(1) << cnt[i])) { vIdx[v] = idx[i]; vCnt[v] = cnt[i]; ++v; }
                }
                assembly ("memory-safe") { mstore(vIdx, v) mstore(vCnt, v) }
                _same(abi.encodeCall(IA.selectorSeq, (point, depth, vIdx, vCnt)));
                _same(abi.encodeCall(IA.selectorSeq, (point, depth, idx, cnt)));
            }
        }
        // Exhaustive small: depth 0..4, point length 4, every (count, index) pair, both orders.
        uint256[] memory p4 = _pt(4);
        for (uint256 depth; depth <= 4; ++depth) {
            uint256[] memory idx = new uint256[](31);
            uint256[] memory cnt = new uint256[](31);
            uint256 k;
            for (uint256 c; c <= 4; ++c) for (uint256 i; i < (uint256(1) << c); ++i) { idx[k] = i; cnt[k] = c; ++k; }
            _same(abi.encodeCall(IA.selectorSeq, (p4, depth, idx, cnt)));
            for (uint256 a; a < 31; ++a) { (idx[a], idx[30 - a]) = (idx[30 - a], idx[a]); (cnt[a], cnt[30 - a]) = (cnt[30 - a], cnt[a]); }
            _same(abi.encodeCall(IA.selectorSeq, (p4, depth, idx, cnt)));
        }
        _rep();
    }

    // ------------------------------------------------ evaluateThreeGroupWeights shapes

    function _sel(uint256 kind, uint256 count, uint256 sdepth) internal returns (uint256[] memory s) {
        s = new uint256[](count);
        uint256 lim = sdepth >= 256 ? type(uint256).max : (uint256(1) << sdepth);
        uint256 first;
        if (kind == 0) { // consecutive from a random aligned/unaligned start inside the cube
            first = lim > count ? _r() % (lim - count + 1) : 0;
            for (uint256 j; j < count; ++j) s[j] = first + j;
        } else if (kind == 1) { // consecutive run that would wrap 2^256
            first = type(uint256).max - (_r() % (count + 1));
            for (uint256 j; j < count; ++j) { unchecked { s[j] = first + j; } }
        } else if (kind == 2) { // interleaved cube (count 16 expected)
            first = sdepth >= 4 && lim >= 16 ? (_r() % (lim >> 4)) << 4 : 0;
            for (uint256 j; j < count; ++j) s[j] = first + (j >> 1) + ((j & 1) << 3);
        } else if (kind == 3) { // interleaved at the top of the word
            first = type(uint256).max - 15;
            for (uint256 j; j < count; ++j) { unchecked { s[j] = first + (j >> 1) + ((j & 1) << 3); } }
        } else if (kind == 4) { // random inside the cube, possibly duplicates
            for (uint256 j; j < count; ++j) s[j] = lim == 0 ? 0 : _r() % lim;
        } else { // random words
            for (uint256 j; j < count; ++j) s[j] = _r() >> (_r() % 256);
        }
    }

    function _stmt(uint256 plen, uint256 shape, bool bad) internal returns (St memory s) {
        uint256 r = _r();
        // statement point length: 0..plen; when `bad`, sometimes plen+1 (WEIGHT_DIM) etc.
        uint256 sl = (bad && r % 7 == 0) ? plen + 1 : (plen == 0 ? 0 : r % (plen + 1));
        s.variables = bad && (r >> 8) % 11 == 0 ? plen + 1 : plen;
        s.point = _pt(sl);
        uint256 sdepth = plen >= sl ? plen - sl : 0;
        uint256[8] memory C = [uint256(0), 1, 2, 3, 4, 16, 255, 256];
        uint256 count = shape == 2 || shape == 3 ? 16 : C[(r >> 16) % 8];
        if (count > 40 && (bad ? (r >> 24) % 4 != 0 : (r >> 24) % 8 != 0)) count = (r >> 28) % 20;
        if (!bad && count == 256) count = 255;
        if (!bad && shape == 2 && sdepth < 4) { shape = 4; count = (r >> 56) % 6; }
        if (!bad && shape == 0 && sdepth < 9 && count > (uint256(1) << sdepth)) count = uint256(1) << sdepth;
        s.selectors = _sel(shape, count, sdepth);
        s.values = new uint256[](bad && (r >> 40) % 9 == 0 ? count + 1 : count);
        s.isNext = (r >> 48) % 5 == 0;
    }

    /// 2000 three-group shapes: 3/4 well-formed (selectors inside the cube: consecutive, interleaved,
    /// random/duplicate), 1/4 with malformed statements (wrapping runs, top-of-word interleaved
    /// cubes, random words, point longer than the evaluation point, count 256, length mismatch).
    function testGroupWeightShapes() public {
        uint256 okCases;
        for (uint256 rep; rep < 2000; ++rep) {
            bool bad = rep % 4 == 3;
            uint256 plen = _r() % 12;
            uint256[] memory point = _pt(plen);
            St[][3] memory g;
            for (uint256 i; i < 3; ++i) {
                uint256 cnt = _r() % 4;
                g[i] = new St[](cnt);
                for (uint256 j; j < cnt; ++j) {
                    uint256[3] memory good = [uint256(0), 2, 4];
                    g[i][j] = _stmt(plen, bad ? _r() % 6 : good[_r() % 3], bad);
                    if (j != 0 && _r() % 3 == 0) {
                        g[i][j].shareWith = 1 + _r() % j;
                        g[i][j].point = g[i][g[i][j].shareWith - 1].point;
                    }
                }
            }
            (bool ok,) = _same(abi.encodeCall(IA.groups, (g, _ext(), _ext(), _ext(), point)));
            if (ok) ++okCases;
        }
        emit log_named_uint("accepted shapes", okCases);
        _rep();
    }

    // ------------------------------------------------ shared base-eq cache over fold schedules

    function _contCase(uint256[] memory foldLens, uint256 rounds, uint256 bpMode, uint256 malformed) internal {
        uint256[][] memory folding = new uint256[][](rounds + 2);
        uint256 total;
        for (uint256 i; i < rounds + 2; ++i) { folding[i] = _pt(foldLens[i]); total += foldLens[i]; }
        uint256[] memory point = new uint256[](total);
        uint256 at;
        for (uint256 i; i < rounds + 2; ++i) for (uint256 j; j < folding[i].length; ++j) point[at++] = folding[i][j];
        uint256[] memory gammas = _pt(rounds);
        St[][] memory st = new St[][](rounds);
        uint256[][] memory bp = new uint256[][](rounds);
        uint256 skipped = foldLens[0];
        for (uint256 i; i < rounds; ++i) {
            uint256 vars = total >= skipped ? total - skipped : 0;
            uint256 nb = bpMode == 0 ? 1 + _r() % 4 : (bpMode == 1 ? (_r() % 2 == 0 ? 0 : 1 + _r() % 3) : (i % 2 == 0 ? 0 : 2));
            bp[i] = new uint256[](nb);
            for (uint256 j; j < nb; ++j) { uint256 r = _r(); bp[i][j] = r % 5 == 0 ? (r >> 8) % 3 : (r % 5 == 1 ? P - 1 - (r >> 8) % 2 : (r >> 16) % P); }
            st[i] = new St[](_r() % 3);
            for (uint256 j; j < st[i].length; ++j) {
                st[i][j].variables = vars;
                st[i][j].point = _pt(vars);
                st[i][j].selectors = new uint256[](1);
                st[i][j].values = new uint256[](1);
            }
            skipped += foldLens[i + 1];
        }
        if (malformed == 1) { uint256 r = _r() % rounds; if (bp[r].length != 0) bp[r][bp[r].length - 1] = P + (_r() % 3); }
        if (malformed == 2 && total != 0) assembly ("memory-safe") { mstore(point, sub(mload(point), 1)) }
        _same(abi.encodeCall(IA.cont, (gammas, st, bp, folding, point)));
    }

    /// Fold schedules [first, next x rounds, final] as threeCommitmentRounds builds them, for
    /// first, next in 0..6, final 0..3, rounds 1..5; plus fully non-uniform schedules.
    function testContinuationSchedules() public {
        for (uint256 first; first <= 6; ++first) {
            for (uint256 next; next <= 6; ++next) {
                for (uint256 rounds = 1; rounds <= 5; ++rounds) {
                    uint256[] memory f = new uint256[](rounds + 2);
                    f[0] = first;
                    for (uint256 i = 1; i <= rounds; ++i) f[i] = next;
                    f[rounds + 1] = (first + next + rounds) % 4;
                    _contCase(f, rounds, (first + next + rounds) % 3, 0);
                }
            }
        }
        for (uint256 rep; rep < 300; ++rep) {
            uint256 rounds = 1 + _r() % 5;
            uint256[] memory f = new uint256[](rounds + 2);
            for (uint256 i; i < rounds + 2; ++i) f[i] = _r() % 7;
            _contCase(f, rounds, rep % 3, rep % 4 == 3 ? 1 + (rep / 4) % 2 : 0);
        }
        _rep();
    }

    // ------------------------------------------------ concatenate

    function testConcatAll() public {
        for (uint256 rows; rows <= 5; ++rows) {
            for (uint256 m; m < 5 ** rows && m < 700; ++m) {
                uint256[][] memory r = new uint256[][](rows);
                uint256 total;
                uint256 mm = m;
                for (uint256 i; i < rows; ++i) { r[i] = _pt(mm % 5); total += mm % 5; mm /= 5; }
                for (uint256 len; len <= total + 2; ++len) _same(abi.encodeCall(IA.concat, (r, len)));
            }
        }
        _rep();
    }

    // ------------------------------------------------ hornerBaseAllEqual

    function _hcase(uint256 len, uint256 count, uint256 mode) internal {
        uint256[] memory c = new uint256[](len);
        for (uint256 i; i < len; ++i) {
            c[i] = mode == 1 ? _pack(P - 1, P - 1, P - 1, P - 1, P - 1) : _ext();
        }
        uint256[] memory pts = new uint256[](count);
        uint256[] memory e = new uint256[](count);
        for (uint256 k; k < count; ++k) {
            pts[k] = mode == 1 ? P - 1 - (k % 3) : (k == 0 ? 0 : (k == 1 ? 1 : _r() % P));
            e[k] = OP.hornerBase(c, pts[k]);
        }
        (bool ok, bytes memory ret) = _same(abi.encodeCall(IA.horner, (c, pts, e)));
        if (len <= 1024) assertTrue(ok && abi.decode(ret, (bool)), "horner must accept the reference values");
        if (count != 0 && len <= 1024) {
            uint256 k = _r() % count;
            uint256 lanes = _r() % 5;
            e[k] = OEF.add(e[k], uint256(1) << (224 - 32 * lanes));
            (, ret) = _same(abi.encodeCall(IA.horner, (c, pts, e)));
            assertFalse(abi.decode(ret, (bool)), "horner must reject a changed value");
        }
    }

    function testHornerEveryLength() public {
        for (uint256 len; len <= 70; ++len) _hcase(len, len % 4, 0);
        for (uint256 len = 1016; len <= 1026; ++len) _hcase(len, 2, len % 2);
        _hcase(512, 3, 1);
        _hcase(1024, 3, 1);
        _rep();
    }

    /// Raw coefficient words (any 256-bit value, lanes masked to 32 bits by the spread) and raw
    /// points: the new loop must still equal the old one exactly (full-domain equivalence).
    function testHornerRawWords() public {
        for (uint256 rep; rep < 120; ++rep) {
            uint256 len = rep < 20 ? rep : _r() % 1030;
            uint256[] memory c = new uint256[](len);
            for (uint256 i; i < len; ++i) c[i] = rep % 3 == 0 ? type(uint256).max : _r();
            uint256[] memory pts = new uint256[](3);
            uint256[] memory e = new uint256[](3);
            for (uint256 k; k < 3; ++k) { pts[k] = k == 2 ? P + _r() % 5 : _r() % P; e[k] = _r(); }
            _same(abi.encodeCall(IA.horner, (c, pts, e)));
        }
        _rep();
    }

    // ------------------------------------------------ evaluateBaseEqFrom on raw caches

    /// Any 256-bit cache words, any (pairs, variables) incl. wrong lengths: new evaluateBaseEqFrom
    /// equals HEAD~1 evaluateBaseEq on the same words from pair `pairs` on (when the length check
    /// passes) and reverts EQ_CACHE identically otherwise (pairs = 0 compared exactly).
    function testEqRawFullDomain() public {
        for (uint256 rep; rep < 3000; ++rep) {
            uint256 total = _r() % 8;
            uint256 pairs = _r() % (total / 2 + 2);
            uint256 len = 5 * (total / 2) + 1;
            if (rep % 17 == 0) len = len + (_r() % 3) - 1;
            uint256[] memory cache = new uint256[](len);
            uint256 mode = rep % 4;
            for (uint256 i; i < len; ++i) {
                cache[i] = mode == 0 ? _r() : mode == 1 ? type(uint256).max : mode == 2 ? (_r() & 0x7fffffff7fffffff7fffffff7fffffff) : _ext();
            }
            uint256 v = total >= 2 * pairs ? total - 2 * pairs : _r() % 3;
            uint256 x = rep % 11 == 0 ? P + _r() % 3 : (rep % 5 == 0 ? P - 1 : _r() % P);
            bytes memory cd = abi.encodeCall(IA.eqRaw, (cache, pairs, v, x));
            (bool okN, bytes memory rN) = address(n).staticcall(cd);
            (bool okO, bytes memory rO) = address(o).staticcall(cd);
            if (pairs == 0 || okN) {
                assertEq(okN, okO, "eq success differs");
                assertEq(rN, rO, "eq data differs");
            } else {
                // pairs > 0 and the new length check rejected: old sees a shorter cache and must
                // either reject too or be outside the new function's domain (no equality claimed).
                assertEq(rN, abi.encodeWithSignature("Error(string)", "EQ_CACHE"));
            }
            ++compared;
        }
        _rep();
    }
}
