// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// Adversarial audit of the round-3 LeanVmConstraints change (v/r3-checks, 252ddc5) against the
// byte-identical HEAD~1 sources. ./xnew and ./xold are made by gas/audit/r3checks/expose.sh:
// copies of src/ and test/r3checks/orig/ whose ONLY difference is that `fractions` (and the old
// `virtualBus`) are internal, so the LogUp numerators/denominators can be compared element-wise.
// Every array handed to the library code is followed in memory by POISON words (canonical
// pseudo-random elements), so an unchecked read past an array yields a detectable value instead
// of reverting or reading zeros.

import { Test } from "forge-std/Test.sol";
import { console } from "forge-std/console.sol";
import { LeanVmGroupedLogUp as NG } from "./xnew/leanvm/LeanVmGroupedLogUp.sol";
import { LeanVmAir as NA } from "./xnew/leanvm/LeanVmAir.sol";
import { LeanVmPolynomial as NP } from "./xnew/leanvm/LeanVmPolynomial.sol";
import { LeanVmGroupedLogUp as OG } from "./xold/leanvm/LeanVmGroupedLogUp.sol";
import { LeanVmAir as OA } from "./xold/leanvm/LeanVmAir.sol";
import { LeanVmPolynomial as OP } from "./xold/leanvm/LeanVmPolynomial.sol";
import { KoalaBearExt5 as EF } from "../../src/field/KoalaBearExt5.sol";
import { KoalaBearPackedField as Packed } from "../../src/field/KoalaBearPackedField.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";
import { LeanVmGroupedLogUp as G } from "../../src/leanvm/LeanVmGroupedLogUp.sol";

interface IH {
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta, uint256 poison)
        external
        pure
        returns (uint256[] memory);

    function frac(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata beta,
        uint256 gamma,
        uint256 poison
    ) external pure returns (uint256[] memory nums, uint256[] memory dens);

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata beta,
        uint256[3] calldata gammaAlphaPower,
        uint256 poison
    ) external pure returns (uint256, uint256, uint256);
}

/// Poisoned memory copies: `src` followed by TAIL canonical pseudo-random words (seed != 0).
abstract contract Poison {
    uint256 internal constant TAIL = 160;
    uint256 internal constant P = 2_130_706_433;

    function word(uint256 seed, uint256 i) internal pure returns (uint256 out) {
        for (uint256 k; k < 5; ++k) out = (out << 32) | (uint256(keccak256(abi.encode(seed, i, k))) % P);
        out <<= 96;
    }

    function pz(uint256[] calldata src, uint256 seed) internal pure returns (uint256[] memory out) {
        uint256 n = src.length;
        out = new uint256[](n + TAIL);
        for (uint256 i; i < n; ++i) out[i] = src[i];
        if (seed != 0) for (uint256 i; i < TAIL; ++i) out[n + i] = word(seed, i);
        assembly ("memory-safe") { mstore(out, n) }
    }
}

contract HNew is IH, Poison {
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta, uint256 s)
        external
        pure
        returns (uint256[] memory)
    {
        uint256[] memory f = pz(flat, s);
        uint256[] memory sh = pz(shift, s + 1);
        uint256[] memory b = pz(beta, s + 2);
        if (which == 0) return NA.executionConstraints(f, sh, b);
        if (which == 1) return NA.extensionConstraints(f, sh, b);
        return NA.poseidonConstraints(f, b);
    }

    function airOf(uint256 kind, uint256[] memory values, uint256[] memory beta) internal pure returns (uint256[] memory a) {
        if (kind < 2) return a;
        uint256 n = NG.columns(kind - 2);
        uint256[] memory flat = NP.slice(values, 0, n);
        uint256[] memory shift = NP.slice(values, n + 5 * NG.groups(kind), NG.shifts(kind - 2));
        a = kind == 2
            ? NA.executionConstraints(flat, shift, beta)
            : (kind == 3 ? NA.extensionConstraints(flat, shift, beta) : NA.poseidonConstraints(flat, beta));
    }

    function frac(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata beta,
        uint256 gamma,
        uint256 s
    ) external pure returns (uint256[] memory, uint256[] memory) {
        NG.Challenges memory c;
        c.gamma = gamma;
        c.betaEq = pz(beta, s + 2);
        uint256[] memory v = pz(values, s + 3);
        uint256[] memory a = airOf(kind, v, c.betaEq);
        return NG.fractions(kind, height, pz(point, s + 4), v, c, a);
    }

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata beta,
        uint256[3] calldata gap,
        uint256 s
    ) external pure returns (uint256, uint256, uint256) {
        NG.Challenges memory c;
        c.gamma = gap[0];
        c.alpha = gap[1];
        c.betaEq = pz(beta, s + 2);
        return NG.section(kind, height, pz(point, s + 4), pz(values, s + 3), c, gap[2]);
    }
}

