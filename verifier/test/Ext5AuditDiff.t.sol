// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test, console } from "forge-std/Test.sol";
import { KoalaBearExt5 as EF } from "../src/field/KoalaBearExt5.sol";
import { KoalaBearExt5Shared as Shared } from "../src/field/KoalaBearExt5Shared.sol";
import { KoalaBearPackedField as Packed } from "../src/field/KoalaBearPackedField.sol";
import { OrigKoalaBearExt5 as OEF } from "./ext5audit/orig/OrigKoalaBearExt5.sol";
import { OrigKoalaBearPackedField as OPacked } from "./ext5audit/orig/OrigKoalaBearPackedField.sol";
import { CubeKernels } from "./ext5audit/CubeKernels.sol";

/// Audit of the v/ext5 arithmetic change: new src/field code against verbatim copies of the
/// gasopt sources (test/ext5audit/orig), per input class. Differences are counted and logged;
/// the test fails only if a difference appears in a class the verifier can reach (canonical
/// lanes, any low 96 bits).
contract Ext5AuditDiffTest is Test {
    uint256 constant P = 2_130_706_433;
    uint256 constant N = 24_000; // per class per function

    // Classes. 0..1 are the canonical domain (must agree), 2.. are outside it.
    uint256 constant CANON = 0; // lanes < p, low 96 zero
    uint256 constant CANON_DIRTY = 1; // lanes < p, random low 96 bits
    uint256 constant EDGE = 2; // lanes in {0,1,p-1,p,p+1,2^31-1,2^31,2^32-1}, dirty low bits
    uint256 constant NC31 = 3; // lanes in [p, 2^31)
    uint256 constant MIX31 = 4; // each lane canonical or in [p, 2^31)
    uint256 constant FULL32 = 5; // lanes < 2^32
    uint256 constant RAND = 6; // uniformly random 256-bit words
    uint256 constant CLASSES = 7;

    function lane(uint256 cls, uint256 r) private pure returns (uint256) {
        if (cls <= CANON_DIRTY) return r % P;
        if (cls == EDGE) {
            uint256 k = r & 7;
            return k == 0 ? 0 : k == 1 ? 1 : k == 2 ? P - 1 : k == 3 ? P : k == 4 ? P + 1
                : k == 5 ? (1 << 31) - 1 : k == 6 ? 1 << 31 : (1 << 32) - 1;
        }
        if (cls == NC31) return P + r % ((1 << 31) - P);
        if (cls == MIX31) return (r & 1) == 0 ? (r >> 1) % P : P + (r >> 1) % ((1 << 31) - P);
        return r & 0xffffffff;
    }

    /// keccak256(x, y) in scratch space, so the loops do not grow memory.
    function h(uint256 x, uint256 y) private pure returns (uint256 r) {
        assembly ("memory-safe") {
            mstore(0, x)
            mstore(32, y)
            r := keccak256(0, 64)
        }
    }

    function word(uint256 cls, uint256 seed) private pure returns (uint256 out) {
        uint256 r = h(seed, 0);
        if (cls == RAND) return r;
        for (uint256 i; i < 5; ++i) {
            out = (out << 32) | lane(cls, r >> (40 * i));
        }
        out <<= 96;
        if (cls != CANON) out |= h(seed, 1) >> 160;
    }

    function canonical(uint256 cls) private pure returns (bool) {
        return cls <= CANON_DIRTY;
    }

    function report(string memory name, uint256 cls, uint256 diffs, uint256 a, uint256 b, uint256 c)
        private
        pure
    {
        console.log(string.concat(name, " class"), cls, "diffs", diffs);
        if (diffs != 0) {
            console.log("  first a", a);
            console.log("  first b", b);
            console.log("  first c", c);
        }
        if (canonical(cls)) require(diffs == 0, "DIFF_IN_CANONICAL_DOMAIN");
    }

    /// op: 0 add, 1 sub, 2 Shared.add, 3 Shared.sub, 4 mul, 5 square, 6 eq,
    /// 7 mulAdd(all in class), 8 mulAdd(a, b canonical; c in class), 9 cube
    function run(uint256 op, string memory name, uint256 fromCls, uint256 toCls) private pure {
        for (uint256 cls = fromCls; cls < toCls; ++cls) {
            uint256 diffs;
            uint256 fa;
            uint256 fb;
            uint256 fc;
            for (uint256 i; i < N; ++i) {
                uint256 s = h(op << 128 | cls, i);
                uint256 a = word(op == 8 ? CANON : cls, s);
                uint256 b = word(op == 8 ? CANON : cls, s + 1);
                uint256 c = word(cls, s + 2);
                bool same;
                if (op == 0) same = EF.add(a, b) == OEF.add(a, b);
                else if (op == 1) same = EF.sub(a, b) == OEF.sub(a, b);
                else if (op == 2) same = Shared.add(a, b) == OEF.add(a, b);
                else if (op == 3) same = Shared.sub(a, b) == OEF.sub(a, b);
                else if (op == 4) same = Packed.mul(a, b) == OPacked.mul(a, b);
                else if (op == 5) same = EF.square(a) == OEF.square(a);
                else if (op == 6) same = Packed.eq(a, b) == OPacked.eq(a, b);
                else if (op == 7 || op == 8) same = EF.mulAdd(a, b, c) == OEF.add(c, OPacked.mul(a, b));
                else same = CubeKernels.cubeNew(a) == CubeKernels.cubeOld(a);
                if (!same) {
                    if (diffs == 0) (fa, fb, fc) = (a, b, c);
                    ++diffs;
                }
            }
            report(name, cls, diffs, fa, fb, fc);
        }
    }

    function testAuditAddClasses0to3() external pure { run(0, "add", 0, 4); }
    function testAuditAddClasses4to6() external pure { run(0, "add", 4, CLASSES); }
    function testAuditSubClasses0to3() external pure { run(1, "sub", 0, 4); }
    function testAuditSubClasses4to6() external pure { run(1, "sub", 4, CLASSES); }
    function testAuditSharedAddClasses0to3() external pure { run(2, "Shared.add", 0, 4); }
    function testAuditSharedAddClasses4to6() external pure { run(2, "Shared.add", 4, CLASSES); }
    function testAuditSharedSubClasses0to3() external pure { run(3, "Shared.sub", 0, 4); }
    function testAuditSharedSubClasses4to6() external pure { run(3, "Shared.sub", 4, CLASSES); }
    function testAuditMulClasses0to3() external pure { run(4, "mul", 0, 4); }
    function testAuditMulClasses4to6() external pure { run(4, "mul", 4, CLASSES); }
    function testAuditSquareClasses0to3() external pure { run(5, "square", 0, 4); }
    function testAuditSquareClasses4to6() external pure { run(5, "square", 4, CLASSES); }
    function testAuditEqClasses0to3() external pure { run(6, "eq", 0, 4); }
    function testAuditEqClasses4to6() external pure { run(6, "eq", 4, CLASSES); }
    function testAuditMulAddClasses0to3() external pure { run(7, "mulAdd(all)", 0, 4); }
    function testAuditMulAddClasses4to6() external pure { run(7, "mulAdd(all)", 4, CLASSES); }
    function testAuditMulAddCClasses0to3() external pure { run(8, "mulAdd(c only)", 0, 4); }
    function testAuditMulAddCClasses4to6() external pure { run(8, "mulAdd(c only)", 4, CLASSES); }
    function testAuditCubeClasses0to3() external pure { run(9, "cube", 0, 4); }
    function testAuditCubeClasses4to6() external pure { run(9, "cube", 4, CLASSES); }

    /// eq with lanes in [p, 2^31) (no carries anywhere): the new 2p - s_i term goes negative when
    /// the product numerator of that lane is 0, while the old 4p - s_i did not. Random sampling of
    /// class NC31 misses this; it shows eq is exact only for canonical lanes.
    function testAuditEqLaneBetweenPAnd2p31() external pure {
        uint256 x = (uint256(1) << 31) - 1;
        uint256 a = x << 192; // lane 1 only: c1 = c6 = 0, so m_1 = 0
        uint256 b = x << 192;
        bool differs = Packed.eq(a, b) != OPacked.eq(a, b);
        console.log("eq lane1 = 2^31-1 in both operands differs:", differs);
        require(differs, "EXPECTED_DIFF");
        // Both are still canonical outputs but not congruent: a real value change.
        require(Packed.eq(a, b) >> 96 != 0, "SHAPE");
    }

    /// Exhaustive lane-wise edges for the c operand of mulAdd with a = b = canonical edges.
    function testAuditMulAddEdgeC() external pure {
        uint256[8] memory e = [uint256(0), 1, P - 1, P, P + 1, (1 << 31) - 1, 1 << 31, (1 << 32) - 1];
        uint256 diffsCanon;
        uint256 diffsNon;
        for (uint256 x; x < 8; ++x) {
            for (uint256 y; y < 8; ++y) {
                for (uint256 l; l < 5; ++l) {
                    uint256 a = (P - 1 - x) << (224 - 32 * l);
                    uint256 b = (P - 1 - y) << 224;
                    uint256 c = e[x] << (224 - 32 * l) | e[y] << (224 - 32 * ((l + 1) % 5));
                    bool same = EF.mulAdd(a, b, c) == OEF.add(c, OPacked.mul(a, b));
                    if (x < 3 && y < 3) {
                        if (!same) ++diffsCanon;
                    } else if (!same) {
                        ++diffsNon;
                    }
                }
            }
        }
        console.log("mulAdd edge-c canonical diffs", diffsCanon, "non-canonical diffs", diffsNon);
        require(diffsCanon == 0, "DIFF_IN_CANONICAL_DOMAIN");
    }
}
