// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// Independent audit of commit 5da1624 (fullRoundPair CRT MDS, _transform / partialRounds addressing, nextAndEq).
// Oracles: NEW = src; OLD = test/r4poseidon/orig (verified byte-identical to HEAD~1); PY = gas/r4audit/gen.py
// (independent python reference, vectors in R4AuditSweep/R4AuditStruct); REF = the textbook definitions below
// (dense mulmod circulant; next/eq as sums over the boolean hypercube). Scale: R4A_FULL=1 for the large runs.
// The PY vector tests need R4A_VEC=1 and --ffi (they read sweep.hex / struct.hex with cat); otherwise they
// log a skip, so the gate (no ffi) still passes. gas/r4audit/run.sh runs them.
import { Test } from "forge-std/Test.sol";
import { LeanVmAirLinear as NL } from "../../src/leanvm/LeanVmAirLinear.sol";
import { LeanVmAirLinear as OL } from "../r4poseidon/orig/leanvm/LeanVmAirLinear.sol";
import { LeanVmAir as NA } from "../../src/leanvm/LeanVmAir.sol";
import { LeanVmAir as OA } from "../r4poseidon/orig/leanvm/LeanVmAir.sol";
import { LeanVmPolynomial as NP } from "../../src/leanvm/LeanVmPolynomial.sol";
import { LeanVmPolynomial as OP } from "../r4poseidon/orig/leanvm/LeanVmPolynomial.sol";
import { LeanVmPoseidonAirConstants as C } from "../../src/leanvm/LeanVmPoseidonAirConstants.sol";

uint256 constant P = 2_130_706_433;
uint256 constant ONE = uint256(1) << 224;

/// External entry points so that success and revert data of NEW and OLD can be compared. Every call first fills
/// 8 KiB past the free memory pointer with a poison pattern (stale scratch), and copies byte blobs into a larger
/// allocation whose tail past the declared length is poison too.
contract R4AuditHarness {
    bytes32 constant POISON = 0xdeadbeefcafebabe8badf00d0123456789abcdeffedcba9876543210f00dfeed;

    function poison() internal pure {
        assembly {
            let m := mload(0x40)
            for { let i := 0 } lt(i, 8192) { i := add(i, 32) } { mstore(add(m, i), POISON) }
        }
    }

    function poisonedCopy(bytes memory b) internal pure returns (bytes memory c) {
        c = new bytes(b.length + 96);
        for (uint256 i; i < b.length; ++i) c[i] = b[i];
        assembly {
            let tail := add(add(c, 32), mload(b))
            mstore(tail, POISON) mstore(add(tail, 32), POISON) mstore(add(tail, 64), POISON)
            mstore(c, mload(b))
        }
    }

    function matrix(bool isNew, bytes memory blob, uint256 offset, uint256[16] memory input)
        external pure returns (uint256[16] memory out)
    {
        bytes memory c = poisonedCopy(blob);
        poison();
        if (isNew) NL.matrix16(input, c, offset, out);
        else OL.matrix16(input, c, offset, out);
    }

    function fullPair(bool isNew, bytes memory blob, uint256 offset, uint256[16] memory s)
        external pure returns (uint256[16] memory)
    {
        bytes memory c = poisonedCopy(blob);
        poison();
        if (isNew) NL.fullRoundPair(s, c, offset);
        else OL.fullRoundPair(s, c, offset);
        return s;
    }

    function partialR(
        bool isNew,
        uint256[16] memory s,
        uint256[] memory flat,
        uint256 postsStart,
        bytes memory blob,
        uint256[3] memory at
    ) external pure returns (uint256[20] memory cubes, uint256[16] memory) {
        bytes memory c = poisonedCopy(blob);
        // poison the word after flat's last element as well
        uint256[] memory f = new uint256[](flat.length + 2);
        for (uint256 i; i < flat.length; ++i) f[i] = flat[i];
        f[flat.length] = uint256(POISON);
        f[flat.length + 1] = uint256(POISON);
        assembly { mstore(f, mload(flat)) }
        poison();
        cubes = isNew
            ? NL.partialRounds(s, f, postsStart, c, at[0], at[1], at[2])
            : OL.partialRounds(s, f, postsStart, c, at[0], at[1], at[2]);
        return (cubes, s);
    }

    function next(bool isNew, uint256[] memory x, uint256[] memory y, uint256 offset)
        external pure returns (uint256, uint256)
    {
        poison();
        return isNew ? NP.nextAndEq(x, y, offset) : OP.nextAndEq(x, y, offset);
    }

    function air(bool isNew, uint256[] memory flat, uint256[] memory beta) external pure returns (uint256[] memory) {
        poison();
        return isNew ? NA.poseidonConstraints(flat, beta) : OA.poseidonConstraints(flat, beta);
    }
}