contract HOld is IH, Poison {
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta, uint256 s)
        external
        pure
        returns (uint256[] memory)
    {
        uint256[] memory f = pz(flat, s);
        uint256[] memory sh = pz(shift, s + 1);
        uint256[] memory b = pz(beta, s + 2);
        if (which == 0) return OA.executionConstraints(f, sh, b);
        if (which == 1) return OA.extensionConstraints(f, sh, b);
        return OA.poseidonConstraints(f, b);
    }

    function frac(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata beta,
        uint256 gamma,
        uint256 s
    ) external pure returns (uint256[] memory, uint256[] memory) {
        OG.Challenges memory c;
        c.gamma = gamma;
        c.betaEq = pz(beta, s + 2);
        uint256[] memory v = pz(values, s + 3);
        if (kind >= 2) {
            // section's slices and AIR call (old order), result unused by the old fractions.
            uint256 n = OG.columns(kind - 2);
            uint256[] memory flat = OP.slice(v, 0, n);
            uint256[] memory shift = OP.slice(v, n + 5 * OG.groups(kind), OG.shifts(kind - 2));
            if (kind == 2) OA.executionConstraints(flat, shift, c.betaEq);
            else if (kind == 3) OA.extensionConstraints(flat, shift, c.betaEq);
            else OA.poseidonConstraints(flat, c.betaEq);
        }
        return OG.fractions(kind, height, pz(point, s + 4), v, c);
    }

    function bus(uint256 kind, uint256[] calldata values, uint256[] calldata beta) external pure returns (uint256, uint256) {
        return OG.virtualBus(kind, values, beta);
    }

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata beta,
        uint256[3] calldata gap,
        uint256 s
    ) external pure returns (uint256, uint256, uint256) {
        OG.Challenges memory c;
        c.gamma = gap[0];
        c.alpha = gap[1];
        c.betaEq = pz(beta, s + 2);
        return OG.section(kind, height, pz(point, s + 4), pz(values, s + 3), c, gap[2]);
    }
}

