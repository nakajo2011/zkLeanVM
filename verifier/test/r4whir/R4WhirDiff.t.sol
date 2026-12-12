// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test } from "forge-std/Test.sol";
import { LeanVmWhir as NW } from "../../src/leanvm/LeanVmWhir.sol";
import { LeanVmWhirArithmetic as NA } from "../../src/leanvm/LeanVmWhirArithmetic.sol";
import { LeanVmWhirWeight as NWt } from "../../src/leanvm/LeanVmWhirWeight.sol";
import { LeanVmPolynomial as NP } from "../../src/leanvm/LeanVmPolynomial.sol";
import { LeanVmWhir as OW } from "./orig/leanvm/LeanVmWhir.sol";
import { LeanVmWhirArithmetic as OA } from "./orig/leanvm/LeanVmWhirArithmetic.sol";
import { LeanVmWhirWeight as OWt } from "./orig/leanvm/LeanVmWhirWeight.sol";
import { LeanVmPolynomial as OP } from "./orig/leanvm/LeanVmPolynomial.sol";
import { KoalaBearExt5 as OEF } from "./orig/field/KoalaBearExt5.sol";
import { LeanVmTranscript as NT } from "../../src/leanvm/LeanVmTranscript.sol";

/// Round 4 (WHIR side): the rewritten library functions against byte-identical pre-change copies
/// (test/r4whir/orig = src at 4b39ef1), compared on success + return/revert data, on valid and
/// malformed inputs, with poisoned memory after every array the hoisted checks guard.

struct S {
    uint256 variables;
    uint256[] point;
    uint256[] selectors;
    uint256[] values;
    bool isNext;
}

interface IH {
    function prepare(uint256[] calldata point, uint256 offset, uint256 variables)
        external
        pure
        returns (uint256[] memory);
    function eqFrom(uint256[] calldata point, uint256 pairs, uint256 x)
        external
        pure
        returns (uint256);
    function hornerAll(
        uint256[] calldata c,
        uint256[] calldata pts,
        uint256[] calldata expected,
        uint256 poison
    ) external pure returns (bool);
    function concat(uint256[][] calldata rows, uint256 length, uint256 poison)
        external
        pure
        returns (uint256[] memory, uint256);
    function selectors(
        uint256[] calldata point,
        uint256 depth,
        uint256[] calldata idx,
        uint256[] calldata cnt
    ) external pure returns (uint256[] memory);
    function groupWeights(
        S[][3] calldata groups,
        uint256 gamma,
        uint256 theta,
        uint256 thetaPower,
        uint256[] calldata point
    ) external pure returns (uint256);
    function continuation(
        uint256[] calldata gammas,
        S[][] calldata statements,
        uint256[][] calldata basePoints,
        uint256[][] calldata folding,
        uint256[] calldata point
    ) external pure returns (uint256);
    function log2(uint256 v) external pure returns (uint256);
    function coefficients(uint256[] calldata values, uint256[] calldata point)
        external
        pure
        returns (uint256);
}

abstract contract Base {
    uint256 internal constant POISON = 0xdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef;

    /// Fill `words` words from the free pointer on with garbage (the pointer does not move).
    function _poison(uint256 words) internal pure {
        assembly ("memory-safe") {
            let p := mload(0x40)
            for { let i := 0 } lt(i, words) { i := add(i, 1) } {
                mstore(add(p, shl(5, i)), POISON)
            }
        }
    }

    function _copy(uint256[] calldata a) internal pure returns (uint256[] memory out) {
        out = a;
        // Two poisoned words after the array, then the free pointer.
        assembly ("memory-safe") {
            let e := add(add(out, 32), shl(5, mload(out)))
            mstore(e, POISON)
            mstore(add(e, 32), POISON)
            mstore(0x40, add(e, 64))
        }
    }

    function _rows(uint256[][] calldata rows) internal pure returns (uint256[][] memory out) {
        out = new uint256[][](rows.length);
        for (uint256 i; i < rows.length; ++i) {
            out[i] = _copy(rows[i]);
        }
    }

    function _origConcat(uint256[][] memory rows, uint256 length)
        internal
        pure
        returns (uint256[] memory out, uint256 written)
    {
        // Verbatim the pre-change loop of LeanVmWhir.threeCommitmentRounds.
        out = new uint256[](length);
        for (uint256 i; i < rows.length; ++i) {
            for (uint256 j; j < rows[i].length; ++j) {
                out[written++] = rows[i][j];
            }
        }
    }
}

