// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// Round-4 differential + reference tests of the Poseidon AIR kernels (LeanVmAirLinear: fullRoundPair's CRT
// MDS, partialRounds' addressing, _transform's unrolled loop), of LeanVmAir.poseidonConstraints, and of
// LeanVmPolynomial.nextAndEq (four products per coordinate).
// Oracles: NEW = src; OLD = byte-identical pre-change copies in ./orig; REF = independent mulmod reference below.
// Scale: default (gate) runs a few thousand cases; R4P_FULL=1 runs the >= 1e6 random cases (gas/r4poseidon/run.sh).
import { Test } from "forge-std/Test.sol";
import { LeanVmAirLinear as NL } from "../../src/leanvm/LeanVmAirLinear.sol";
import { LeanVmAirLinear as OL } from "./orig/leanvm/LeanVmAirLinear.sol";
import { LeanVmAir as NA } from "../../src/leanvm/LeanVmAir.sol";
import { LeanVmAir as OA } from "./orig/leanvm/LeanVmAir.sol";
import { LeanVmPolynomial as NP } from "../../src/leanvm/LeanVmPolynomial.sol";
import { LeanVmPolynomial as OP } from "./orig/leanvm/LeanVmPolynomial.sol";
import { LeanVmPoseidonAirConstants as C } from "../../src/leanvm/LeanVmPoseidonAirConstants.sol";
import { KoalaBearExt5 as EF } from "../../src/field/KoalaBearExt5.sol";