contract R3AuditTest is Test {
    using { EF.add, EF.sub, Packed.mul } for uint256;

    uint256 private constant P = 2_130_706_433;
    uint256 private constant ONE = uint256(1) << 224;
    IH private hn;
    IH private ho;
    HOld private hold;

    function setUp() external {
        hn = new HNew();
        hold = new HOld();
        ho = IH(address(hold));
    }

    // ------------------------------------------------------------------ inputs

    function element(uint256 seed) internal pure returns (uint256 out) {
        for (uint256 i; i < 5; ++i) {
            uint256 c = uint256(keccak256(abi.encode(seed, i)));
            out = (out << 32) | (c % 11 == 0 ? P - 1 : (c % 13 == 0 ? 0 : c % P));
        }
        out <<= 96;
    }

    function elements(uint256 seed, uint256 n) internal pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) out[i] = element(uint256(keccak256(abi.encode(seed, n, i))));
    }

    function cols(uint256 kind) internal pure returns (uint256) {
        return G.columns(kind - 2);
    }

    function sameCall(bytes memory data) internal view returns (bool ok, bytes memory out) {
        (ok, out) = address(hn).staticcall(data);
        (bool ok2, bytes memory out2) = address(ho).staticcall(data);
        assertEq(ok, ok2, "success differs");
        assertEq(out, out2, "return/revert data differs");
    }

    // ------------------------------------------------------------------ centrepiece

    struct Case {
        uint256 kind;
        uint256 height;
        uint256[] point;
        uint256[] values;
        uint256[] beta;
        uint256 gamma;
        uint256 alpha;
        uint256 alphaPower;
    }

    function randomCase(uint256 seed, uint256 kind) internal pure returns (Case memory x) {
        x.kind = kind;
        x.height = uint256(keccak256(abi.encode(seed, "h"))) % 27;
        x.point = elements(seed ^ 1, kind < 2 ? x.height : uint256(keccak256(abi.encode(seed, "p"))) % 27);
        x.values = elements(seed ^ 2, G.claimCount(kind));
        x.beta = elements(seed ^ 3, 16);
        x.gamma = element(seed ^ 4);
        x.alpha = element(seed ^ 5);
        x.alphaPower = element(seed ^ 6);
    }

    /// The per-constraint vector of one section in alpha-power order (AIR constraints after the
    /// bus pair, then one LogUp inverse check per group), from the AIR vector and the LogUp
    /// fractions, plus the balance; independent re-implementation of section's combination.
    function vectorOf(Case memory x, uint256[] memory air, uint256[] memory nums, uint256[] memory dens)
        internal
        pure
        returns (uint256[] memory v, uint256 balance)
    {
        uint256 groups = G.groups(x.kind);
        uint256 airN = air.length > 2 ? air.length - 2 : 0;
        v = new uint256[](airN + groups);
        for (uint256 i; i < airN; ++i) v[i] = air[2 + i];
        uint256 start = G.helperStart(x.kind);
        for (uint256 g; g < groups; ++g) {
            uint256 j = g * 8;
            uint256 limit = j + 8 < nums.length ? j + 8 : nums.length;
            uint256 num = nums[j];
            uint256 den = dens[j];
            for (++j; j < limit; ++j) {
                num = num.mul(dens[j]).add(nums[j].mul(den));
                den = den.mul(dens[j]);
            }
            uint256 inverse = x.values[start + 5 * g + 4];
            for (uint256 k = 4; k != 0; --k) inverse = x.values[start + 5 * g + k - 1].add(timesX(inverse));
            v[airN + g] = inverse.mul(den).sub(ONE);
            balance = balance.add(inverse.mul(num));
        }
    }

    function timesX(uint256 value) internal pure returns (uint256) {
        uint256 top = (value >> 96) & 0xffffffff;
        return EF.add((value >> 32) & ~uint256(0xffffffffffffffffffffffff), EF.sub(top << 224, top << 160));
    }

    function airVec(IH h, uint256 kind, uint256[] memory values, uint256[] memory beta)
        internal
        view
        returns (uint256[] memory)
    {
        if (kind < 2) return new uint256[](0);
        uint256 n = cols(kind);
        uint256[] memory flat = new uint256[](n);
        for (uint256 i; i < n; ++i) flat[i] = values[i];
        uint256 sh = G.shifts(kind - 2);
        uint256[] memory shift = new uint256[](sh);
        for (uint256 i; i < sh; ++i) shift[i] = values[n + 5 * G.groups(kind) + i];
        return h.air(kind - 2, flat, shift, beta, 77);
    }

    /// Element-wise: AIR vector, LogUp numerators/denominators, old virtualBus vs new air[0..1],
    /// recombined vector vs section output for alpha 0, 1 and random. Returns the vector.
    function checkCase(Case memory x) internal view returns (uint256[] memory v) {
        uint256[] memory airN = airVec(hn, x.kind, x.values, x.beta);
        uint256[] memory airO = airVec(ho, x.kind, x.values, x.beta);
        assertEq(airN, airO, "AIR vector differs");
        if (x.kind >= 2) {
            assertEq(airN.length, x.kind == 2 ? 14 : (x.kind == 3 ? 35 : 96), "AIR count");
            (uint256 num, uint256 fp) = hold.bus(x.kind, x.values, x.beta);
            assertEq(x.kind == 2 ? airN[0] : EF.sub(0, airN[0]), num, "bus numerator: air[0] != old virtualBus");
            assertEq(airN[1], fp, "bus fingerprint: air[1] != old virtualBus");
        }
        (uint256[] memory nn, uint256[] memory dn) = hn.frac(x.kind, x.height, x.point, x.values, x.beta, x.gamma, 99);
        (uint256[] memory no, uint256[] memory dno) = ho.frac(x.kind, x.height, x.point, x.values, x.beta, x.gamma, 99);
        assertEq(nn, no, "LogUp numerators differ");
        assertEq(dn, dno, "LogUp denominators differ");
        uint256 balance;
        (v, balance) = vectorOf(x, airN, nn, dn);
        uint256[3] memory alphas = [uint256(0), ONE, x.alpha];
        for (uint256 a; a < 3; ++a) {
            uint256[3] memory gap = [x.gamma, alphas[a], x.alphaPower];
            (uint256 cN, uint256 bN, uint256 nN) = hn.section(x.kind, x.height, x.point, x.values, x.beta, gap, 5);
            (uint256 cO, uint256 bO, uint256 nO) = ho.section(x.kind, x.height, x.point, x.values, x.beta, gap, 5);
            assertEq(cN, cO, "section constraint differs");
            assertEq(bN, bO, "section balance differs");
            assertEq(nN, nO, "section next alpha differs");
            uint256 expect;
            uint256 pw = ONE;
            for (uint256 k; k < v.length; ++k) {
                expect = expect.add(pw.mul(v[k]));
                pw = pw.mul(alphas[a]);
            }
            assertEq(cN, expect.mul(x.alphaPower), "section != sum alpha^k v_k");
            assertEq(bN, balance, "balance != recomputed");
            assertEq(nN, x.alphaPower.mul(pw), "next alpha != alphaPower alpha^count");
        }
    }

    function testFuzzPerConstraint(uint256 seed) external view {
        for (uint256 kind; kind < 5; ++kind) checkCase(randomCase(seed, kind));
    }

    /// Constraint counts per kind (AIR constraints + LogUp checks), same in both builds.
    function testConstraintCounts() external view {
        uint256[5] memory want = [uint256(1), 1, 13, 35, 99];
        for (uint256 kind; kind < 5; ++kind) {
            uint256[] memory v = checkCase(randomCase(kind + 1000, kind));
            assertEq(v.length, want[kind], "constraint count");
            console.log("kind", kind, "constraints", v.length);
        }
    }

    // ------------------------------------------------------------------ sensitivity

    function outputs(IH h, Case memory x) internal view returns (bytes32) {
        uint256[3] memory gap = [x.gamma, x.alpha, x.alphaPower];
        (uint256 c, uint256 b, uint256 n) = h.section(x.kind, x.height, x.point, x.values, x.beta, gap, 5);
        (uint256[] memory nums, uint256[] memory dens) = h.frac(x.kind, x.height, x.point, x.values, x.beta, x.gamma, 5);
        return keccak256(abi.encode(c, b, n, nums, dens, airVec(h, x.kind, x.values, x.beta)));
    }

    function sensitivity(uint256 kind) internal view {
        Case memory x = randomCase(4242 + kind, kind);
        if (kind < 2) {
            x.height = 5;
            x.point = elements(9, 5);
        }
        bytes32 base = outputs(hn, x);
        assertEq(base, outputs(ho, x), "base differs");
        uint256 nv = x.values.length;
        uint256 slots = nv + 16 + x.point.length + 3;
        string memory unused;
        for (uint256 s; s < slots; ++s) {
            uint256 fresh = element(uint256(keccak256(abi.encode("perturb", kind, s))));
            uint256 saved;
            if (s < nv) (saved, x.values[s]) = (x.values[s], fresh);
            else if (s < nv + 16) (saved, x.beta[s - nv]) = (x.beta[s - nv], fresh);
            else if (s < nv + 16 + x.point.length) (saved, x.point[s - nv - 16]) = (x.point[s - nv - 16], fresh);
            else if (s == slots - 3) (saved, x.gamma) = (x.gamma, fresh);
            else if (s == slots - 2) (saved, x.alpha) = (x.alpha, fresh);
            else (saved, x.alphaPower) = (x.alphaPower, fresh);
            bytes32 a = outputs(hn, x);
            bytes32 b = outputs(ho, x);
            assertEq(a, b, "perturbed outputs differ");
            if (a == base) {
                unused = string.concat(
                    unused,
                    s < nv ? "v" : (s < nv + 16 ? "beta" : (s < nv + 16 + x.point.length ? "pt" : "ch")),
                    vm.toString(s < nv ? s : (s < nv + 16 ? s - nv : (s < nv + 16 + x.point.length ? s - nv - 16 : s - slots + 3))),
                    " "
                );
            }
            if (s < nv) x.values[s] = saved;
            else if (s < nv + 16) x.beta[s - nv] = saved;
            else if (s < nv + 16 + x.point.length) x.point[s - nv - 16] = saved;
            else if (s == slots - 3) x.gamma = saved;
            else if (s == slots - 2) x.alpha = saved;
            else x.alphaPower = saved;
        }
        console.log("kind", kind, "slots affecting nothing (both builds):", unused);
    }

    function testSensitivity0() external view { sensitivity(0); }
    function testSensitivity1() external view { sensitivity(1); }
    function testSensitivity2() external view { sensitivity(2); }
    function testSensitivity3() external view { sensitivity(3); }
    function testSensitivity4() external view { sensitivity(4); }

    // ------------------------------------------------------------------ shapes with poison

    function shapesAir(uint256 which) internal view {
        uint256 fl = which == 0 ? 20 : (which == 1 ? 29 : 110);
        uint256 sl = which == 0 ? 2 : (which == 1 ? 13 : 0);
        uint256[] memory flat = elements(1, fl + 2);
        uint256[] memory shift = elements(2, 15);
        uint256[] memory beta = elements(3, 18);
        uint256 n;
        uint256 okN;
        for (uint256 f; f <= fl + 2; ++f) {
            for (uint256 s; s <= (which == 2 ? 2 : sl + 2); ++s) {
                for (uint256 b; b <= 18; ++b) {
                    (bool ok,) = sameCall(
                        abi.encodeCall(IH.air, (which, prefix(flat, f), prefix(shift, s), prefix(beta, b), 31337))
                    );
                    ++n;
                    if (ok) ++okN;
                }
            }
        }
        console.log("air", which, "shape cases", n);
        console.log("  accepted", okN);
    }

    function prefix(uint256[] memory a, uint256 n) internal pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) out[i] = a[i];
    }

    function testShapesAirExecution() external view { shapesAir(0); }
    function testShapesAirExtension() external view { shapesAir(1); }
    function testShapesAirPoseidon() external view { shapesAir(2); }

    /// kinds 2..4: values length 0..claimCount+2 x betaEq length 0..18 through section and fractions.
    function shapesSection(uint256 kind) internal view {
        uint256 cc = G.claimCount(kind);
        uint256[] memory values = elements(11, cc + 2);
        uint256[] memory beta = elements(12, 18);
        uint256[] memory point = elements(13, 4);
        uint256[3] memory gap = [element(14), element(15), element(16)];
        uint256 n;
        for (uint256 v; v <= cc + 2; ++v) {
            for (uint256 b; b <= 18; ++b) {
                sameCall(abi.encodeCall(IH.section, (kind, 4, point, prefix(values, v), prefix(beta, b), gap, 4242)));
                sameCall(abi.encodeCall(IH.frac, (kind, 4, point, prefix(values, v), prefix(beta, b), gap[0], 4242)));
                n += 2;
            }
        }
        console.log("kind", kind, "section/fractions shape cases", n);
    }

    function testShapesSection2() external view { shapesSection(2); }
    function testShapesSection3() external view { shapesSection(3); }
    function testShapesSection4() external view { shapesSection(4); }

    /// kinds 0/1: heights 0..300 x values length 0..23 x betaEq 15/16 (point length 3), then point
    /// lengths 0..40 and 250..260 x betaEq 0..18 x values 15, 16, 20, 21 x heights 0, 26, 29, 30.
    function shapesBus(uint256 kind) internal view {
        uint256[] memory values = elements(21, 23);
        uint256[] memory beta = elements(22, 18);
        uint256[] memory point = elements(23, 260);
        uint256[3] memory gap = [element(24), element(25), element(26)];
        uint256 n;
        for (uint256 h; h <= 300; ++h) {
            for (uint256 v; v <= 23; ++v) {
                for (uint256 b = 15; b <= 16; ++b) {
                    sameCall(abi.encodeCall(IH.section, (kind, h, prefix(point, 3), prefix(values, v), prefix(beta, b), gap, 777)));
                    ++n;
                }
            }
        }
        uint256[4] memory vl = [uint256(15), 16, 20, 21];
        uint256[4] memory hs = [uint256(0), 26, 29, 30];
        for (uint256 p; p <= 260; ++p) {
            if (p > 40 && p < 250) continue;
            for (uint256 b; b <= 18; b += (p % 3 == 0 ? 1 : 6)) {
                for (uint256 i; i < 4; ++i) {
                    sameCall(abi.encodeCall(IH.section, (kind, hs[(p + i) % 4], prefix(point, p), prefix(values, vl[i]), prefix(beta, b), gap, 778)));
                    ++n;
                }
            }
        }
        console.log("kind", kind, "bus shape cases", n);
    }

    function testShapesBus0() external view { shapesBus(0); }
    function testShapesBus1() external view { shapesBus(1); }
}