contract NewH is IH, Base {
    function prepare(uint256[] calldata point, uint256 offset, uint256 variables)
        external
        pure
        returns (uint256[] memory)
    {
        uint256[] memory p = _copy(point);
        _poison(64);
        return NA.prepareBaseEq(p, offset, variables);
    }

    function eqFrom(uint256[] calldata point, uint256 pairs, uint256 x)
        external
        pure
        returns (uint256)
    {
        uint256[] memory cache = NA.prepareBaseEq(_copy(point), 0, point.length);
        if (pairs == 0) return NA.evaluateBaseEq(cache, point.length, x);
        return NA.evaluateBaseEqFrom(cache, pairs, point.length - 2 * pairs, x);
    }

    function hornerAll(
        uint256[] calldata c,
        uint256[] calldata pts,
        uint256[] calldata expected,
        uint256 poison
    ) external pure returns (bool) {
        uint256[] memory cm = _copy(c);
        uint256[] memory pm = _copy(pts);
        uint256[] memory em = _copy(expected);
        _poison(poison);
        return NP.hornerBaseAllEqual(cm, pm, em);
    }

    function concat(uint256[][] calldata rows, uint256 length, uint256 poison)
        external
        pure
        returns (uint256[] memory, uint256)
    {
        uint256[][] memory r = _rows(rows);
        _poison(poison);
        return NW.concatenate(r, length);
    }

    function selectors(
        uint256[] calldata point,
        uint256 depth,
        uint256[] calldata idx,
        uint256[] calldata cnt
    ) external pure returns (uint256[] memory out) {
        uint256[] memory p = _copy(point);
        NWt.Cache memory cache = NWt.initialize(depth);
        out = new uint256[](idx.length);
        for (uint256 i; i < idx.length; ++i) {
            out[i] = NWt.selector(cache, p, idx[i], cnt[i]);
        }
    }

    function _statements(S[] calldata s, NW.Statement[] memory seen, uint256 n)
        internal
        pure
        returns (NW.Statement[] memory out, uint256)
    {
        out = new NW.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory point = _copy(s[i].point);
            // Statements with equal points share one array, as buildStatements' do.
            for (uint256 k; k < n; ++k) {
                if (keccak256(abi.encode(seen[k].point)) == keccak256(abi.encode(point))) {
                    point = seen[k].point;
                    break;
                }
            }
            out[i] = NW.Statement(
                s[i].variables, point, _copy(s[i].selectors), _copy(s[i].values), s[i].isNext
            );
            seen[n++] = out[i];
        }
        return (out, n);
    }

    function groupWeights(
        S[][3] calldata groups,
        uint256 gamma,
        uint256 theta,
        uint256 thetaPower,
        uint256[] calldata point
    ) external pure returns (uint256) {
        NW.Statement[][3] memory g;
        NW.Statement[] memory seen = new NW.Statement[](64);
        uint256 n;
        for (uint256 i; i < 3; ++i) {
            (g[i], n) = _statements(groups[i], seen, n);
        }
        return NW.evaluateThreeGroupWeights(g, gamma, theta, thetaPower, _copy(point));
    }

    function continuation(
        uint256[] calldata gammas,
        S[][] calldata statements,
        uint256[][] calldata basePoints,
        uint256[][] calldata folding,
        uint256[] calldata point
    ) external pure returns (uint256) {
        NW.Constraints[] memory c = new NW.Constraints[](gammas.length);
        NW.Statement[] memory seen = new NW.Statement[](64);
        for (uint256 i; i < gammas.length; ++i) {
            c[i].gamma = gammas[i];
            (c[i].statements,) = _statements(statements[i], seen, 0);
            c[i].basePoints = _copy(basePoints[i]);
        }
        uint256[][] memory f = _rows(folding);
        uint256[] memory p = _copy(point);
        _poison(256);
        return NW.sumContinuationWeights(c, f, p);
    }

    function log2(uint256 v) external pure returns (uint256) {
        return NP.log2(v);
    }

    function coefficients(uint256[] calldata values, uint256[] calldata point)
        external
        pure
        returns (uint256)
    {
        return NP.coefficients(_copy(values), _copy(point));
    }
}