contract R4PoseidonTest is Test {
    uint256 constant P = 2_130_706_433;
    uint256 constant ONE = uint256(1) << 224;

    // ------------------------------------------------------------------ independent reference
    function lane(uint256 a, uint256 k) internal pure returns (uint256) {
        return (a >> (224 - 32 * k)) & 0xffffffff;
    }

    function setLane(uint256 a, uint256 k, uint256 v) internal pure returns (uint256) {
        uint256 s = 224 - 32 * k;
        return (a & ~(uint256(0xffffffff) << s)) | (v << s);
    }

    /// a*b in F_p[X]/(X^5 + X^2 - 1) by schoolbook with mulmod, X^k = X^(k-5) - X^(k-3) from the top.
    function refMul(uint256 a, uint256 b) internal pure returns (uint256 out) {
        uint256[9] memory c;
        for (uint256 i; i < 5; ++i) {
            for (uint256 j; j < 5; ++j) c[i + j] = addmod(c[i + j], mulmod(lane(a, i), lane(b, j), P), P);
        }
        for (uint256 k = 8; k > 4; --k) {
            c[k - 5] = addmod(c[k - 5], c[k], P);
            c[k - 3] = addmod(c[k - 3], P - c[k], P);
        }
        for (uint256 k; k < 5; ++k) out = setLane(out, k, c[k]);
    }

    function refAdd(uint256 a, uint256 b) internal pure returns (uint256 out) {
        for (uint256 k; k < 5; ++k) out = setLane(out, k, addmod(lane(a, k), lane(b, k), P));
    }

    function refSub(uint256 a, uint256 b) internal pure returns (uint256 out) {
        for (uint256 k; k < 5; ++k) out = setLane(out, k, addmod(lane(a, k), P - lane(b, k), P));
    }

    function word4(bytes memory blob, uint256 index) internal pure returns (uint256 v) {
        v = (uint256(uint8(blob[4 * index])) << 24) | (uint256(uint8(blob[4 * index + 1])) << 16)
            | (uint256(uint8(blob[4 * index + 2])) << 8) | uint256(uint8(blob[4 * index + 3]));
    }

    uint256[16] internal MDS_ROW = [uint256(1), 1, 51, 1, 11, 17, 2, 1, 101, 63, 15, 2, 67, 22, 13, 3];

    /// One full round: + rc (lane 0), cube, y_i = sum_k c_k x_(i+k mod 16) per lane with mulmod. Also returns the cubes.
    function refFullRound(uint256[16] memory s, bytes memory blob, uint256 rcIndex)
        internal
        view
        returns (uint256[16] memory out, uint256[16] memory cubes)
    {
        for (uint256 i; i < 16; ++i) {
            // rc < 2^32 may exceed p only for synthetic blobs: x0 + rc < 2^33 then reduced, as in the kernels.
            uint256 x = setLane(s[i], 0, (lane(s[i], 0) + word4(blob, rcIndex + i)) % P);
            cubes[i] = refMul(refMul(x, x), x);
        }
        for (uint256 i; i < 16; ++i) {
            for (uint256 k; k < 5; ++k) {
                uint256 acc;
                for (uint256 j; j < 16; ++j) acc = addmod(acc, mulmod(MDS_ROW[j], lane(cubes[(i + j) % 16], k), P), P);
                out[i] = setLane(out[i], k, acc);
            }
        }
    }

    function refFullRoundPair(uint256[16] memory s, bytes memory blob, uint256 offset)
        internal
        view
        returns (uint256[16] memory)
    {
        (uint256[16] memory mid,) = refFullRound(s, blob, offset);
        (uint256[16] memory out,) = refFullRound(mid, blob, offset + 16);
        return out;
    }

    /// Dense u32 matrix (row-major at offset) times the state, per lane with mulmod.
    function refTransform(uint256[16] memory s, bytes memory blob, uint256 offset)
        internal
        pure
        returns (uint256[16] memory out)
    {
        for (uint256 i; i < 16; ++i) {
            for (uint256 k; k < 5; ++k) {
                uint256 acc;
                for (uint256 j; j < 16; ++j) acc = addmod(acc, mulmod(word4(blob, offset + 16 * i + j), lane(s[j], k), P), P);
                out[i] = setLane(out[i], k, acc);
            }
        }
    }

    /// The sparse partial rounds: cubes[r] = s0^3; x = post_r (+ rc_r for r < 19);
    /// s0' = row_r[0] x + sum_(i>=1) row_r[i] t_i; t_i += x v_r[i-1].
    function refPartial(uint256[16] memory s, uint256[] memory posts, bytes memory blob)
        internal
        pure
        returns (uint256[20] memory cubes, uint256[16] memory out)
    {
        out = s;
        for (uint256 r; r < 20; ++r) {
            cubes[r] = refMul(refMul(out[0], out[0]), out[0]);
            uint256 x = posts[r];
            if (r < 19) x = setLane(x, 0, (lane(x, 0) + word4(blob, C.SPARSE_SCALAR_RC + r)) % P);
            uint256 s0;
            for (uint256 k; k < 5; ++k) {
                uint256 acc = mulmod(word4(blob, C.SPARSE_FIRST_ROW + 16 * r), lane(x, k), P);
                for (uint256 i = 1; i < 16; ++i) {
                    acc = addmod(acc, mulmod(word4(blob, C.SPARSE_FIRST_ROW + 16 * r + i), lane(out[i], k), P), P);
                }
                s0 = setLane(s0, k, acc);
            }
            for (uint256 i = 1; i < 16; ++i) {
                uint256 t;
                for (uint256 k; k < 5; ++k) {
                    uint256 v = word4(blob, C.SPARSE_V + 16 * r + i - 1);
                    t = setLane(t, k, addmod(lane(out[i], k), mulmod(lane(x, k), v, P), P));
                }
                out[i] = t;
            }
            out[0] = s0;
        }
    }

    /// next(x, y) + eq(x, y) by the closed form: sum over the carry position k.
    function refNextAndEq(uint256[] memory x, uint256[] memory y, uint256 offset)
        internal
        pure
        returns (uint256 out, uint256 eq)
    {
        uint256 n = x.length;
        eq = ONE;
        uint256 all = ONE;
        for (uint256 j; j < n; ++j) {
            uint256 xy = refMul(x[j], y[offset + j]);
            eq = refMul(eq, refAdd(refSub(refSub(ONE, x[j]), y[offset + j]), refAdd(xy, xy)));
            all = refMul(all, xy);
        }
        for (uint256 k; k < n; ++k) {
            uint256 term = refMul(y[offset + k], refSub(ONE, x[k]));
            for (uint256 j; j < k; ++j) {
                uint256 xy = refMul(x[j], y[offset + j]);
                term = refMul(term, refAdd(refSub(refSub(ONE, x[j]), y[offset + j]), refAdd(xy, xy)));
            }
            for (uint256 j = k + 1; j < n; ++j) term = refMul(term, refMul(x[j], refSub(ONE, y[offset + j])));
            out = refAdd(out, term);
        }
        out = refAdd(out, all);
    }

    // ------------------------------------------------------------------ inputs
    function full() internal view returns (bool) {
        return vm.envOr("R4P_FULL", uint256(0)) == 1;
    }

    function rnd(uint256 seed, uint256 i) internal pure returns (uint256 out) {
        uint256 h = uint256(keccak256(abi.encode(seed, i)));
        for (uint256 k; k < 5; ++k) out |= ((((h >> (48 * k)) & 0xffffffffffff) % P) << (224 - 32 * k));
    }

    uint256[4] internal GRID = [uint256(0), 1, P - 2, P - 1];

    function gridElem(uint256 code) internal view returns (uint256 out) {
        for (uint256 k; k < 5; ++k) out = setLane(out, k, GRID[(code >> (2 * k)) & 3]);
    }

    function eqState(uint256[16] memory a, uint256[16] memory b, string memory what) internal pure {
        for (uint256 i; i < 16; ++i) require(a[i] == b[i], what);
    }

    function copy(uint256[16] memory a) internal pure returns (uint256[16] memory b) {
        for (uint256 i; i < 16; ++i) b[i] = a[i];
    }

    // Loops at full scale would exhaust memory: every case restores the free memory pointer.
    function fmp() internal pure returns (uint256 m) {
        assembly { m := mload(0x40) }
    }

    function restore(uint256 m) internal pure {
        assembly { mstore(0x40, m) }
    }

    // ------------------------------------------------------------------ fullRoundPair
    uint256[4] internal OFFSETS = [C.INITIAL, C.INITIAL + 32, C.FINAL, C.FINAL + 32];

    /// NEW == OLD on one state for every real offset; NEW == REF on `withRef`.
    function checkPair(uint256[16] memory s, bytes memory blob, bool withRef) internal view {
        for (uint256 o; o < 4; ++o) {
            uint256[16] memory a = copy(s);
            uint256[16] memory b = copy(s);
            NL.fullRoundPair(a, blob, OFFSETS[o]);
            OL.fullRoundPair(b, blob, OFFSETS[o]);
            eqState(a, b, "FULL_NEW_OLD");
            if (withRef) eqState(a, refFullRoundPair(s, blob, OFFSETS[o]), "FULL_NEW_REF");
        }
    }

    /// 4 offsets per case; at full scale 4 shards x 62,500 cases = 1e6 fullRoundPair calls (NEW vs OLD).
    function fullRandom(uint256 shard) internal view {
        bytes memory blob = C.values();
        uint256 n = full() ? 62_500 : 16;
        for (uint256 c = shard * 1e7; c < shard * 1e7 + n; ++c) {
            uint256 mark = fmp();
            uint256[16] memory s;
            for (uint256 i; i < 16; ++i) s[i] = rnd(c, i);
            checkPair(s, blob, c % 1e7 < 4);
            restore(mark);
        }
    }

    function testFullRandom() external view { fullRandom(0); }
    function testFullRandom1() external view { fullRandom(1); }
    function testFullRandom2() external view { fullRandom(2); }
    function testFullRandom3() external view { fullRandom(3); }

    /// Exhaustive {0, 1, p-2, p-1}^5 on state element e, the others random.
    function fullInputGrid(uint256 e) internal view {
        bytes memory blob = C.values();
        uint256 step = full() ? 1 : 7;
        for (uint256 code; code < 1024; code += step) {
            uint256 mark = fmp();
            uint256[16] memory s;
            for (uint256 i; i < 16; ++i) s[i] = rnd(code + 7777, i);
            s[e] = gridElem(code);
            checkPair(s, blob, code % 97 == 0);
            restore(mark);
        }
    }

    function testFullInputGrid0() external view { fullInputGrid(0); }
    function testFullInputGrid8() external view { fullInputGrid(8); }
    function testFullInputGrid15() external view { fullInputGrid(15); }

    /// Synthetic blobs: every round constant 0xffffffff (max u32) and 0, states all p-1 / all 0.
    function testFullExtremeConstants() external view {
        for (uint256 b; b < 2; ++b) {
            bytes memory blob = new bytes(4 * 128);
            if (b == 0) for (uint256 i; i < blob.length; ++i) blob[i] = 0xff;
            for (uint256 v; v < 3; ++v) {
                uint256[16] memory s;
                for (uint256 i; i < 16; ++i) s[i] = v == 0 ? gridElem(1023) : v == 1 ? 0 : rnd(v, i);
                checkPair(s, blob, true);
            }
        }
    }

    // ---- boundary-constructed MDS inputs: choose the cubes, invert the S-box (x -> x^3 is a bijection of
    // F_p^5 since gcd(3, p^5 - 1) = 1) and, for round 2, the MDS.
    function pow(uint256 a, uint256 e) internal pure returns (uint256 r) {
        r = ONE;
        while (e != 0) {
            if (e & 1 != 0) r = EF.mul(r, a);
            a = EF.mul(a, a);
            e >>= 1;
        }
    }

    function cubeRoot(uint256 t) internal pure returns (uint256 x) {
        uint256 n = P * P * P * P * P - 1;
        x = pow(t, (2 * n + 1) / 3);
        require(refMul(refMul(x, x), x) == t, "CUBE_ROOT");
    }

    /// Inverse of the circulant MDS over F_p (Gauss-Jordan), row-major.
    function mdsInverse() internal view returns (uint256[16][16] memory inv) {
        uint256[16][16] memory m;
        for (uint256 i; i < 16; ++i) {
            for (uint256 j; j < 16; ++j) m[i][j] = MDS_ROW[(j + 16 - i) % 16];
            inv[i][i] = 1;
        }
        for (uint256 c; c < 16; ++c) {
            uint256 r = c;
            while (m[r][c] == 0) ++r;
            (m[r], m[c]) = (m[c], m[r]);
            (inv[r], inv[c]) = (inv[c], inv[r]);
            uint256 f = powBase(m[c][c], P - 2);
            for (uint256 j; j < 16; ++j) {
                m[c][j] = mulmod(m[c][j], f, P);
                inv[c][j] = mulmod(inv[c][j], f, P);
            }
            for (uint256 i; i < 16; ++i) {
                if (i == c || m[i][c] == 0) continue;
                uint256 g = m[i][c];
                for (uint256 j; j < 16; ++j) {
                    m[i][j] = addmod(m[i][j], P - mulmod(g, m[c][j], P), P);
                    inv[i][j] = addmod(inv[i][j], P - mulmod(g, inv[c][j], P), P);
                }
            }
        }
    }

    function powBase(uint256 a, uint256 e) internal pure returns (uint256 r) {
        r = 1;
        while (e != 0) {
            if (e & 1 != 0) r = mulmod(r, a, P);
            a = mulmod(a, a, P);
            e >>= 1;
        }
    }

    /// State whose round-`round` (0 or 1) S-box outputs of the pair at `offset` are exactly `cubes`.
    function preimage(uint256[16] memory cubes, bytes memory blob, uint256 offset, uint256 round, uint256[16][16] memory inv)
        internal
        view
        returns (uint256[16] memory s)
    {
        uint256[16] memory w; // the state entering `round`
        for (uint256 i; i < 16; ++i) {
            uint256 x = cubeRoot(cubes[i]);
            w[i] = setLane(x, 0, addmod(lane(x, 0), P - word4(blob, offset + 16 * round + i) % P, P));
        }
        if (round == 0) return w;
        // round 1: w = MDS(cubes of round 0) -> those cubes = MDS^-1 w, then invert round 0's S-box.
        uint256[16] memory c0;
        for (uint256 i; i < 16; ++i) {
            for (uint256 k; k < 5; ++k) {
                uint256 acc;
                for (uint256 j; j < 16; ++j) acc = addmod(acc, mulmod(inv[i][j], lane(w[j], k), P), P);
                c0[i] = setLane(c0[i], k, acc);
            }
        }
        s = preimage(c0, blob, offset, 0, inv);
        (uint256[16] memory mid,) = refFullRound(s, blob, offset);
        (, uint256[16] memory got) = refFullRound(mid, blob, offset + 16);
        eqState(got, cubes, "PREIMAGE_R1");
    }

    /// The cube vector of a boundary pattern: lanes p-1 everywhere, except lane k of elements j and j+8.
    function pattern(uint256 kind, uint256 j, uint256 k, uint256 a, uint256 b, uint256 seed)
        internal
        view
        returns (uint256[16] memory t)
    {
        for (uint256 i; i < 16; ++i) {
            if (kind == 0) t[i] = gridElem(1023); // all p-1: u = 2p-2, S maximal
            else if (kind == 1) t[i] = i < 8 ? gridElem(1023) : 0; // T_j = 1, T_(j+8) = 2p-1
            else if (kind == 2) t[i] = i < 8 ? 0 : gridElem(1023); // T_j = 2p-1
            else if (kind == 3) t[i] = 0;
            else if (kind == 4) t[i] = gridElem(uint256(keccak256(abi.encode(seed, i))) & 1023); // grid lanes
            else {
                t[i] = gridElem(1023);
                if (i == j) t[i] = setLane(t[i], k, a);
                if (i == j + 8) t[i] = setLane(t[i], k, b);
            }
        }
    }

    /// The four fixed extremes plus random {0,1,p-2,p-1} lane patterns as the MDS input of round 0 and of
    /// round 1 of every real offset.
    function testFullBoundaryPatterns() external view {
        bytes memory blob = C.values();
        uint256[16][16] memory inv = mdsInverse();
        uint256 n = full() ? 40 : 6;
        for (uint256 kind; kind < 5; ++kind) {
            for (uint256 rep; rep < (kind == 4 ? n : 1); ++rep) {
                uint256[16] memory t = pattern(kind, 0, 0, 0, 0, rep);
                for (uint256 o; o < 4; ++o) {
                    for (uint256 round; round < 2; ++round) {
                        uint256[16] memory s = preimage(t, blob, OFFSETS[o], round, inv);
                        uint256[16] memory a = copy(s);
                        uint256[16] memory b = copy(s);
                        NL.fullRoundPair(a, blob, OFFSETS[o]);
                        OL.fullRoundPair(b, blob, OFFSETS[o]);
                        eqState(a, b, "BOUNDARY_NEW_OLD");
                        eqState(a, refFullRoundPair(s, blob, OFFSETS[o]), "BOUNDARY_NEW_REF");
                    }
                }
            }
        }
    }

    /// Exhaustive {0,1,p-2,p-1}^2 on lane k of the pair (j, j+8) with every other cube lane p-1, as the
    /// round-0 MDS input (all j, k) and the round-1 MDS input (j = 0, 7).
    function boundaryPairs(uint256 k) internal view {
        bytes memory blob = C.values();
        uint256[16][16] memory inv = mdsInverse();
        for (uint256 j; j < 8; ++j) {
            for (uint256 ab; ab < 16; ++ab) {
                uint256[16] memory t = pattern(5, j, k, GRID[ab & 3], GRID[ab >> 2], 0);
                for (uint256 round; round < ((j == 0 || j == 7) ? 2 : 1); ++round) {
                    uint256 o = (j + ab + round) % 4;
                    uint256[16] memory s = preimage(t, blob, OFFSETS[o], round, inv);
                    uint256[16] memory a = copy(s);
                    uint256[16] memory b = copy(s);
                    NL.fullRoundPair(a, blob, OFFSETS[o]);
                    OL.fullRoundPair(b, blob, OFFSETS[o]);
                    eqState(a, b, "PAIRS_NEW_OLD");
                    eqState(a, refFullRoundPair(s, blob, OFFSETS[o]), "PAIRS_NEW_REF");
                }
            }
        }
    }

    function testBoundaryPairsLane0() external view { boundaryPairs(0); }
    function testBoundaryPairsLane1() external view { boundaryPairs(1); }
    function testBoundaryPairsLane2() external view { boundaryPairs(2); }
    function testBoundaryPairsLane3() external view { boundaryPairs(3); }
    function testBoundaryPairsLane4() external view { boundaryPairs(4); }

    // ------------------------------------------------------------------ partialRounds / matrix16
    function checkPartial(uint256[16] memory s, uint256[] memory flat, bytes memory blob, bool withRef) internal pure {
        uint256[16] memory a = copy(s);
        uint256[16] memory b = copy(s);
        uint256[20] memory ca =
            NL.partialRounds(a, flat, 58, blob, C.SPARSE_SCALAR_RC, C.SPARSE_FIRST_ROW, C.SPARSE_V);
        uint256[20] memory cb =
            OL.partialRounds(b, flat, 58, blob, C.SPARSE_SCALAR_RC, C.SPARSE_FIRST_ROW, C.SPARSE_V);
        eqState(a, b, "PARTIAL_STATE_NEW_OLD");
        for (uint256 r; r < 20; ++r) require(ca[r] == cb[r], "PARTIAL_CUBE_NEW_OLD");
        if (withRef) {
            uint256[] memory posts = new uint256[](20);
            for (uint256 r; r < 20; ++r) posts[r] = flat[58 + r];
            (uint256[20] memory cr, uint256[16] memory sr) = refPartial(s, posts, blob);
            eqState(a, sr, "PARTIAL_STATE_NEW_REF");
            for (uint256 r; r < 20; ++r) require(ca[r] == cr[r], "PARTIAL_CUBE_NEW_REF");
        }
    }

    function checkMatrix(uint256[16] memory s, bytes memory blob, bool withRef) internal pure {
        uint256[16] memory a;
        uint256[16] memory b;
        NL.matrix16(s, blob, C.SPARSE_M_I, a);
        OL.matrix16(s, blob, C.SPARSE_M_I, b);
        eqState(a, b, "MATRIX_NEW_OLD");
        if (withRef) eqState(a, refTransform(s, blob, C.SPARSE_M_I), "MATRIX_NEW_REF");
        // in place (input == output), as before
        uint256[16] memory c = copy(s);
        NL.matrix16(c, blob, C.SPARSE_M_I, c);
        eqState(a, c, "MATRIX_ALIAS");
    }

    function testPartialAndMatrixRandom() external view {
        bytes memory blob = C.values();
        uint256 n = full() ? 100_000 : 48;
        for (uint256 c; c < n; ++c) {
            uint256 mark = fmp();
            uint256[16] memory s;
            for (uint256 i; i < 16; ++i) s[i] = rnd(c + 1e9, i);
            uint256[] memory flat = new uint256[](110);
            for (uint256 i; i < 110; ++i) flat[i] = rnd(c + 2e9, i);
            checkPartial(s, flat, blob, c < 8);
            checkMatrix(s, blob, c < 8);
            restore(mark);
        }
    }

    /// Grid lanes on states and posts; real and all-0xffffffff constants (u32 maximum for every scalar).
    function testPartialAndMatrixExtremes() external view {
        for (uint256 bl; bl < 2; ++bl) {
            bytes memory blob = C.values();
            if (bl == 1) for (uint256 i; i < blob.length; ++i) blob[i] = 0xff;
            for (uint256 v; v < (full() ? 64 : 10); ++v) {
                uint256[16] memory s;
                uint256[] memory flat = new uint256[](110);
                for (uint256 i; i < 16; ++i) {
                    s[i] = v == 0 ? gridElem(1023) : v == 1 ? 0 : gridElem(uint256(keccak256(abi.encode(v, i))) & 1023);
                }
                for (uint256 i; i < 110; ++i) {
                    flat[i] = v == 0 ? gridElem(1023) : v == 1 ? 0 : gridElem(uint256(keccak256(abi.encode(v, i, 1))) & 1023);
                }
                checkPartial(s, flat, blob, v < 4);
                checkMatrix(s, blob, v < 4);
            }
        }
    }

    // ------------------------------------------------------------------ the AIR output vector
    function checkAir(uint256[] memory flat, uint256[] memory beta) internal pure {
        uint256[] memory a = NA.poseidonConstraints(flat, beta);
        uint256[] memory b = OA.poseidonConstraints(flat, beta);
        require(a.length == b.length && a.length == 96, "AIR_LEN");
        for (uint256 i; i < a.length; ++i) require(a[i] == b[i], "AIR_NEW_OLD");
    }

    function testAirVectorRandom() external view {
        uint256 n = full() ? 20_000 : 24;
        for (uint256 c; c < n; ++c) {
            uint256 mark = fmp();
            uint256[] memory flat = new uint256[](110);
            uint256[] memory beta = new uint256[](16);
            for (uint256 i; i < 110; ++i) flat[i] = rnd(c + 3e9, i);
            for (uint256 i; i < 16; ++i) beta[i] = rnd(c + 4e9, i);
            checkAir(flat, beta);
            restore(mark);
        }
    }

    function testAirVectorGrid() external view {
        for (uint256 c; c < (full() ? 2_000 : 24); ++c) {
            uint256 mark = fmp();
            uint256[] memory flat = new uint256[](110);
            uint256[] memory beta = new uint256[](16);
            for (uint256 i; i < 110; ++i) {
                flat[i] = c == 0 ? gridElem(1023) : c == 1 ? 0 : gridElem(uint256(keccak256(abi.encode(c, i))) & 1023);
            }
            for (uint256 i; i < 16; ++i) beta[i] = rnd(c + 5e9, i);
            checkAir(flat, beta);
            restore(mark);
        }
    }

    /// Consistent rows: the committed posts equal the recomputed states, so the Poseidon constraints are zero
    /// (also checks that the kernels compose to the reference permutation on a valid trace).
    function testAirVectorValidTrace() external view {
        bytes memory blob = C.values();
        for (uint256 c; c < (full() ? 200 : 4); ++c) {
            uint256[] memory flat = new uint256[](110);
            for (uint256 i; i < 110; ++i) flat[i] = rnd(c + 6e9, i);
            uint256[16] memory s;
            for (uint256 i; i < 16; ++i) s[i] = flat[10 + i];
            for (uint256 r; r < 2; ++r) {
                s = refFullRoundPair(s, blob, C.INITIAL + 32 * r);
                for (uint256 i; i < 16; ++i) flat[26 + 16 * r + i] = s[i];
            }
            for (uint256 i; i < 16; ++i) s[i] = setLane(s[i], 0, addmod(lane(s[i], 0), word4(blob, C.SPARSE_FIRST_RC + i), P));
            s = refTransform(s, blob, C.SPARSE_M_I);
            // the posts are the S-box outputs, i.e. the cubes themselves on a valid trace
            uint256[] memory posts;
            (posts, s) = refPartialValid(s, blob);
            for (uint256 r; r < 20; ++r) flat[58 + r] = posts[r];
            s = refFullRoundPair(s, blob, C.FINAL);
            for (uint256 i; i < 16; ++i) flat[78 + i] = s[i];
            uint256[] memory beta = new uint256[](16);
            for (uint256 i; i < 16; ++i) beta[i] = rnd(c + 7e9, i);
            checkAir(flat, beta);
            uint256[] memory out = NA.poseidonConstraints(flat, beta);
            // constraints 12..79: the 16 + 16 initial posts, the 20 partial cubes and the 16 final posts are zero
            for (uint256 i = 12; i < 80; ++i) require(out[i] == 0, "VALID_TRACE_NONZERO");
        }
    }

    /// refPartial on a valid trace: each post is the cube itself.
    function refPartialValid(uint256[16] memory s, bytes memory blob)
        internal
        pure
        returns (uint256[] memory posts, uint256[16] memory out)
    {
        posts = new uint256[](20);
        out = s;
        for (uint256 r; r < 20; ++r) {
            posts[r] = refMul(refMul(out[0], out[0]), out[0]);
            uint256 x = posts[r];
            if (r < 19) x = setLane(x, 0, (lane(x, 0) + word4(blob, C.SPARSE_SCALAR_RC + r)) % P);
            uint256 s0;
            for (uint256 k; k < 5; ++k) {
                uint256 acc = mulmod(word4(blob, C.SPARSE_FIRST_ROW + 16 * r), lane(x, k), P);
                for (uint256 i = 1; i < 16; ++i) {
                    acc = addmod(acc, mulmod(word4(blob, C.SPARSE_FIRST_ROW + 16 * r + i), lane(out[i], k), P), P);
                }
                s0 = setLane(s0, k, acc);
            }
            for (uint256 i = 1; i < 16; ++i) {
                uint256 t;
                for (uint256 k; k < 5; ++k) {
                    t = setLane(t, k, addmod(lane(out[i], k), mulmod(lane(x, k), word4(blob, C.SPARSE_V + 16 * r + i - 1), P), P));
                }
                out[i] = t;
            }
            out[0] = s0;
        }
    }

    // ------------------------------------------------------------------ nextAndEq
    function checkNext(uint256[] memory x, uint256[] memory y, uint256 offset, bool withRef) internal pure {
        (uint256 a, uint256 ea) = NP.nextAndEq(x, y, offset);
        (uint256 b, uint256 eb) = OP.nextAndEq(x, y, offset);
        require(a == b && ea == eb, "NEXT_NEW_OLD");
        if (withRef) {
            (uint256 r, uint256 er) = refNextAndEq(x, y, offset);
            require(a == r && ea == er, "NEXT_NEW_REF");
        }
    }

    /// Exhaustive over coordinates whose lanes are all equal to one grid value: every (x_i, y_i) in G^2 for
    /// n <= 3 (16^3 cases at n = 3), plus mixed-lane grid elements.
    function testNextGridExhaustive() external pure {
        uint256[4] memory g = [uint256(0), 1, P - 2, P - 1];
        for (uint256 n; n <= 3; ++n) {
            uint256 total = uint256(1) << (4 * n);
            for (uint256 code; code < total; ++code) {
                uint256[] memory x = new uint256[](n);
                uint256[] memory y = new uint256[](n + 1);
                y[0] = 12345 << 224; // offset 1 prefix
                for (uint256 i; i < n; ++i) {
                    uint256 cx = g[(code >> (4 * i)) & 3];
                    uint256 cy = g[(code >> (4 * i + 2)) & 3];
                    for (uint256 k; k < 5; ++k) {
                        x[i] |= cx << (224 - 32 * k);
                        y[i + 1] |= cy << (224 - 32 * k);
                    }
                }
                checkNext(x, y, 1, true);
            }
        }
    }

    function testNextGridMixedLanes() external view {
        for (uint256 c; c < (full() ? 20_000 : 400); ++c) {
            uint256 mark = fmp();
            uint256 n = c % 9;
            uint256[] memory x = new uint256[](n);
            uint256[] memory y = new uint256[](n);
            for (uint256 i; i < n; ++i) {
                x[i] = gridElem(uint256(keccak256(abi.encode(c, i, 0))) & 1023);
                y[i] = gridElem(uint256(keccak256(abi.encode(c, i, 1))) & 1023);
            }
            checkNext(x, y, 0, n <= 6);
            restore(mark);
        }
    }

    /// Random canonical: at full scale 62,500 x 16 coordinates = 1e6 coordinate steps (plus lengths 0..25).
    function testNextRandom() external view {
        uint256 n = full() ? 62_500 : 200;
        for (uint256 c; c < n; ++c) {
            uint256 mark = fmp();
            uint256 len = c < 26 ? c : 16;
            uint256 offset = c % 3;
            uint256[] memory x = new uint256[](len);
            uint256[] memory y = new uint256[](len + offset);
            for (uint256 i; i < len; ++i) x[i] = rnd(c + 8e9, i);
            for (uint256 i; i < len + offset; ++i) y[i] = rnd(c + 9e9, i);
            checkNext(x, y, offset, c < 40);
            restore(mark);
        }
    }

    /// Shape errors revert identically.
    function testNextShapes() external {
        uint256[] memory x = new uint256[](3);
        uint256[] memory y = new uint256[](3);
        for (uint256 off; off < 3; ++off) {
            (bool okA, bytes memory ra) = address(this).call(abi.encodeCall(this.nextNew, (x, y, off + 1)));
            (bool okB, bytes memory rb) = address(this).call(abi.encodeCall(this.nextOld, (x, y, off + 1)));
            require(!okA && !okB && keccak256(ra) == keccak256(rb), "NEXT_SHAPE");
        }
    }

    function nextNew(uint256[] memory x, uint256[] memory y, uint256 off) external pure returns (uint256, uint256) {
        return NP.nextAndEq(x, y, off);
    }

    function nextOld(uint256[] memory x, uint256[] memory y, uint256 off) external pure returns (uint256, uint256) {
        return OP.nextAndEq(x, y, off);
    }
}
