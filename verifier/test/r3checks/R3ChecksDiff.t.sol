// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test } from "forge-std/Test.sol";
import { LeanVmConstraints as NewC } from "../../src/leanvm/LeanVmConstraints.sol";
import { LeanVmGroupedLogUp as G } from "../../src/leanvm/LeanVmGroupedLogUp.sol";
import { LeanVmConstraints as OrigC } from "./orig/leanvm/LeanVmConstraints.sol";
import { LeanVmAir as NAir } from "../../src/leanvm/LeanVmAir.sol";
import { LeanVmAir as OAir } from "./orig/leanvm/LeanVmAir.sol";
import { LeanVmGroupedLogUp as OG } from "./orig/leanvm/LeanVmGroupedLogUp.sol";

/// The library entry points LeanVmConstraints is built from, new and pre-change, as external calls.
interface ILibs {
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta)
        external
        pure
        returns (uint256[] memory);

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata betaEq,
        uint256 gamma,
        uint256 alpha,
        uint256 alphaPower
    ) external pure returns (uint256, uint256, uint256);
}

contract NewLibs is ILibs {
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta)
        external
        pure
        returns (uint256[] memory)
    {
        if (which == 0) return NAir.executionConstraints(flat, shift, beta);
        if (which == 1) return NAir.extensionConstraints(flat, shift, beta);
        return NAir.poseidonConstraints(flat, beta);
    }

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata betaEq,
        uint256 gamma,
        uint256 alpha,
        uint256 alphaPower
    ) external pure returns (uint256, uint256, uint256) {
        G.Challenges memory c;
        c.gamma = gamma;
        c.betaEq = betaEq;
        c.alpha = alpha;
        return G.section(kind, height, point, values, c, alphaPower);
    }
}

contract OrigLibs is ILibs {
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta)
        external
        pure
        returns (uint256[] memory)
    {
        if (which == 0) return OAir.executionConstraints(flat, shift, beta);
        if (which == 1) return OAir.extensionConstraints(flat, shift, beta);
        return OAir.poseidonConstraints(flat, beta);
    }

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata betaEq,
        uint256 gamma,
        uint256 alpha,
        uint256 alphaPower
    ) external pure returns (uint256, uint256, uint256) {
        OG.Challenges memory c;
        c.gamma = gamma;
        c.betaEq = betaEq;
        c.alpha = alpha;
        return OG.section(kind, height, point, values, c, alphaPower);
    }
}