contract OrigH is IH, Base {
    function prepare(uint256[] calldata point, uint256 offset, uint256 variables)
        external
        pure
        returns (uint256[] memory)
    {
        uint256[] memory p = _copy(point);
        _poison(64);
        return OA.prepareBaseEq(p, offset, variables);
    }

    function eqFrom(uint256[] calldata point, uint256 pairs, uint256 x)
        external
        pure
        returns (uint256)
    {
        uint256 v = point.length - 2 * pairs;
        uint256[] memory suffix = new uint256[](v);
        for (uint256 i; i < v; ++i) {
            suffix[i] = point[2 * pairs + i];
        }
        return OA.evaluateBaseEq(OA.prepareBaseEq(suffix, 0, v), v, x);
    }

    function hornerAll(
        uint256[] calldata c,
        uint256[] calldata pts,
        uint256[] calldata expected,
        uint256 poison
    ) external pure returns (bool) {
        uint256[] memory cm = _copy(c);
        uint256[] memory pm = _copy(pts);
        uint256[] memory em = _copy(expected);
        _poison(poison);
        return OP.hornerBaseAllEqual(cm, pm, em);
    }

    function concat(uint256[][] calldata rows, uint256 length, uint256 poison)
        external
        pure
        returns (uint256[] memory, uint256)
    {
        uint256[][] memory r = _rows(rows);
        _poison(poison);
        return _origConcat(r, length);
    }

    function selectors(
        uint256[] calldata point,
        uint256 depth,
        uint256[] calldata idx,
        uint256[] calldata cnt
    ) external pure returns (uint256[] memory out) {
        uint256[] memory p = _copy(point);
        OWt.Cache memory cache = OWt.initialize(depth);
        out = new uint256[](idx.length);
        for (uint256 i; i < idx.length; ++i) {
            out[i] = OWt.selector(cache, p, idx[i], cnt[i]);
        }
    }

    function _statements(S[] calldata s, OW.Statement[] memory seen, uint256 n)
        internal
        pure
        returns (OW.Statement[] memory out, uint256)
    {
        out = new OW.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory point = _copy(s[i].point);
            for (uint256 k; k < n; ++k) {
                if (keccak256(abi.encode(seen[k].point)) == keccak256(abi.encode(point))) {
                    point = seen[k].point;
                    break;
                }
            }
            out[i] = OW.Statement(
                s[i].variables, point, _copy(s[i].selectors), _copy(s[i].values), s[i].isNext
            );
            seen[n++] = out[i];
        }
        return (out, n);
    }

    function groupWeights(
        S[][3] calldata groups,
        uint256 gamma,
        uint256 theta,
        uint256 thetaPower,
        uint256[] calldata point
    ) external pure returns (uint256) {
        OW.Statement[][3] memory g;
        OW.Statement[] memory seen = new OW.Statement[](64);
        uint256 n;
        for (uint256 i; i < 3; ++i) {
            (g[i], n) = _statements(groups[i], seen, n);
        }
        return OW.evaluateThreeGroupWeights(g, gamma, theta, thetaPower, _copy(point));
    }

    function continuation(
        uint256[] calldata gammas,
        S[][] calldata statements,
        uint256[][] calldata basePoints,
        uint256[][] calldata folding,
        uint256[] calldata point
    ) external pure returns (uint256 sum) {
        OW.Constraints[] memory c = new OW.Constraints[](gammas.length);
        OW.Statement[] memory seen = new OW.Statement[](64);
        for (uint256 i; i < gammas.length; ++i) {
            c[i].gamma = gammas[i];
            (c[i].statements,) = _statements(statements[i], seen, 0);
            c[i].basePoints = _copy(basePoints[i]);
        }
        uint256[][] memory f = _rows(folding);
        uint256[] memory p = _copy(point);
        _poison(256);
        // Verbatim the pre-change loop of LeanVmWhir.threeCommitmentRounds.
        uint256 skipped = f[0].length;
        for (uint256 i; i < c.length; ++i) {
            uint256[] memory rp = OP.slice(p, skipped, p.length - skipped);
            sum = OEF.add(sum, OW.evaluateContinuationWeights(c[i], rp));
            skipped += f[i + 1].length;
        }
    }

    function log2(uint256 v) external pure returns (uint256) {
        return OP.log2(v);
    }

    function coefficients(uint256[] calldata values, uint256[] calldata point)
        external
        pure
        returns (uint256)
    {
        return OP.coefficients(_copy(values), _copy(point));
    }
}