contract R4AuditTest is Test {
    R4AuditHarness h;

    function setUp() external { h = new R4AuditHarness(); }

    // ------------------------------------------------------------------ reference arithmetic (mulmod)
    function ln(uint256 a, uint256 k) internal pure returns (uint256) { return (a >> (224 - 32 * k)) & 0xffffffff; }

    function mk(uint256[5] memory c) internal pure returns (uint256 o) {
        for (uint256 k; k < 5; ++k) o |= (c[k] % P) << (224 - 32 * k);
    }

    /// F_p[X]/(X^5 + X^2 - 1): X^5 = 1 - X^2, X^6 = X - X^3, X^7 = X^2 - X^4, X^8 = X^3 - X^5 = X^3 - 1 + X^2.
    function rmul(uint256 a, uint256 b) internal pure returns (uint256) {
        uint256[9] memory c;
        for (uint256 i; i < 5; ++i) for (uint256 j; j < 5; ++j) c[i + j] = addmod(c[i + j], mulmod(ln(a, i), ln(b, j), P), P);
        uint256[5] memory r;
        r[0] = addmod(c[0], addmod(c[5], P - c[8], P), P);
        r[1] = addmod(c[1], c[6], P);
        r[2] = addmod(addmod(c[2], P - c[5], P), addmod(c[7], c[8], P), P);
        r[3] = addmod(addmod(c[3], P - c[6], P), c[8], P);
        r[4] = addmod(c[4], P - c[7], P);
        return mk(r);
    }

    function radd(uint256 a, uint256 b) internal pure returns (uint256 o) {
        for (uint256 k; k < 5; ++k) o |= addmod(ln(a, k), ln(b, k), P) << (224 - 32 * k);
    }

    function rsub(uint256 a, uint256 b) internal pure returns (uint256 o) {
        for (uint256 k; k < 5; ++k) o |= addmod(ln(a, k), P - ln(b, k), P) << (224 - 32 * k);
    }

    uint256[16] ROW = [uint256(1), 1, 51, 1, 11, 17, 2, 1, 101, 63, 15, 2, 67, 22, 13, 3];

    function refPair(uint256[16] memory s, bytes memory blob, uint256 off) internal view returns (uint256[16] memory) {
        for (uint256 r; r < 2; ++r) {
            uint256[16] memory x;
            for (uint256 i; i < 16; ++i) {
                uint256 rc = uint256(uint32(bytes4(abi.encodePacked(blob[4 * (off + 16 * r + i)], blob[4 * (off + 16 * r + i) + 1], blob[4 * (off + 16 * r + i) + 2], blob[4 * (off + 16 * r + i) + 3]))));
                uint256 v = (s[i] & ~(uint256(0xffffffff) << 224)) | (((ln(s[i], 0) + rc) % P) << 224);
                x[i] = rmul(rmul(v, v), v);
            }
            for (uint256 i; i < 16; ++i) {
                uint256 o;
                for (uint256 k; k < 5; ++k) {
                    uint256 acc;
                    for (uint256 j; j < 16; ++j) acc = addmod(acc, mulmod(ROW[j], ln(x[(i + j) % 16], k), P), P);
                    o |= acc << (224 - 32 * k);
                }
                s[i] = o;
            }
        }
        return s;
    }

    function full() internal view returns (bool) { return vm.envOr("R4A_FULL", uint256(0)) == 1; }

    function rndE(uint256 seed, uint256 i) internal pure returns (uint256 o) {
        uint256 hh = uint256(keccak256(abi.encode(seed, i)));
        for (uint256 k; k < 5; ++k) o |= (((hh >> (48 * k)) & 0xffffffffffff) % P) << (224 - 32 * k);
    }

    function fmp() internal pure returns (uint256 m) { assembly { m := mload(0x40) } }
    function restore(uint256 m) internal pure { assembly { mstore(0x40, m) } }

    function word(bytes memory d, uint256 i) internal pure returns (uint256 v) {
        assembly { v := mload(add(add(d, 32), shl(5, i))) }
    }

    // ------------------------------------------------------------------ A1: PY vectors (column recovery + bounds)
    function runVectors(string memory file) internal {
        if (vm.envOr("R4A_VEC", uint256(0)) != 1) { emit log("skipped: set R4A_VEC=1 and --ffi"); return; }
        string[] memory cmd = new string[](2);
        cmd[0] = "cat";
        cmd[1] = string.concat("test/r4audit/", file);
        bytes memory d = vm.ffi(cmd);
        require(d.length % 576 == 0 && d.length != 0, "VEC_LEN");
        uint256 count = d.length / 576;
        bytes memory blob = C.values();
        for (uint256 c; c < count; ++c) {
            uint256 mark = fmp();
            uint256 off = word(d, 18 * c);
            uint256[16] memory a;
            uint256[16] memory b;
            uint256[16] memory s0;
            for (uint256 i; i < 16; ++i) { a[i] = word(d, 18 * c + 1 + i); b[i] = a[i]; s0[i] = a[i]; }
            NL.fullRoundPair(a, blob, off);
            OL.fullRoundPair(b, blob, off);
            bytes32 want = bytes32(word(d, 18 * c + 17));
            if (sha256(abi.encodePacked(a)) != want) revert(string.concat("A1_NEW_PY case ", vm.toString(c)));
            if (sha256(abi.encodePacked(b)) != want) revert(string.concat("A1_OLD_PY case ", vm.toString(c)));
            if (c % 8 == 0) {
                uint256[16] memory r = refPair(s0, blob, off);
                if (sha256(abi.encodePacked(r)) != want) revert("A1_REF_PY");
            }
            restore(mark);
        }
        emit log_named_uint("vector cases", count);
    }

    function testA1SweepColumns() external { runVectors("sweep.hex"); }
    function testA1Structured() external { runVectors("struct.hex"); }

    /// NEW == OLD on canonical random states (4 offsets per state); NEW == REF on every 4096th.
    function fullRandom(uint256 shard) internal view {
        bytes memory blob = C.values();
        uint256[4] memory offs = [C.INITIAL, C.INITIAL + 32, C.FINAL, C.FINAL + 32];
        uint256 n = full() ? 125_000 : 8;
        for (uint256 c = shard << 40; c < (shard << 40) + n; ++c) {
            uint256 mark = fmp();
            uint256[16] memory s;
            for (uint256 i; i < 16; ++i) s[i] = rndE(c, i);
            uint256 o = offs[c & 3];
            uint256[16] memory a = s;
            uint256[16] memory b;
            for (uint256 i; i < 16; ++i) b[i] = s[i];
            uint256[16] memory s0;
            for (uint256 i; i < 16; ++i) s0[i] = s[i];
            NL.fullRoundPair(a, blob, o);
            OL.fullRoundPair(b, blob, o);
            for (uint256 i; i < 16; ++i) require(a[i] == b[i], "A1_RANDOM_NEW_OLD");
            if (c & 4095 == 0) {
                uint256[16] memory r = refPair(s0, blob, o);
                for (uint256 i; i < 16; ++i) require(a[i] == r[i], "A1_RANDOM_NEW_REF");
            }
            restore(mark);
        }
    }

    function testA1Random0() external view { fullRandom(0); }
    function testA1Random1() external view { fullRandom(1); }
    function testA1Random2() external view { fullRandom(2); }
    function testA1Random3() external view { fullRandom(3); }
    function testA1Random4() external view { fullRandom(4); }
    function testA1Random5() external view { fullRandom(5); }
    function testA1Random6() external view { fullRandom(6); }
    function testA1Random7() external view { fullRandom(7); }
    function testA1Random8() external view { fullRandom(8); }
    function testA1Random9() external view { fullRandom(9); }
    function testA1Random10() external view { fullRandom(10); }
    function testA1Random11() external view { fullRandom(11); }
    function testA1Random12() external view { fullRandom(12); }
    function testA1Random13() external view { fullRandom(13); }
    function testA1Random14() external view { fullRandom(14); }
    function testA1Random15() external view { fullRandom(15); }

    /// Non-canonical states (any 32-bit lanes, any low 96 bits): NEW == OLD, since cubeE always emits lanes < p.
    function testA1NonCanonicalStates() external view {
        bytes memory blob = C.values();
        uint256 n = full() ? 20_000 : 64;
        for (uint256 c; c < n; ++c) {
            uint256 mark = fmp();
            uint256[16] memory a;
            uint256[16] memory b;
            for (uint256 i; i < 16; ++i) {
                uint256 v = uint256(keccak256(abi.encode("nc", c, i)));
                if (c % 3 == 0) v |= 0xffffffff00000000000000000000000000000000000000000000000000000000 >> (32 * (c % 5));
                if (c % 7 == 0) v = type(uint256).max;
                a[i] = v; b[i] = v;
            }
            NL.fullRoundPair(a, blob, (c & 1) * 64);
            OL.fullRoundPair(b, blob, (c & 1) * 64);
            for (uint256 i; i < 16; ++i) require(a[i] == b[i], "A1_NONCANON_NEW_OLD");
            restore(mark);
        }
    }

    /// Synthetic blobs (rc = 0, 0xffffffff, random u32) with poisoned memory, success/revert data NEW == OLD,
    /// blob lengths around offset + 32 words.
    function testA1BlobLengthsPoisoned() external view {
        for (uint256 off; off < 4; ++off) {
            for (uint256 words = off + 30; words <= off + 34; ++words) {
                for (uint256 kind; kind < 3; ++kind) {
                    bytes memory blob = new bytes(4 * words);
                    for (uint256 i; i < blob.length; ++i) {
                        blob[i] = kind == 0 ? bytes1(0) : kind == 1 ? bytes1(0xff) : bytes1(uint8(uint256(keccak256(abi.encode(i, words)))));
                    }
                    uint256[16] memory s;
                    for (uint256 i; i < 16; ++i) s[i] = rndE(words * 7 + kind, i);
                    same(abi.encodeCall(h.fullPair, (true, blob, off, s)), abi.encodeCall(h.fullPair, (false, blob, off, s)), "A1_BLOB");
                }
            }
        }
    }

    function same(bytes memory callNew, bytes memory callOld, string memory what) internal view {
        (bool okN, bytes memory rN) = address(h).staticcall(callNew);
        (bool okO, bytes memory rO) = address(h).staticcall(callOld);
        if (okN != okO || keccak256(rN) != keccak256(rO)) revert(what);
    }

    // ------------------------------------------------------------------ A2-A4: matrix16 / partialRounds
    function testA2MatrixLengthsPoisoned() external view {
        uint256[6] memory offsets = [uint256(0), 1, 3, C.SPARSE_M_I, 500, 1000];
        for (uint256 o; o < 6; ++o) {
            for (uint256 words = offsets[o] + 254; words <= offsets[o] + 258; ++words) {
                bytes memory blob = new bytes(4 * words);
                for (uint256 i; i < blob.length; ++i) blob[i] = bytes1(uint8(uint256(keccak256(abi.encode("m", i, o)))));
                uint256[16] memory s;
                for (uint256 i; i < 16; ++i) s[i] = rndE(o * 1000 + words, i);
                same(abi.encodeCall(h.matrix, (true, blob, offsets[o], s)), abi.encodeCall(h.matrix, (false, blob, offsets[o], s)), "A2_MATRIX");
            }
        }
        // offset beyond the blob, and a huge offset
        bytes memory b2 = C.values();
        uint256[16] memory z;
        same(abi.encodeCall(h.matrix, (true, b2, b2.length / 4 + 1, z)), abi.encodeCall(h.matrix, (false, b2, b2.length / 4 + 1, z)), "A2_OFF");
        same(abi.encodeCall(h.matrix, (true, b2, type(uint256).max, z)), abi.encodeCall(h.matrix, (false, b2, type(uint256).max, z)), "A2_HUGE");
    }

    /// matrix16 with scalars = unit/extreme rows vs dense mulmod (element-wise), real and max-u32 blobs.
    function testA2MatrixExtremes() external pure {
        for (uint256 kind; kind < 4; ++kind) {
            bytes memory blob = new bytes(1024);
            for (uint256 i; i < 256; ++i) {
                uint256 v = kind == 0 ? 0xffffffff : kind == 1 ? (i % 17 == 0 ? 1 : 0) : kind == 2 ? P - 1 : uint256(keccak256(abi.encode(i))) & 0xffffffff;
                blob[4 * i] = bytes1(uint8(v >> 24)); blob[4 * i + 1] = bytes1(uint8(v >> 16));
                blob[4 * i + 2] = bytes1(uint8(v >> 8)); blob[4 * i + 3] = bytes1(uint8(v));
            }
            uint256[16] memory s;
            for (uint256 i; i < 16; ++i) s[i] = kind == 3 ? rndE(i, 99) : mk([P - 1, P - 1, P - 1, P - 1, P - 1]);
            uint256[16] memory a;
            uint256[16] memory b;
            NL.matrix16(s, blob, 0, a);
            OL.matrix16(s, blob, 0, b);
            for (uint256 i; i < 16; ++i) {
                require(a[i] == b[i], "A2_EXT_NEW_OLD");
                uint256 o;
                for (uint256 k; k < 5; ++k) {
                    uint256 acc;
                    for (uint256 j; j < 16; ++j) {
                        uint256 sc = uint256(uint32(bytes4(abi.encodePacked(blob[64 * i + 4 * j], blob[64 * i + 4 * j + 1], blob[64 * i + 4 * j + 2], blob[64 * i + 4 * j + 3]))));
                        acc = addmod(acc, mulmod(sc, ln(s[j], k), P), P);
                    }
                    o |= acc << (224 - 32 * k);
                }
                require(a[i] == o, "A2_EXT_NEW_REF");
            }
        }
    }

    /// partialRounds: flat lengths postsStart + 20 +- 2, constant-table lengths at each of the three bounds +- 2,
    /// poisoned memory; NEW == OLD on success flag, revert data, every per-round cube and the final state.
    function testA3PartialLengthsPoisoned() external view {
        bytes memory real = C.values();
        uint256 words = real.length / 4;
        uint256[16] memory s;
        for (uint256 i; i < 16; ++i) s[i] = rndE(5, i);
        for (uint256 fl = 76; fl <= 80; ++fl) {
            uint256[] memory flat = new uint256[](fl);
            for (uint256 i; i < fl; ++i) flat[i] = rndE(fl, i);
            uint256[3] memory at = [C.SPARSE_SCALAR_RC, C.SPARSE_FIRST_ROW, C.SPARSE_V];
            same(abi.encodeCall(h.partialR, (true, s, flat, 58, real, at)), abi.encodeCall(h.partialR, (false, s, flat, 58, real, at)), "A3_FLAT");
            // shifted index bases so each bound is hit at the end of the real blob
            for (uint256 d; d < 5; ++d) {
                uint256[3][3] memory alts = [
                    [words - 19 - 2 + d, C.SPARSE_FIRST_ROW, C.SPARSE_V],
                    [C.SPARSE_SCALAR_RC, words - 320 - 2 + d, C.SPARSE_V],
                    [C.SPARSE_SCALAR_RC, C.SPARSE_FIRST_ROW, words - 319 - 2 + d]
                ];
                for (uint256 q; q < 3; ++q) {
                    same(abi.encodeCall(h.partialR, (true, s, flat, 58, real, alts[q])), abi.encodeCall(h.partialR, (false, s, flat, 58, real, alts[q])), "A3_BOUND");
                }
            }
            // sparseV = 0 and firstRow = 0 (the vrow - 4 pre-offset at its smallest)
            uint256[3] memory zero = [uint256(0), 0, 0];
            same(abi.encodeCall(h.partialR, (true, s, flat, 58, real, zero)), abi.encodeCall(h.partialR, (false, s, flat, 58, real, zero)), "A3_ZERO");
            // postsStart shifted to the end of flat
            for (uint256 ps = fl > 22 ? fl - 22 : 0; ps <= fl - 18; ++ps) {
                same(abi.encodeCall(h.partialR, (true, s, flat, ps, real, at)), abi.encodeCall(h.partialR, (false, s, flat, ps, real, at)), "A3_POSTS");
            }
        }
    }

    // ------------------------------------------------------------------ C: AIR vector, flat lengths, poisoned
    function testC_AirVector() external view {
        uint256 n = full() ? 3000 : 24;
        for (uint256 c; c < n; ++c) {
            uint256 len = c < 60 ? 50 + c : 110;
            uint256[] memory flat = new uint256[](len);
            uint256[] memory beta = new uint256[](16);
            for (uint256 i; i < len; ++i) {
                flat[i] = c % 5 == 1 ? mk([P - 1, P - 1, P - 1, P - 1, P - 1]) : c % 5 == 2 ? (i & 1) * ONE : rndE(c * 1000, i);
                if (c % 11 == 3) flat[i] = uint256(keccak256(abi.encode(c, i))); // non-canonical
            }
            for (uint256 i; i < 16; ++i) beta[i] = rndE(c, 77 + i);
            same(abi.encodeCall(h.air, (true, flat, beta)), abi.encodeCall(h.air, (false, flat, beta)), "C_AIR");
        }
    }

    // ------------------------------------------------------------------ B: nextAndEq
    /// Textbook: eq(X, a) = prod_i (a_i ? X_i : 1 - X_i); next(x, y) = sum over (a, b) in {0,1}^n with
    /// int(b) = int(a) + 1 (coordinate 0 most significant) or a = b = 1...1 of eq(x, a) eq(y, b);
    /// equality = sum_a eq(x, a) eq(y, a).
    function eqTable(uint256[] memory x, uint256 off) internal pure returns (uint256[] memory t) {
        uint256 n = x.length - off;
        t = new uint256[](1 << n);
        for (uint256 a; a < (1 << n); ++a) {
            uint256 v = ONE;
            for (uint256 i; i < n; ++i) {
                uint256 xi = x[off + i];
                v = rmul(v, ((a >> (n - 1 - i)) & 1) == 1 ? xi : rsub(ONE, xi));
            }
            t[a] = v;
        }
    }

    function refHypercube(uint256[] memory x, uint256[] memory y, uint256 off) internal pure returns (uint256 nx, uint256 eq) {
        uint256 n = x.length;
        uint256[] memory tx = eqTable(x, 0);
        uint256[] memory ty = eqTable(y, off);
        for (uint256 a; a < (1 << n); ++a) {
            eq = radd(eq, rmul(tx[a], ty[a]));
            if (a + 1 < (1 << n)) nx = radd(nx, rmul(tx[a], ty[a + 1]));
        }
        nx = radd(nx, rmul(tx[(1 << n) - 1], ty[(1 << n) - 1]));
    }

    function checkNext(uint256[] memory x, uint256[] memory y, uint256 off, bool ref) internal pure {
        (uint256 a, uint256 ae) = NP.nextAndEq(x, y, off);
        (uint256 b, uint256 be) = OP.nextAndEq(x, y, off);
        require(a == b && ae == be, "B_NEW_OLD");
        if (ref) {
            (uint256 r, uint256 re) = refHypercube(x, y, off);
            require(a == r, "B_NEXT_REF");
            require(ae == re, "B_EQ_REF");
        }
    }

    /// Exhaustive {0, 1, p-1 (all lanes)} grids for n <= 4 (offset 0), n <= 2 with offsets 1 and 2.
    function testB_GridExhaustive() external pure {
        uint256[3] memory V = [uint256(0), ONE, mk([P - 1, P - 1, P - 1, P - 1, P - 1])];
        for (uint256 n; n <= 4; ++n) {
            uint256 total = 9 ** n;
            for (uint256 code; code < total; ++code) {
                uint256 mark = fmp();
                for (uint256 off; off <= (n <= 2 ? 2 : 0); ++off) {
                    uint256[] memory x = new uint256[](n);
                    uint256[] memory y = new uint256[](n + off);
                    for (uint256 i; i < off; ++i) y[i] = rndE(code, 900 + i);
                    uint256 c = code;
                    for (uint256 i; i < n; ++i) {
                        x[i] = V[c % 3]; c /= 3;
                        y[off + i] = V[c % 3]; c /= 3;
                    }
                    checkNext(x, y, off, true);
                }
                restore(mark);
            }
        }
    }

    /// Mixed-lane values (single-lane p-1, lane patterns, 2, random) for n <= 2, all pairs.
    function testB_GridMixedLanes() external pure {
        uint256[8] memory V = [
            uint256(0), ONE, mk([P - 1, 0, 0, 0, 0]), mk([uint256(0), 0, 0, 0, P - 1]), mk([uint256(1), P - 1, 0, 1, P - 1]),
            mk([uint256(2), 0, 0, 0, 0]), mk([P - 1, P - 1, P - 1, P - 1, P - 1]), mk([(P + 1) / 2, 3, P - 2, 1, 0])
        ];
        for (uint256 n = 1; n <= 2; ++n) {
            uint256 total = 64 ** n;
            for (uint256 code; code < total; ++code) {
                uint256 mark = fmp();
                uint256[] memory x = new uint256[](n);
                uint256[] memory y = new uint256[](n);
                uint256 c = code;
                for (uint256 i; i < n; ++i) { x[i] = V[c % 8]; c /= 8; y[i] = V[c % 8]; c /= 8; }
                checkNext(x, y, 0, true);
                restore(mark);
            }
        }
    }

    /// Random n up to 40 with random prefixes: NEW == OLD always; NEW == hypercube REF for n <= 8.
    function testB_Random() external pure {
        uint256 cases = 4000;
        for (uint256 c; c < cases; ++c) {
            uint256 mark = fmp();
            uint256 n = c % 41;
            uint256 off = (c / 41) % 4;
            uint256[] memory x = new uint256[](n);
            uint256[] memory y = new uint256[](n + off);
            for (uint256 i; i < n; ++i) x[i] = rndE(c, i);
            for (uint256 i; i < n + off; ++i) y[i] = rndE(c, 1000 + i);
            checkNext(x, y, off, n <= 8 && c % 4 == 0);
            restore(mark);
        }
    }

    /// Malformed shapes: success flag and revert data NEW == OLD.
    function testB_Shapes() external view {
        uint256[9] memory offs = [uint256(0), 1, 2, 3, 4, 5, 6, 1 << 255, type(uint256).max];
        for (uint256 xl; xl <= 3; ++xl) {
            for (uint256 yl; yl <= 5; ++yl) {
                for (uint256 o; o < 9; ++o) {
                    uint256[] memory x = new uint256[](xl);
                    uint256[] memory y = new uint256[](yl);
                    for (uint256 i; i < xl; ++i) x[i] = rndE(xl, i);
                    for (uint256 i; i < yl; ++i) y[i] = rndE(yl, 50 + i);
                    same(abi.encodeCall(h.next, (true, x, y, offs[o])), abi.encodeCall(h.next, (false, x, y, offs[o])), "B_SHAPE");
                }
            }
        }
    }

    /// Map (not assert) NEW vs OLD on non-canonical points: these inputs are unreachable (points are sampled,
    /// see report), so divergence here is informational only.
    function testB_MapNonCanonical() external {
        uint256 diverge;
        for (uint256 c; c < 400; ++c) {
            uint256 n = 1 + c % 4;
            uint256[] memory x = new uint256[](n);
            uint256[] memory y = new uint256[](n);
            for (uint256 i; i < n; ++i) {
                x[i] = uint256(keccak256(abi.encode("x", c, i))) | (c % 2 == 0 ? 0 : (uint256(0xffffffff) << 224));
                y[i] = rndE(c, i);
            }
            (bool okN, bytes memory rN) = address(h).staticcall(abi.encodeCall(h.next, (true, x, y, 0)));
            (bool okO, bytes memory rO) = address(h).staticcall(abi.encodeCall(h.next, (false, x, y, 0)));
            if (okN != okO || keccak256(rN) != keccak256(rO)) ++diverge;
        }
        emit log_named_uint("nextAndEq non-canonical divergences / 400", diverge);
    }
}
