// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test, console } from "forge-std/Test.sol";
import { KoalaBearExt5 as EF } from "../src/field/KoalaBearExt5.sol";
import { KoalaBearPackedField as Packed } from "../src/field/KoalaBearPackedField.sol";
import { LeanVmPolynomial as Poly } from "../src/leanvm/LeanVmPolynomial.sol";
import { R3OrigKoalaBearExt5 as OEF } from "./r3mul/orig/KoalaBearExt5Orig.sol";
import { R3OrigKoalaBearPackedField as OPacked } from "./r3mul/orig/KoalaBearPackedFieldOrig.sol";
import { R3Faulty as F } from "./r3mul/R3Faulty.sol";
import { R3Cube } from "./r3mul/R3Cube.sol";

/// Round 3 (w/r3-mul): the rewritten ext5 kernels against byte-identical copies of the pre-change sources
/// (test/r3mul/orig/, the cube extracted verbatim into test/r3mul/R3Cube.sol by gas/r3mul/gen_tests.py).
/// Claimed domain of bit-identity for every kernel: all five lanes < 2^31, any low 96 bits (this contains the
/// canonical domain, and for mul/square it is the auditor's stated domain). Inputs:
///   grid     : every pair of {0, 1, p-1}^5 x {0, 1, p-1}^5 (59,049), clean and with dirty low 96 bits
///   random   : >= 1e6 canonical cases in total (lanes uniform mod p, half of them with dirty low 96 bits)
///   wide     : lanes uniform in [0, 2^31), dirty low bits
///   boundary : lanes from {0, 1, 2, p-2, p-1, p, p+1, 2^31-2, 2^31-1}, dirty low bits
/// Non-vacuity: test/r3mul/R3Faulty.sol holds the new kernels with one injected fault each; the same harness
/// must find a difference for every one of them.
contract R3MulDiffTest is Test {
    uint256 constant P = 2_130_706_433;
    uint256 constant MUL = 0;
    uint256 constant SQUARE = 1;
    uint256 constant MULADD = 2;
    uint256 constant EQ = 3;
    uint256 constant CUBE = 4;
    uint256 constant FAULTS = 100; // 100 + k: R3Faulty kernel k

    function h(uint256 x, uint256 y) private pure returns (uint256 r) {
        assembly ("memory-safe") {
            mstore(0, x)
            mstore(32, y)
            r := keccak256(0, 64)
        }
    }

    function grid(uint256 i) private pure returns (uint256 w) {
        for (uint256 k; k < 5; ++k) {
            uint256 d = i % 3;
            i /= 3;
            w = (w << 32) | (d == 0 ? 0 : d == 1 ? 1 : P - 1);
        }
        w <<= 96;
    }

    /// kind 0 canonical, 1 lanes < 2^31, 2 boundary lanes. Low 96 bits dirty when `dirty`.
    function word(uint256 kind, uint256 seed, bool dirty) private pure returns (uint256 w) {
        uint256 r = h(seed, 7);
        for (uint256 k; k < 5; ++k) {
            uint256 x = r >> (48 * k);
            uint256 l;
            if (kind == 0) {
                l = (x & 0xffffffffffff) % P;
            } else if (kind == 1) {
                l = x & 0x7fffffff;
            } else {
                uint256 j = (x & 0xff) % 9;
                l = j == 0 ? 0 : j == 1 ? 1 : j == 2 ? 2 : j == 3 ? P - 2 : j == 4 ? P - 1 : j == 5 ? P
                    : j == 6 ? P + 1 : j == 7 ? (1 << 31) - 2 : (1 << 31) - 1;
            }
            w = (w << 32) | l;
        }
        w <<= 96;
        if (dirty) w |= h(seed, 8) >> 160;
    }

    function fresh(uint256 id, uint256 a, uint256 b, uint256 c) private pure returns (uint256) {
        if (id == MUL) return Packed.mul(a, b);
        if (id == SQUARE) return EF.square(a);
        if (id == MULADD) return EF.mulAdd(a, b, c);
        if (id == EQ) return Packed.eq(a, b);
        if (id == CUBE) return R3Cube.cubeNew(a);
        uint256 k = id - FAULTS;
        if (k == 0) return F.mulLaneFold(a, b);
        if (k == 1) return F.mulCarryDropped(a, b);
        if (k == 2) return F.mulReductionSkipped(a, b);
        if (k == 3) return F.mulCrossSwapped(a, b);
        if (k == 4) return F.mulLane3InPlaceShift(a, b);
        if (k == 5) return F.mulAddAddendLane(a, b, c);
        if (k == 6) return F.eqLane0Bias(a, b);
        return F.eqLane1Constant(a, b);
    }

    function orig(uint256 id, uint256 a, uint256 b, uint256 c) private pure returns (uint256) {
        if (id >= FAULTS) id = id - FAULTS == 5 ? MULADD : id - FAULTS >= 6 ? EQ : MUL;
        if (id == MUL) return OPacked.mul(a, b);
        if (id == SQUARE) return OEF.square(a);
        if (id == MULADD) return OEF.mulAdd(a, b, c);
        if (id == EQ) return OPacked.eq(a, b);
        return R3Cube.cubeOld(a);
    }

    function unary(uint256 id) private pure returns (bool) {
        return id == SQUARE || id == CUBE;
    }

    /// Number of differences over the grid (c of mulAdd walks the grid too), clean then dirty low bits.
    function gridDiffs(uint256 id, uint256 stride) private pure returns (uint256 diffs) {
        for (uint256 pass; pass < 2; ++pass) {
            uint256 dirt = pass == 0 ? 0 : 0x5a5a5a5a5a5a5a5a5a5a5a5a;
            for (uint256 i; i < 243; ++i) {
                uint256 a = grid(i) | dirt;
                if (unary(id)) {
                    if (fresh(id, a, 0, 0) != orig(id, a, 0, 0)) ++diffs;
                    continue;
                }
                for (uint256 j; j < 243; j += stride) {
                    uint256 b = grid(j) | (dirt >> 3);
                    uint256 c = grid((i * 31 + j * 7 + 5) % 243) | (dirt << 1 & ((1 << 96) - 1));
                    if (fresh(id, a, b, c) != orig(id, a, b, c)) ++diffs;
                }
            }
        }
    }

    function randomDiffs(uint256 id, uint256 kind, uint256 from, uint256 n) private pure returns (uint256 diffs) {
        for (uint256 i = from; i < from + n; ++i) {
            uint256 s = h(id << 8 | kind, i);
            bool dirty = kind != 0 || (i & 1) == 1;
            uint256 a = word(kind, s, dirty);
            uint256 b = word(kind, s + 1, dirty);
            uint256 c = word(kind, s + 2, dirty);
            if (fresh(id, a, b, c) != orig(id, a, b, c)) {
                if (diffs == 0) {
                    console.log("first diff a", a);
                    console.log("            b", b);
                    console.log("            c", c);
                }
                ++diffs;
            }
        }
    }

    function check(uint256 diffs) private pure {
        require(diffs == 0, "R3_DIFF");
    }

    // ---- exhaustive {0, 1, p-1}^5 grids (59,049 pairs; x2 for dirty low bits)
    function testGridMul() external pure { check(gridDiffs(MUL, 1)); }
    function testGridMulAdd() external pure { check(gridDiffs(MULADD, 1)); }
    function testGridEq() external pure { check(gridDiffs(EQ, 1)); }
    function testGridSquareCube() external pure {
        check(gridDiffs(SQUARE, 1));
        check(gridDiffs(CUBE, 1));
    }

    /// mulAdd's addend over the whole grid for fixed edge products (a, b in {0, 1, p-1}^5 corners).
    function testGridMulAddAddend() external pure {
        uint256 diffs;
        uint256[4] memory ab = [uint256(0), grid(242), grid(121), grid(1)];
        for (uint256 x; x < 4; ++x) {
            for (uint256 y; y < 4; ++y) {
                for (uint256 k; k < 243; ++k) {
                    uint256 c = grid(k);
                    if (EF.mulAdd(ab[x], ab[y], c) != OEF.mulAdd(ab[x], ab[y], c)) ++diffs;
                }
            }
        }
        check(diffs);
    }

    // ---- >= 1e6 random canonical cases in total (half with dirty low 96 bits)
    function testRandomMul0() external pure { check(randomDiffs(MUL, 0, 0, 150_000)); }
    function testRandomMul1() external pure { check(randomDiffs(MUL, 0, 150_000, 150_000)); }
    function testRandomMulAdd0() external pure { check(randomDiffs(MULADD, 0, 0, 150_000)); }
    function testRandomMulAdd1() external pure { check(randomDiffs(MULADD, 0, 150_000, 150_000)); }
    function testRandomEq0() external pure { check(randomDiffs(EQ, 0, 0, 125_000)); }
    function testRandomEq1() external pure { check(randomDiffs(EQ, 0, 125_000, 125_000)); }
    function testRandomSquare() external pure { check(randomDiffs(SQUARE, 0, 0, 100_000)); }
    function testRandomCube() external pure { check(randomDiffs(CUBE, 0, 0, 60_000)); }

    // ---- lanes < 2^31 (the stated domain) and boundary lanes, dirty low bits
    function testWideAndBoundaryMul() external pure {
        check(randomDiffs(MUL, 1, 0, 60_000));
        check(randomDiffs(MUL, 2, 0, 60_000));
    }

    function testWideAndBoundaryMulAdd() external pure {
        check(randomDiffs(MULADD, 1, 0, 60_000));
        check(randomDiffs(MULADD, 2, 0, 60_000));
    }

    function testWideAndBoundaryEq() external pure {
        check(randomDiffs(EQ, 1, 0, 60_000));
        check(randomDiffs(EQ, 2, 0, 60_000));
    }

    function testWideAndBoundarySquareCube() external pure {
        check(randomDiffs(SQUARE, 1, 0, 40_000));
        check(randomDiffs(SQUARE, 2, 0, 40_000));
        check(randomDiffs(CUBE, 1, 0, 20_000));
        check(randomDiffs(CUBE, 2, 0, 20_000));
    }

    /// Worst case of every lane bound: all lanes p-1 and all lanes 2^31-1, all operand combinations.
    function testExtremes() external pure {
        uint256[2] memory top = [uint256(P - 1), (1 << 31) - 1];
        for (uint256 t; t < 2; ++t) {
            uint256 x = top[t];
            uint256 w = (x << 224) | (x << 192) | (x << 160) | (x << 128) | (x << 96);
            uint256 d = w | ((1 << 96) - 1);
            for (uint256 id; id <= CUBE; ++id) {
                require(fresh(id, w, w, w) == orig(id, w, w, w), "EXTREME");
                require(fresh(id, d, d, d) == orig(id, d, d, d), "EXTREME_DIRTY");
            }
        }
    }

    // ---- hornerFrom (mulAdd copied into the loop) against the pre-change loop over the original mulAdd
    function hornerFromOrig(uint256[] memory values, uint256 x, uint256 acc) private pure returns (uint256) {
        if (values.length == 0) return acc;
        uint256 i = values.length;
        if (acc == 0) acc = values[--i];
        while (i != 0) acc = OEF.mulAdd(acc, x, values[--i]);
        return acc;
    }

    function testHornerFrom() external pure {
        for (uint256 t; t < 3000; ++t) {
            uint256 s = h(0x4f, t);
            uint256 n = s % 34;
            uint256[] memory values = new uint256[](n);
            for (uint256 i; i < n; ++i) {
                values[i] = word(t % 3 == 2 ? 2 : 0, s + 10 + i, t & 1 == 1);
            }
            uint256 acc = (t % 4 == 0) ? 0 : word(0, s + 3, false);
            uint256 x = word(t % 3 == 2 ? 2 : 0, s + 4, t & 2 == 2);
            uint256[] memory copy = new uint256[](n);
            for (uint256 i; i < n; ++i) copy[i] = values[i];
            require(Poly.hornerFrom(values, x, acc) == hornerFromOrig(copy, x, acc), "HORNER");
            for (uint256 i; i < n; ++i) require(values[i] == copy[i], "HORNER_MUTATED_INPUT");
        }
    }

    // ---- non-vacuity: every injected fault is found by the grid (every 11th b) or by 5,000 random cases
    function faultFound(uint256 k, string memory name) private pure {
        uint256 g = gridDiffs(FAULTS + k, 11);
        uint256 r = randomDiffs(FAULTS + k, 0, 0, 5000);
        console.log(name, g, r);
        require(g + r > 0, "FAULT_NOT_DETECTED");
    }

    function testFaultMulLaneFold() external pure { faultFound(0, "mul: lane fold c5 instead of c6"); }
    function testFaultMulCarryDropped() external pure { faultFound(1, "mul: carry of c4 dropped"); }
    function testFaultMulReductionSkipped() external pure { faultFound(2, "mul: reduction skipped on lane 4"); }
    function testFaultMulCrossSwapped() external pure { faultFound(3, "mul: swapped operands in a cross term"); }
    function testFaultMulLane3Shift() external pure { faultFound(4, "mul: lane 3 placed at bit 127"); }
    function testFaultMulAddAddend() external pure { faultFound(5, "mulAdd: addend lanes 2/4 shifted"); }
    function testFaultEqLane0Bias() external pure { faultFound(6, "eq: lane 0 bias without (p+1)/2"); }
    function testFaultEqLane1Constant() external pure { faultFound(7, "eq: lane 1 constant 2p+1"); }
}