/// The precondition behind the unchecked `first + j` and selector sums in groupWeightShared and
/// interleavedSelectors: beginThreeCommitments (the only producer of the groups that
/// finishThreeCommitments weighs) rejects any selector >= 2^(variables - point.length).
contract BeginH {
    function begin(uint256 variables, uint256 plen, uint256 selector, bytes calldata transcript)
        external
        pure
    {
        NW.Statement[][3] memory groups;
        for (uint256 g; g < 3; ++g) {
            groups[g] = new NW.Statement[](1);
            groups[g][0] = NW.dense(variables, new uint256[](plen), 0);
        }
        groups[1][0].selectors[0] = selector;
        NW.Config memory config;
        config.variables = variables;
        config.openingsCodec = 1;
        config.commitmentOod = 1;
        config.rounds = new NW.Round[](1);
        NT.State memory state;
        NW.beginThreeCommitments(state, transcript, config, 4, groups);
    }
}

contract R4WhirDiffTest is Test {
    uint256 internal constant P = 2_130_706_433;
    uint256 internal constant ONE = uint256(1) << 224;
    IH internal n;
    IH internal o;
    uint256 internal seed = 1;
    uint256 internal compared;

    function setUp() public {
        n = new NewH();
        o = new OrigH();
    }

    // ---------------------------------------------------------------- helpers

    function _rand() internal returns (uint256) {
        seed = uint256(keccak256(abi.encode(seed)));
        return seed;
    }

    function _pack(uint256 a, uint256 b, uint256 c, uint256 d, uint256 e) internal pure returns (uint256) {
        return (a << 224) | (b << 192) | (c << 160) | (d << 128) | (e << 96);
    }

    function _ext() internal returns (uint256) {
        uint256 r = _rand();
        return _pack(r % P, (r >> 40) % P, (r >> 80) % P, (r >> 120) % P, (r >> 160) % P);
    }

    /// Boundary-constructed canonical elements: lanes from {0, 1, p-1, p-2, 2^30} and mixes.
    function _boundary(uint256 k) internal returns (uint256) {
        uint256[5] memory L = [uint256(0), 1, P - 1, P - 2, 1 << 30];
        if (k == 0) return 0;
        if (k == 1) return ONE;
        if (k == 2) return _pack(P - 1, P - 1, P - 1, P - 1, P - 1);
        if (k == 3) return _pack(P - 1, 0, P - 1, 0, P - 1);
        if (k == 4) return _pack(1, 1, 1, 1, 1);
        if (k == 5) return _pack(0, 0, 0, 0, P - 1);
        uint256 r = _rand();
        return _pack(L[r % 5], L[(r >> 8) % 5], L[(r >> 16) % 5], L[(r >> 24) % 5], L[(r >> 32) % 5]);
    }

    function _same(bytes memory callData) internal {
        (bool okN, bytes memory rN) = address(n).staticcall(callData);
        (bool okO, bytes memory rO) = address(o).staticcall(callData);
        assertEq(okN, okO, "success differs");
        assertEq(rN, rO, "return/revert data differs");
        ++compared;
    }

    function _sameOk(bytes memory callData) internal returns (bytes memory) {
        (bool okN, bytes memory rN) = address(n).staticcall(callData);
        (bool okO, bytes memory rO) = address(o).staticcall(callData);
        assertTrue(okN && okO, "expected success");
        assertEq(rN, rO, "return data differs");
        ++compared;
        return rN;
    }

    /// Independent reference: prod_k ((1 - r_k) + (2 r_k - 1) x^(2^k)) with the plain field ops.
    function _refEq(uint256[] memory r, uint256 x) internal pure returns (uint256 out) {
        out = ONE;
        uint256 power = x;
        for (uint256 k; k < r.length; ++k) {
            uint256 term = OEF.add(
                OEF.sub(ONE, r[k]), OEF.mulBase(OEF.sub(OEF.add(r[k], r[k]), ONE), power)
            );
            out = OEF.mul(out, term);
            power = mulmod(power, power, P);
        }
    }

    // ---------------------------------------------------------------- evaluateBaseEq / prepareBaseEq

    function _xs(uint256 k) internal returns (uint256) {
        if (k == 0) return 0;
        if (k == 1) return 1;
        if (k == 2) return 2;
        if (k == 3) return P - 1;
        if (k == 4) return P - 2;
        return _rand() % P;
    }

    /// Structured grid: every variable count 0..9, every pair offset, coordinates from the
    /// boundary set, x from {0, 1, 2, p-1, p-2, random}; plus the independent reference.
    function testEqGrid() public {
        for (uint256 v; v <= 9; ++v) {
            for (uint256 rep; rep < 12; ++rep) {
                uint256[] memory point = new uint256[](v);
                for (uint256 i; i < v; ++i) point[i] = _boundary((rep + i * 7) % 9);
                for (uint256 pairs; 2 * pairs <= v; ++pairs) {
                    for (uint256 xk; xk < 6; ++xk) {
                        uint256 x = _xs(xk);
                        bytes memory r = _sameOk(abi.encodeCall(IH.eqFrom, (point, pairs, x)));
                        uint256[] memory suffix = new uint256[](v - 2 * pairs);
                        for (uint256 i; i < suffix.length; ++i) suffix[i] = point[2 * pairs + i];
                        assertEq(abi.decode(r, (uint256)), _refEq(suffix, x), "reference");
                    }
                }
            }
        }
    }

    /// Exhaustive over 4 boundary values for up to 4 coordinates (all pair offsets).
    function testEqExhaustiveSmall() public {
        uint256[4] memory B = [uint256(0), ONE, _pack(P - 1, P - 1, P - 1, P - 1, P - 1), _pack(P - 1, 1, 0, P - 2, 1 << 30)];
        for (uint256 v = 1; v <= 4; ++v) {
            for (uint256 m; m < 4 ** v; ++m) {
                uint256[] memory point = new uint256[](v);
                for (uint256 i; i < v; ++i) point[i] = B[(m >> (2 * i)) & 3];
                for (uint256 pairs; 2 * pairs <= v; ++pairs) {
                    uint256 x = (m & 1) == 0 ? P - 1 : (m % 7 + 2);
                    _sameOk(abi.encodeCall(IH.eqFrom, (point, pairs, x)));
                }
            }
        }
    }

    function testEqRandomAndMalformed() public {
        for (uint256 rep; rep < 200; ++rep) {
            uint256 v = _rand() % 26;
            uint256[] memory point = new uint256[](v);
            for (uint256 i; i < v; ++i) point[i] = _ext();
            uint256 pairs = v == 0 ? 0 : _rand() % (v / 2 + 1);
            uint256 x = _rand() % P;
            bytes memory r = _sameOk(abi.encodeCall(IH.eqFrom, (point, pairs, x)));
            uint256[] memory suffix = new uint256[](v - 2 * pairs);
            for (uint256 i; i < suffix.length; ++i) suffix[i] = point[2 * pairs + i];
            assertEq(abi.decode(r, (uint256)), _refEq(suffix, x), "reference");
            // x >= p: EQ_CACHE in both.
            _same(abi.encodeCall(IH.eqFrom, (point, pairs, P + (_rand() % 3))));
            // prepareBaseEq at every offset/length, including EQ_POINT failures.
            uint256 off = _rand() % (v + 2);
            uint256 vars = _rand() % (v + 2);
            _same(abi.encodeCall(IH.prepare, (point, off, vars)));
        }
    }

    // ---------------------------------------------------------------- hornerBaseAllEqual

    function _hornerCase(uint256 len, uint256 count, bool bound, uint256 poison) internal {
        uint256[] memory c = new uint256[](len);
        for (uint256 i; i < len; ++i) c[i] = bound ? _pack(P - 1, P - 1, P - 1, P - 1, P - 1) : _ext();
        uint256[] memory pts = new uint256[](count);
        uint256[] memory e = new uint256[](count);
        for (uint256 k; k < count; ++k) {
            pts[k] = bound ? P - 1 - (k & 1) : _rand() % P;
            e[k] = OP.hornerBase(c, pts[k]);
        }
        // All equal (true), then one point or value disturbed (false), then a point >= p.
        bytes memory r = _sameOk(abi.encodeCall(IH.hornerAll, (c, pts, e, poison)));
        assertTrue(len > 1024 || abi.decode(r, (bool)), "expected equal");
        if (count != 0) {
            uint256 k = _rand() % count;
            uint256 saved = e[k];
            e[k] = OEF.add(saved, ONE);
            r = _sameOk(abi.encodeCall(IH.hornerAll, (c, pts, e, poison)));
            assertFalse(abi.decode(r, (bool)), "expected unequal");
            e[k] = saved;
            pts[k] = P + k;
            _sameOk(abi.encodeCall(IH.hornerAll, (c, pts, e, poison)));
        }
    }

    function testHornerAllShapes() public {
        // Every length 0..41 (all residues mod 8), poisoned memory past every array and the
        // free pointer (covers the zero padding of the unrolled loop).
        for (uint256 len; len <= 41; ++len) {
            _hornerCase(len, len % 4, false, 2 * len + 40);
        }
        _hornerCase(64, 3, false, 200);
        _hornerCase(1023, 2, false, 2100);
        // Lane bound: 1024 coefficients with every lane p - 1 at x = p - 1, p - 2.
        _hornerCase(1024, 2, true, 2100);
        _hornerCase(1017, 2, true, 2100);
        // > 1024 and mismatched lengths: BASE_HORNER in both.
        uint256[] memory c = new uint256[](1025);
        _same(abi.encodeCall(IH.hornerAll, (c, new uint256[](1), new uint256[](1), 0)));
        _same(abi.encodeCall(IH.hornerAll, (new uint256[](3), new uint256[](2), new uint256[](1), 0)));
    }

    // ---------------------------------------------------------------- concatenate (hoisted check)

    /// Shape enumeration: up to 4 rows of lengths 0..3, target length 0..max+2, poisoned memory
    /// after every row and past the free pointer.
    function testConcatShapes() public {
        for (uint256 rows; rows <= 4; ++rows) {
            for (uint256 m; m < 4 ** rows; ++m) {
                uint256[][] memory r = new uint256[][](rows);
                uint256 total;
                for (uint256 i; i < rows; ++i) {
                    uint256 len = (m >> (2 * i)) & 3;
                    r[i] = new uint256[](len);
                    for (uint256 j; j < len; ++j) r[i][j] = _rand();
                    total += len;
                }
                for (uint256 length; length <= total + 2; ++length) {
                    _same(abi.encodeCall(IH.concat, (r, length, 32)));
                }
            }
        }
    }

    // ---------------------------------------------------------------- Weight.selector

    function testSelectorSequences() public {
        for (uint256 rep; rep < 120; ++rep) {
            uint256 len = _rand() % 14;
            uint256[] memory point = new uint256[](len);
            for (uint256 i; i < len; ++i) point[i] = rep % 3 == 0 ? _boundary(_rand() % 9) : _ext();
            uint256 depth = _rand() % 12; // 11 -> WEIGHT_CACHE_DEPTH in both
            uint256 calls = 1 + _rand() % 24;
            uint256[] memory idx = new uint256[](calls);
            uint256[] memory cnt = new uint256[](calls);
            for (uint256 i; i < calls; ++i) {
                cnt[i] = _rand() % (len + 1);
                idx[i] = _rand() % (uint256(1) << cnt[i]);
            }
            _same(abi.encodeCall(IH.selectors, (point, depth, idx, cnt)));
            // Malformed: index = 2^count, or count > point.length (SELECTOR in both).
            if (calls > 1) {
                uint256 k = _rand() % calls;
                if (rep & 1 == 0) idx[k] = uint256(1) << cnt[k];
                else cnt[k] = len + 1;
                _same(abi.encodeCall(IH.selectors, (point, depth, idx, cnt)));
            }
        }
    }

    // ---------------------------------------------------------------- evaluateThreeGroupWeights

    /// A statement as validInitialStatements accepts it (selectors below 2^(variables - |point|)),
    /// in the shapes groupWeightShared distinguishes: consecutive (>= 4), interleaved 16, other.
    function _statement(uint256 variables, uint256[] memory sharedPoint, uint256 shape)
        internal
        returns (S memory s)
    {
        uint256 plen = sharedPoint.length;
        s.variables = variables;
        s.point = sharedPoint;
        uint256 depth = variables - plen;
        uint256 limit = uint256(1) << depth;
        uint256 count;
        if (shape == 0) {
            count = 1;
            s.selectors = new uint256[](1);
            s.selectors[0] = _rand() % limit;
        } else if (shape == 1 && limit >= 4) {
            count = 4 + _rand() % (limit < 40 ? limit - 3 : 37);
            uint256 first = _rand() % (limit - count + 1);
            if (_rand() % 4 == 0) first = limit - count; // ends at the top of the range
            s.selectors = new uint256[](count);
            for (uint256 j; j < count; ++j) s.selectors[j] = first + j;
            if (_rand() % 5 == 0) s.selectors[count - 1] = first; // breaks the run
        } else if (shape == 2 && depth >= 4) {
            count = 16;
            uint256 first = (_rand() % (limit >> 4)) << 4;
            s.selectors = new uint256[](16);
            for (uint256 j; j < 8; ++j) {
                s.selectors[2 * j] = first + j;
                s.selectors[2 * j + 1] = first + 8 + j;
            }
            if (_rand() % 5 == 0) s.selectors[5] ^= 1;
        } else {
            count = 1 + _rand() % 6;
            s.selectors = new uint256[](count);
            for (uint256 j; j < count; ++j) s.selectors[j] = _rand() % limit;
        }
        s.values = new uint256[](count);
        for (uint256 j; j < count; ++j) s.values[j] = _ext();
        s.isNext = _rand() % 5 == 0;
    }

    function testGroupWeights() public {
        for (uint256 rep; rep < 60; ++rep) {
            uint256 variables = 4 + _rand() % 9;
            uint256[] memory point = new uint256[](variables);
            for (uint256 i; i < variables; ++i) point[i] = _ext();
            uint256[][] memory points = new uint256[][](3);
            for (uint256 k; k < 3; ++k) {
                points[k] = new uint256[](_rand() % (variables + 1));
                for (uint256 i; i < points[k].length; ++i) points[k][i] = _ext();
            }
            S[][3] memory groups;
            for (uint256 g; g < 3; ++g) {
                groups[g] = new S[](1 + _rand() % 5);
                for (uint256 i; i < groups[g].length; ++i) {
                    groups[g][i] = _statement(variables, points[_rand() % 3], _rand() % 4);
                }
            }
            _sameOk(abi.encodeCall(IH.groupWeights, (groups, _ext(), _ext(), _ext(), point)));
            // Malformed, each rejected identically: WEIGHT_DIM (variables, point too long),
            // STATEMENT_LENGTH (values length), SELECTOR (interleaved at depth < 4 cannot be built
            // through validInitialStatements' bound, so only the length checks here).
            uint256 g2 = _rand() % 3;
            uint256 i2 = _rand() % groups[g2].length;
            S memory saved = groups[g2][i2];
            S memory bad = S(saved.variables, saved.point, saved.selectors, saved.values, saved.isNext);
            uint256 kind = rep % 4;
            if (kind == 0) bad.variables = variables + 1;
            else if (kind == 1) bad.point = new uint256[](variables + 1);
            else if (kind == 2) bad.values = new uint256[](saved.values.length + 1);
            else {
                // A consecutive run that wraps past 2^256 - 1 (Panic 0x11 in both), or stops just
                // before it (no wrap), outside validInitialStatements' bound.
                uint256 cnt = 4 + rep % 5;
                bad.selectors = new uint256[](cnt);
                bad.values = new uint256[](cnt);
                uint256 start = type(uint256).max - (rep % 7);
                for (uint256 j; j < cnt; ++j) {
                    unchecked { bad.selectors[j] = start + j; }
                }
                if (rep % 8 == 3) bad.selectors[2] = 0;
            }
            groups[g2][i2] = bad;
            _same(abi.encodeCall(IH.groupWeights, (groups, _ext(), _ext(), _ext(), point)));
            groups[g2][i2] = saved;
        }
    }

    // ---------------------------------------------------------------- continuation weights (cache sharing)

    function testContinuationSharing() public {
        for (uint256 rep; rep < 80; ++rep) {
            uint256 rounds = 1 + _rand() % 4;
            uint256[][] memory folding = new uint256[][](rounds + 2);
            uint256 total;
            for (uint256 i; i < rounds + 2; ++i) {
                // Mixed parities: odd fold counts force a fresh cache on alternate rounds.
                uint256 len = rep % 4 == 0 ? 4 : _rand() % 6;
                folding[i] = new uint256[](len);
                for (uint256 j; j < len; ++j) folding[i][j] = _ext();
                total += len;
            }
            uint256[] memory point = new uint256[](total);
            uint256 at;
            for (uint256 i; i < rounds + 2; ++i) {
                for (uint256 j; j < folding[i].length; ++j) point[at++] = folding[i][j];
            }
            uint256[] memory gammas = new uint256[](rounds);
            S[][] memory statements = new S[][](rounds);
            uint256[][] memory basePoints = new uint256[][](rounds);
            uint256 skipped = folding[0].length;
            for (uint256 i; i < rounds; ++i) {
                uint256 vars = total - skipped;
                gammas[i] = _ext();
                basePoints[i] = new uint256[](_rand() % 4 == 0 ? 0 : 1 + _rand() % 6);
                for (uint256 j; j < basePoints[i].length; ++j) basePoints[i][j] = _rand() % P;
                statements[i] = new S[](_rand() % 3);
                for (uint256 j; j < statements[i].length; ++j) {
                    uint256[] memory sp = new uint256[](vars);
                    for (uint256 k; k < vars; ++k) sp[k] = _ext();
                    statements[i][j].variables = vars;
                    statements[i][j].point = sp;
                    statements[i][j].selectors = new uint256[](1);
                    statements[i][j].values = new uint256[](1);
                }
                skipped += folding[i + 1].length;
            }
            _sameOk(
                abi.encodeCall(IH.continuation, (gammas, statements, basePoints, folding, point))
            );
            // Malformed: a base point >= p (EQ_CACHE), a statement of the wrong dimension
            // (WEIGHT_DIM), a point shorter than the foldings (Panic 0x11 in slice's length).
            uint256 r = _rand() % rounds;
            if (rep % 3 == 0 && basePoints[r].length != 0) {
                basePoints[r][0] = P + 1;
            } else if (rep % 3 == 1 && statements[r].length != 0) {
                statements[r][0].variables += 1;
            } else {
                assembly ("memory-safe") { mstore(point, sub(mload(point), 1)) }
                if (point.length > 0 && folding[rounds + 1].length == 0) {
                    assembly ("memory-safe") { mstore(point, 0) }
                }
            }
            _same(abi.encodeCall(IH.continuation, (gammas, statements, basePoints, folding, point)));
        }
    }

    function testSelectorBoundEnforced() public {
        BeginH h = new BeginH();
        bytes memory initial = abi.encodeWithSignature("Error(string)", "INITIAL_STATEMENT");
        for (uint256 variables = 1; variables < 300; variables += 7) {
            for (uint256 plen; plen <= variables; plen += 1 + variables / 5) {
                uint256 depth = variables - plen;
                uint256 limit = depth >= 256 ? 0 : uint256(1) << depth;
                // selector = 2^depth (or any value when depth >= 256): rejected up front.
                (bool ok, bytes memory r) = address(h).staticcall(
                    abi.encodeCall(BeginH.begin, (variables, plen, limit == 0 ? 5 : limit, ""))
                );
                assertFalse(ok);
                assertEq(r, initial, "selector bound not enforced");
                if (limit != 0) {
                    // selector = 2^depth - 1 passes validation (fails later, on the empty transcript).
                    (ok, r) = address(h).staticcall(
                        abi.encodeCall(BeginH.begin, (variables, plen, limit - 1, ""))
                    );
                    assertFalse(ok);
                    assertTrue(keccak256(r) != keccak256(initial), "valid selector rejected");
                }
            }
        }
    }

    // ---------------------------------------------------------------- log2, coefficients

    function testLog2AndCoefficients() public {
        for (uint256 b; b < 256; ++b) {
            _same(abi.encodeCall(IH.log2, (uint256(1) << b)));
            _same(abi.encodeCall(IH.log2, ((uint256(1) << b) + 3)));
        }
        _same(abi.encodeCall(IH.log2, (0)));
        _same(abi.encodeCall(IH.log2, (type(uint256).max)));
        for (uint256 k; k <= 7; ++k) {
            uint256[] memory values = new uint256[](uint256(1) << k);
            for (uint256 i; i < values.length; ++i) values[i] = k == 3 ? _boundary(i % 9) : _ext();
            uint256[] memory point = new uint256[](k);
            for (uint256 i; i < k; ++i) point[i] = _ext();
            _sameOk(abi.encodeCall(IH.coefficients, (values, point)));
            _same(abi.encodeCall(IH.coefficients, (values, new uint256[](k + 1))));
        }
    }
}