/// Differential test of LeanVmConstraints (round 3: unchecked AIR/LogUp reads with hoisted shape
/// checks, small-constant products, LogUp fingerprint distributivity, ...) against a byte-identical
/// copy of the pre-change sources in ./orig. Both contracts get the same calldata; success and the
/// full return or revert data must match, on canonical inputs and on malformed shapes.
contract R3ChecksDiffTest is Test {
    uint256 private constant P = 2_130_706_433;
    uint256 private constant ONE = uint256(1) << 224;

    NewC private fresh;
    OrigC private orig;
    ILibs private newLibs;
    ILibs private origLibs;

    struct Input {
        G.Layout l;
        G.Claims c;
        G.Challenges h;
        uint256[] point;
    }

    function setUp() external {
        fresh = new NewC();
        orig = new OrigC();
        newLibs = new NewLibs();
        origLibs = new OrigLibs();
    }

    function sameLibs(bytes memory data) private view returns (bool ok, bytes memory out) {
        (ok, out) = address(newLibs).staticcall(data);
        (bool okOrig, bytes memory outOrig) = address(origLibs).staticcall(data);
        assertEq(ok, okOrig, "library success differs");
        assertEq(out, outOrig, "library return/revert data differs");
    }

    function element(uint256 seed) private pure returns (uint256 out) {
        for (uint256 i; i < 5; ++i) {
            uint256 c = uint256(keccak256(abi.encode(seed, i)));
            out = (out << 32) | (c % 11 == 0 ? P - 1 : (c % 13 == 0 ? 0 : c % P));
        }
        out <<= 96;
    }

    function elements(uint256 seed, uint256 n) private pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) out[i] = element(uint256(keccak256(abi.encode(seed, n, i))));
    }

    function input(uint256 seed, uint256[5] memory heights) private pure returns (Input memory x) {
        uint256[5] memory order = [uint256(0), 1, 2, 3, 4];
        for (uint256 i; i < 5; ++i) {
            for (uint256 j = i + 1; j < 5; ++j) {
                uint256 a = order[i];
                uint256 b = order[j];
                if (heights[b] > heights[a] || (heights[a] == heights[b] && b < a)) {
                    order[i] = b;
                    order[j] = a;
                }
            }
        }
        x.l.heights = heights;
        x.l.order = order;
        x.l.maximum = heights[order[0]];
        for (uint256 kind; kind < 5; ++kind) {
            x.c.values[kind] = elements(seed ^ (kind + 1), G.claimCount(kind));
            x.c.points[kind] = elements(seed ^ (kind + 101), heights[kind]);
        }
        x.h.gamma = element(seed ^ 201);
        x.h.betaEq = elements(seed ^ 202, 16);
        x.h.equality = elements(seed ^ 203, x.l.maximum);
        x.h.alpha = element(seed ^ 204);
        x.h.balance = element(seed ^ 205);
        x.point = elements(seed ^ 206, x.l.maximum);
    }

    function randomHeights(uint256 seed) private pure returns (uint256[5] memory heights) {
        for (uint256 i; i < 5; ++i) heights[i] = 3 + uint256(keccak256(abi.encode(seed, "h", i))) % 9;
    }

    function call(address target, Input memory x) private view returns (bool ok, bytes memory out) {
        (ok, out) = target.staticcall(abi.encodeCall(NewC.evaluate, (x.l, x.c, x.h, x.point)));
    }

    /// Both versions on the same input; returns the common outcome.
    function same(Input memory x) private view returns (bool ok, bytes memory out) {
        (ok, out) = call(address(fresh), x);
        (bool okOrig, bytes memory outOrig) = call(address(orig), x);
        assertEq(ok, okOrig, "success differs");
        assertEq(out, outOrig, "return/revert data differs");
    }

    function value(Input memory x) private view returns (uint256) {
        (bool ok, bytes memory out) = same(x);
        assertTrue(ok, "valid input rejected");
        return abi.decode(out, (uint256));
    }

    function resized(uint256[] memory a, uint256 n, uint256 seed) private pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) {
            out[i] = i < a.length ? a[i] : element(uint256(keccak256(abi.encode(seed, i))));
        }
    }

    // ---------------------------------------------------------------- canonical inputs

    function testFuzzCanonical(uint256 seed) external view {
        value(input(seed, randomHeights(seed)));
    }

    function testCanonicalEqualAndExtremeHeights() external view {
        value(input(7, [uint256(6), 6, 6, 6, 6]));
        value(input(8, [uint256(4), 9, 4, 9, 4]));
        value(input(9, [uint256(1), 1, 1, 1, 1]));
        value(input(10, [uint256(23), 19, 22, 20, 21]));
        value(input(11, [uint256(28), 3, 3, 3, 3]));
        // Heights that the layout never yields but a direct caller may send.
        value(input(12, [uint256(0), 0, 0, 0, 0]));
        // 1 << 31 >= p: EF.fromBase reverts in the memory fingerprints (same revert data).
        (bool ok,) = same(input(13, [uint256(31), 2, 2, 2, 2]));
        assertFalse(ok);
    }

    /// Inputs at the edges of the canonical range: all zero, all p - 1, all one.
    function testCanonicalEdgeValues() external view {
        uint256 lanes = (1 << 128) | (1 << 96) | (1 << 64) | (1 << 32) | 1;
        uint256[3] memory fills = [uint256(0), ONE, ((P - 1) * lanes) << 96];
        for (uint256 t; t < 3; ++t) {
            Input memory x = input(t, [uint256(5), 4, 6, 3, 7]);
            for (uint256 k; k < 5; ++k) {
                for (uint256 i; i < x.c.values[k].length; ++i) x.c.values[k][i] = fills[t];
                for (uint256 i; i < x.c.points[k].length; ++i) x.c.points[k][i] = fills[t];
            }
            for (uint256 i; i < 16; ++i) x.h.betaEq[i] = fills[t];
            x.h.alpha = fills[t];
            x.h.gamma = fills[t];
            value(x);
        }
    }

    /// Every single input word, perturbed alone, changes the output identically in both
    /// versions; every claim value below claimCount and every used betaEq entry must matter
    /// (a dropped or zero-weighted constraint input would not).
    function testEachInputMatters() external view {
        Input memory x = input(0xabc, [uint256(5), 4, 6, 3, 7]);
        uint256 base = value(x);
        for (uint256 kind; kind < 5; ++kind) {
            uint256[] memory v = x.c.values[kind];
            for (uint256 i; i < v.length; ++i) {
                uint256 old = v[i];
                v[i] = element(old ^ 0x55);
                assertTrue(value(x) != base, "claim value without effect");
                v[i] = old;
            }
        }
        for (uint256 i; i < 16; ++i) {
            uint256 old = x.h.betaEq[i];
            x.h.betaEq[i] = element(old ^ 0x77);
            uint256 changed = value(x);
            // betaEq[13], [14] are not used by any bus (the fingerprints use 0..12 and 15).
            if (i != 13 && i != 14) assertTrue(changed != base, "betaEq entry without effect");
            else assertEq(changed, base);
            x.h.betaEq[i] = old;
        }
        uint256 alpha = x.h.alpha;
        x.h.alpha = element(alpha ^ 1);
        assertTrue(value(x) != base);
        x.h.alpha = alpha;
        uint256 gamma = x.h.gamma;
        x.h.gamma = element(gamma ^ 1);
        assertTrue(value(x) != base);
        x.h.gamma = gamma;
        for (uint256 kind; kind < 5; ++kind) {
            uint256[] memory q = x.c.points[kind];
            for (uint256 i; i < q.length; ++i) {
                uint256 old = q[i];
                q[i] = element(old ^ 0x99);
                assertTrue(value(x) != base, "claim point without effect");
                q[i] = old;
            }
        }
    }

    /// Alpha at 0, 1, p - 1 and random: with alpha = 1 every constraint has the same weight,
    /// with alpha = 0 only the first of each section counts.
    function testAlphaEdgeValues() external view {
        uint256[4] memory alphas = [uint256(0), ONE, element(5), (P - 1) << 224];
        for (uint256 t; t < 4; ++t) {
            Input memory x = input(t + 40, [uint256(5), 4, 6, 3, 7]);
            x.h.alpha = alphas[t];
            value(x);
        }
    }

    // ---------------------------------------------------------------- malformed shapes

    function testShapeClaimValues() external view {
        uint256[5] memory heights = [uint256(5), 4, 6, 3, 7];
        for (uint256 kind; kind < 5; ++kind) {
            uint256 n = G.claimCount(kind);
            uint256[9] memory lengths = [uint256(0), 1, 2, n / 2, n - 5, n - 1, n + 1, n + 7, 3 * n];
            for (uint256 j; j < 9; ++j) {
                Input memory x = input(kind * 100 + j, heights);
                x.c.values[kind] = resized(x.c.values[kind], lengths[j], j);
                same(x);
            }
        }
        // Every length 0..claimCount for the memory and bytecode groups.
        for (uint256 kind; kind < 2; ++kind) {
            for (uint256 len; len <= 22; ++len) {
                Input memory x = input(len + 7, heights);
                x.c.values[kind] = resized(x.c.values[kind], len, len);
                same(x);
            }
        }
    }

    function testShapeBetaEq() external view {
        uint256[7] memory lengths = [uint256(0), 1, 2, 12, 13, 15, 17];
        for (uint256 j; j < 7; ++j) {
            Input memory x = input(j + 300, [uint256(5), 4, 6, 3, 7]);
            x.h.betaEq = resized(x.h.betaEq, lengths[j], j);
            same(x);
            // With a short claim vector of the first group too.
            x.c.values[x.l.order[0]] = resized(x.c.values[x.l.order[0]], 1, j);
            same(x);
            x.c.values[x.l.order[0]] = new uint256[](0);
            same(x);
        }
    }

    /// Heights for which `i << height` leaves the base field for some i < 8 (EF.fromBase reverts
    /// in the memory/bytecode fingerprints), combined with short claim vectors and betaEq.
    function testShapeHugeHeights() external view {
        hugeHeights(0);
    }

    function testShapeHugeHeightsBytecode() external view {
        hugeHeights(1);
    }

    function hugeHeights(uint256 kind) private view {
        uint256[10] memory hs = [uint256(28), 29, 30, 31, 32, 100, 253, 255, 256, 300];
        uint256[8] memory lens = [uint256(0), 1, 2, 3, 7, 8, 16, 21];
        Input memory x = input(kind, [uint256(5), 4, 6, 3, 7]);
        x.l.order = [kind, 1 - kind, 2, 3, 4];
        uint256[] memory full = x.c.values[kind];
        uint256[] memory beta = x.h.betaEq;
        uint256[] memory shortBeta = resized(beta, 15, 0);
        for (uint256 a; a < 10; ++a) {
            x.l.heights[kind] = hs[a];
            for (uint256 b; b < 8; ++b) {
                // A prefix of the same array: only the length word changes.
                assembly ("memory-safe") { mstore(full, mload(add(lens, shl(5, b)))) }
                x.c.values[kind] = full;
                x.h.betaEq = beta;
                same(x);
                x.h.betaEq = shortBeta;
                same(x);
            }
            assembly ("memory-safe") { mstore(full, 21) }
        }
    }

    function testShapePoints() external view {
        uint256[5] memory heights = [uint256(5), 4, 6, 3, 7];
        uint256[8] memory lengths = [uint256(0), 1, 2, 31, 32, 33, 256, 257];
        for (uint256 kind; kind < 5; ++kind) {
            for (uint256 j; j < 8; ++j) {
                Input memory x = input(kind * 10 + j + 500, heights);
                x.c.points[kind] = resized(x.c.points[kind], lengths[j], j);
                same(x);
            }
            Input memory y = input(kind + 600, heights);
            y.c.points[kind] = resized(y.c.points[kind], heights[kind] + 1, 1);
            same(y);
            y.c.points[kind] = resized(y.c.points[kind], heights[kind] - 1, 1);
            same(y);
        }
        Input memory z = input(700, heights);
        z.point = resized(z.point, 6, 1);
        same(z);
        z.point = new uint256[](0);
        same(z);
        z = input(701, heights);
        z.h.equality = resized(z.h.equality, 3, 1);
        same(z);
        z.h.equality = resized(z.h.equality, 40, 1);
        same(z);
    }

    function testShapeOrder() external view {
        uint256[5] memory heights = [uint256(5), 4, 6, 3, 7];
        Input memory x = input(800, heights);
        x.l.order = [uint256(5), 0, 1, 2, 3];
        same(x);
        x.l.order = [uint256(4), 2, 0, 1, type(uint256).max];
        same(x);
        x.l.order = [uint256(0), 0, 0, 0, 0];
        same(x);
        x.l.order = [uint256(4), 3, 2, 1, 0];
        same(x);
    }

    /// Large arrays (thousands of words) everywhere a length is free.
    function testShapeHuge() external view {
        Input memory x = input(900, [uint256(5), 4, 6, 3, 7]);
        for (uint256 kind; kind < 5; ++kind) x.c.values[kind] = resized(x.c.values[kind], 2000, kind);
        x.h.betaEq = resized(x.h.betaEq, 3000, 1);
        x.h.equality = resized(x.h.equality, 1000, 2);
        same(x);
        x.point = resized(x.point, 1000, 3);
        same(x);
    }

    function testFuzzShape(uint256 seed, uint8 which, uint16 len) external view {
        Input memory x = input(seed, randomHeights(seed));
        uint256 n = uint256(len) % 160;
        uint256 kind = uint256(which) % 5;
        if (which % 3 == 0) x.c.values[kind] = resized(x.c.values[kind], n, seed);
        else if (which % 3 == 1) x.h.betaEq = resized(x.h.betaEq, n % 20, seed);
        else x.l.heights[kind] = n % 2 == 0 ? n : 256 + n;
        same(x);
    }

    // ---------------------------------------------------------------- library entry points

    /// Every flat length 0..columns + 2 (all of 58..77 for Poseidon, where Linear.partialRounds
    /// reverts with its own error), shift lengths around the table's, betaEq 15/16/17.
    function testAirLengths() external view {
        uint256[3] memory cols = [uint256(20), 29, 110];
        uint256[3] memory shs = [uint256(2), 13, 0];
        for (uint256 w; w < 3; ++w) {
            for (uint256 f; f <= cols[w] + 2; ++f) {
                for (uint256 b = 15; b <= 17; ++b) {
                    if (b != 16 && f % 7 != 0 && f + 1 < cols[w]) continue;
                    sameLibs(abi.encodeCall(ILibs.air, (w, elements(f, f), elements(1, shs[w]), elements(2, b))));
                }
            }
            for (uint256 sh; sh <= shs[w] + 2; ++sh) {
                sameLibs(abi.encodeCall(ILibs.air, (w, elements(3, cols[w]), elements(4, sh), elements(2, 16))));
            }
        }
    }

    /// section for kinds 0..6 (5 and 6 reach it only directly), any height, claim, point and betaEq
    /// lengths around the valid ones.
    function testFuzzSection(uint256 seed, uint8 kind, uint16 height, uint8 plen, int8 dv, uint8 nbeta)
        external
        view
    {
        uint256 k = kind % 7;
        uint256 claim = k < 5 ? G.claimCount(k) : 115;
        int256 vl = int256(claim) + int256(dv % 6);
        uint256 h = height % 4 == 0 ? height : height % 40;
        sameLibs(
            abi.encodeCall(
                ILibs.section,
                (
                    k,
                    h,
                    elements(seed ^ 1, plen % 36),
                    elements(seed, vl < 0 ? 0 : uint256(vl)),
                    elements(seed ^ 2, nbeta % 5 == 0 ? nbeta % 17 : 16),
                    element(seed ^ 3),
                    element(seed ^ 4),
                    element(seed ^ 5)
                )
            )
        );
    }
}
