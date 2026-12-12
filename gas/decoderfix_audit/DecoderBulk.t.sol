// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test } from "forge-std/Test.sol";
import { CanonAbi } from "./R3SeedTriage.t.sol";

/// Structure-aware differential fuzz of LeanVmConstraints.evaluate on DEPLOY bytecode.
/// Copied into verifier/test/decoderfix_bulk/ by gas/decoderfix_audit/run.sh (not part of the suite).
/// Env: CODE_<NAME> runtime hex (gas/decoderfix_audit/build), SEED_<i> real evaluate calldata
/// captured from verify() (gas/decoderfix_audit/seeds), BULK_N cases per test.
///   oracle: REF = upstream ABI-decoding wrapper on the SAME Grouped library as FIX -> must be equal
///           in success, returndata AND revert data. BASE (upstream e03a000) compared on success and
///           return word; a FIX/BASE difference with FIX == REF is outside the decoder.
///   faults: PARENT (the original defect), F2..F6 must each differ from REF on some case.
contract DecoderBulk is Test {
    uint256 internal constant NV = 8; // variants after FIX, REF, BASE
    address[] internal code;
    string[] internal names;
    bytes[] internal seeds;
    CanonAbi internal probe;

    struct Shape {
        uint256[17] offPos; // absolute byte positions (in data, incl. selector) of every offset word
        uint256[17] offBase; // base each offset is relative to
        uint256[] targets; // structural positions
    }

    function setUp() external {
        string[11] memory n = ["FIX", "REF", "BASE", "PARENT", "F2", "F3", "F4", "F5", "F6", "FIX_DBG", "BASE_DBG"];
        for (uint256 i; i < n.length; ++i) {
            address a = address(uint160(uint256(keccak256(bytes(n[i])))));
            vm.etch(a, vm.envBytes(string.concat("CODE_", n[i])));
            code.push(a);
            names.push(n[i]);
        }
        probe = new CanonAbi();
        for (uint256 i; i < 8; ++i) seeds.push(vm.envBytes(string.concat("SEED_", vm.toString(i))));
    }

    function word(bytes memory d, uint256 pos) internal pure returns (uint256 v) {
        if (pos > d.length || d.length - pos < 32) return 0;
        assembly ("memory-safe") { v := mload(add(add(d, 32), pos)) }
    }

    function setWord(bytes memory d, uint256 pos, uint256 v) internal pure {
        if (pos > d.length || d.length - pos < 32) return;
        assembly ("memory-safe") { mstore(add(add(d, 32), pos), v) }
    }

    function shape(bytes memory d) internal pure returns (Shape memory s) {
        unchecked {
        uint256 k;
        uint256 cl = 4 + word(d, 4 + 0x2c0);
        uint256 ch = 4 + word(d, 4 + 0x2e0);
        uint256 pt = 4 + word(d, 4 + 0x300);
        (s.offPos[0], s.offBase[0]) = (4 + 0x2c0, 4);
        (s.offPos[1], s.offBase[1]) = (4 + 0x2e0, 4);
        (s.offPos[2], s.offBase[2]) = (4 + 0x300, 4);
        k = 3;
        uint256[] memory t = new uint256[](64);
        uint256 nt;
        t[nt++] = cl;
        t[nt++] = ch;
        t[nt++] = pt;
        for (uint256 g; g < 2; ++g) {
            uint256 gp = cl + word(d, cl + 32 * g);
            (s.offPos[k], s.offBase[k]) = (cl + 32 * g, cl);
            ++k;
            t[nt++] = gp;
            for (uint256 i; i < 5; ++i) {
                (s.offPos[k], s.offBase[k]) = (gp + 32 * i, gp);
                ++k;
                t[nt++] = gp + word(d, gp + 32 * i);
            }
        }
        (s.offPos[15], s.offBase[15]) = (ch + 0x20, ch);
        (s.offPos[16], s.offBase[16]) = (ch + 0x40, ch);
        t[nt++] = ch + word(d, ch + 0x20);
        t[nt++] = ch + word(d, ch + 0x40);
        // layout words used by evaluate (heights, order) and some others, the offset words themselves
        for (uint256 i; i < 22; i += 3) t[nt++] = 4 + 32 * i;
        for (uint256 i; i < 17; ++i) t[nt++] = s.offPos[i];
        t[nt++] = d.length;
        t[nt++] = 0;
        assembly ("memory-safe") { mstore(t, nt) }
        s.targets = t;
        }
    }

    function rnd(uint256 a, uint256 b) internal pure returns (uint256) {
        return uint256(keccak256(abi.encode(a, b)));
    }

    function delta(uint256 r) internal pure returns (int256) {
        uint256 m = r % 8;
        if (m < 4) return 0;
        if (m == 4) return int256(1 + (r >> 8) % 31);
        if (m == 5) return -int256(1 + (r >> 8) % 31);
        if (m == 6) return 32;
        return -32;
    }


    function absT(bytes memory d, Shape memory s, uint256 k) internal pure returns (uint256) {
        unchecked { return s.offBase[k] + word(d, s.offPos[k]); }
    }

    function arrayIdx(uint256 x) internal pure returns (uint256) {
        x %= 13;
        return x < 5 ? 4 + x : x < 10 ? 5 + x : x == 10 ? 15 : x == 11 ? 16 : 2;
    }

    /// Where a relocated structure of `size` bytes goes: a random byte position (any alignment,
    /// possibly overlapping anything past the top-level head), or appended at the end.
    function place(bytes memory d, uint256 size, uint256 q) internal pure returns (bytes memory, uint256 x, bool appended) {
        if (q % 3 == 0 || d.length < 4 + 0x320 + size) {
            x = d.length;
            d = bytes.concat(d, new bytes(size));
            return (d, x, true);
        }
        x = 4 + 0x320 + (q >> 8) % (d.length - 4 - 0x320 - size + 1);
        if ((q >> 100) % 2 == 0) x = 4 + ((x - 4) & ~uint256(31));
        return (d, x, false);
    }

    /// Mutations that keep every decoded value (or at least every shape), so the call mostly still
    /// ACCEPTS while arrays and heads alias, overlap, sit misaligned or end exactly at calldatasize.
    function preserve(bytes memory d, uint256 q) internal pure returns (bytes memory) {
        Shape memory s = shape(d);
        uint256 op = q % 4;
        q = q >> 2;
        unchecked {
            if (op == 0) {
                // alias array i to an array j of the same length
                uint256 i = arrayIdx(q);
                uint256 li = word(d, absT(d, s, i));
                for (uint256 t = 1; t < 13; ++t) {
                    uint256 j = arrayIdx((q >> 8) + t);
                    if (j != i && word(d, absT(d, s, j)) == li) {
                        setWord(d, s.offPos[i], absT(d, s, j) - s.offBase[i]);
                        break;
                    }
                }
            } else if (op == 1) {
                // relocate a head: 0 claims (2 words), 1 values group, 2 points group, 3 challenges
                uint256 h = (q >> 8) % 4;
                uint256 parent = h == 0 ? 0 : h == 1 ? 3 : h == 2 ? 9 : 1;
                uint256 words = h == 0 ? 2 : 5;
                uint256 old = absT(d, s, parent);
                uint256[5] memory w;
                for (uint256 k; k < words; ++k) {
                    w[k] = word(d, old + 32 * k);
                    bool isOff = h == 3 ? (k == 1 || k == 2) : true;
                    if (isOff) w[k] = w[k] + old; // absolute target for now
                }
                uint256 x;
                bool app;
                (d, x, app) = place(d, 32 * words, q >> 16);
                for (uint256 k; k < words; ++k) {
                    bool isOff = h == 3 ? (k == 1 || k == 2) : true;
                    setWord(d, x + 32 * k, isOff ? w[k] - x : w[k]);
                }
                setWord(d, s.offPos[parent], x - s.offBase[parent]);
                if (app && (q >> 120) % 2 == 0) assembly ("memory-safe") { mstore(d, sub(mload(d), 1)) }
            } else if (op == 2) {
                // relocate array i (length word + elements)
                uint256 i = arrayIdx(q);
                uint256 a = absT(d, s, i);
                uint256 l = word(d, a);
                if (l > 4096) return d;
                bytes memory copy = new bytes(32 * (l + 1));
                for (uint256 k; k <= l; ++k) setWord(copy, 32 * k, word(d, a + 32 * k));
                uint256 x;
                bool app;
                (d, x, app) = place(d, copy.length, q >> 16);
                for (uint256 k; k <= l; ++k) setWord(d, x + 32 * k, word(copy, 32 * k));
                setWord(d, s.offPos[i], x - s.offBase[i]);
                if (app && (q >> 120) % 2 == 0) assembly ("memory-safe") { mstore(d, sub(mload(d), 1)) }
            } else {
                // array i re-pointed into array j's elements, its length word written there (overlap)
                uint256 i = arrayIdx(q);
                uint256 j = arrayIdx(q >> 8);
                uint256 li = word(d, absT(d, s, i));
                uint256 a = absT(d, s, j);
                uint256 lj = word(d, a);
                if (lj < 2 || lj > 4096) return d;
                uint256 x = a + 32 + (q >> 16) % (32 * (lj - 1));
                if ((q >> 100) % 2 == 0) x = a + 32 + ((x - a - 32) & ~uint256(31));
                if (x + 32 * (li + 1) > d.length) return d;
                setWord(d, x, li);
                setWord(d, s.offPos[i], x - s.offBase[i]);
            }
        }
        return d;
    }

    function mutate(bytes memory seed, uint256 r) internal pure returns (bytes memory d) {
        d = bytes.concat(seed);
        if (r % 2 == 0) {
            d = preserve(d, r >> 1);
            if ((r >> 250) % 2 == 0) d = preserve(d, rnd(r, 77));
            return d;
        }
        Shape memory s = shape(d);
        uint256 ops = 1 + r % 3;
        for (uint256 o; o < ops; ++o) {
            uint256 q = rnd(r, o);
            uint256 op = q % 16;
            uint256 i = (q >> 8) % 17;
            unchecked {
                if (op < 5) {
                    // offset i -> structural target (+ misalignment)
                    uint256 tg = s.targets[(q >> 16) % s.targets.length];
                    setWord(d, s.offPos[i], uint256(int256(tg) - int256(s.offBase[i]) + delta(q >> 32)));
                } else if (op < 9) {
                    // aliasing: offset i -> what offset j points at (+ misalignment)
                    uint256 j = (q >> 16) % 17;
                    uint256 tg = s.offBase[j] + word(d, s.offPos[j]);
                    setWord(d, s.offPos[i], uint256(int256(tg) - int256(s.offBase[i]) + delta(q >> 32)));
                } else if (op == 9) {
                    // swap two offset words
                    uint256 j = (q >> 16) % 17;
                    uint256 a = word(d, s.offPos[i]);
                    setWord(d, s.offPos[i], word(d, s.offPos[j]));
                    setWord(d, s.offPos[j], a);
                } else if (op == 10) {
                    // an array's length word +-1, 0, huge, or another array's length
                    uint256 tg = s.targets[(q >> 16) % 15];
                    uint256 v = word(d, tg);
                    uint256 m = (q >> 32) % 6;
                    v = m == 0 ? v + 1 : m == 1 ? v - 1 : m == 2 ? 0 : m == 3 ? type(uint64).max : m == 4 ? uint256(1) << 64
                        : word(d, s.targets[(q >> 40) % 15]);
                    setWord(d, tg, v);
                } else if (op == 11) {
                    // truncation at a word boundary or anywhere
                    uint256 cut = (q >> 16) % 2 == 0 ? 4 + 32 * ((q >> 24) % ((d.length - 4) / 32 + 1)) : (q >> 24) % (d.length + 1);
                    if (cut < d.length) assembly ("memory-safe") { mstore(d, cut) }
                } else if (op == 12) {
                    // trailing bytes
                    uint256 extra = 1 + (q >> 16) % 96;
                    d = bytes.concat(d, abi.encodePacked(keccak256(abi.encode(q)), keccak256(abi.encode(q + 1)), keccak256(abi.encode(q + 2))));
                    assembly ("memory-safe") { mstore(d, sub(mload(d), sub(96, extra))) }
                } else if (op == 13) {
                    // layout: heights / order words (evaluate's only layout reads)
                    uint256 w = (q >> 16) % 10;
                    uint256 v = word(d, 4 + 32 * w);
                    uint256 m = (q >> 24) % 4;
                    setWord(d, 4 + 32 * w, m == 0 ? v + 1 : m == 1 ? v - 1 : m == 2 ? (q >> 32) % 32 : (q >> 32) % 5);
                } else if (op == 14) {
                    if (d.length < 36) continue;
                    // dirty one random word (padding, element, head)
                    uint256 p = 4 + 32 * ((q >> 16) % ((d.length - 4) / 32));
                    setWord(d, p, word(d, p) ^ (uint256(1) << ((q >> 32) % 256)));
                } else {
                    // self-reference: offset i points at itself (its own word read as a length)
                    setWord(d, s.offPos[i], s.offPos[i] - s.offBase[i]);
                }
            }
        }
    }

    struct Tally {
        uint256 aa;
        uint256 rr;
        uint256 refMismatch;
        uint256 refRevertDataOnly;
        uint256 baseMismatchDecoder;
        uint256 baseMismatchOther;
        uint256 baseMismatchCanonical;
        uint256[NV] caught;
        uint256 dbgMismatch;
        uint256 rdPanic41;
        uint256 rdOther;
        uint256 parentAcceptOnly;
        uint256 parentRejectOnly;
        uint256 parentOtherWord;
    }

    function run(uint256 base, uint256 n) internal {
        Tally memory t;
        uint256 fmp;
        assembly ("memory-safe") { fmp := mload(0x40) }
        for (uint256 c; c < n; ++c) {
            assembly ("memory-safe") { mstore(0x40, fmp) }
            uint256 r = rnd(base, c);
            bytes memory d = mutate(seeds[r % 8], r >> 8);
            (bool okF, bytes memory oF) = code[0].call{ gas: 100_000_000 }(d);
            (bool okR, bytes memory oR) = code[1].call{ gas: 100_000_000 }(d);
            (bool okB, bytes memory oB) = code[2].call{ gas: 100_000_000 }(d);
            if (okF && okR) ++t.aa;
            if (!okF && !okR) ++t.rr;
            if (okF != okR || (okF && keccak256(oF) != keccak256(oR))) {
                ++t.refMismatch;
                emit log_named_bytes("REF MISMATCH", d);
            } else if (keccak256(oF) != keccak256(oR)) {
                ++t.refRevertDataOnly;
                if (oF.length == 0 && keccak256(oR) == keccak256(abi.encodeWithSelector(bytes4(0x4e487b71), uint256(0x41)))) ++t.rdPanic41;
                else { ++t.rdOther; emit log_named_bytes("OTHER REVERT DATA DIFF", d); }
                if (t.refRevertDataOnly <= 3) {
                    emit log_named_bytes("revert data FIX", oF);
                    emit log_named_bytes("revert data REF", oR);
                }
            }
            if (okF != okB || (okF && keccak256(oF) != keccak256(oB))) {
                if (okF == okR && keccak256(oF) == keccak256(oR)) {
                    ++t.baseMismatchOther;
                    (bool pok, bytes memory po) = address(probe).staticcall(d);
                    if (pok && abi.decode(po, (uint256)) == 1) { ++t.baseMismatchCanonical; emit log_named_bytes("BASE MISMATCH ON CANONICAL", d); }
                }
                else ++t.baseMismatchDecoder;
            }
            for (uint256 v; v < NV; ++v) {
                (bool ok, bytes memory o) = code[3 + v].call{ gas: 100_000_000 }(d);
                if (v >= 6) {
                    // FIX_DBG vs BASE_DBG: default-profile builds (revert strings kept): success/return only
                    continue;
                }
                if (v == 0) {
                    if (ok && !okR) ++t.parentAcceptOnly;
                    else if (!ok && okR) ++t.parentRejectOnly;
                    else if (ok && keccak256(o) != keccak256(oR)) ++t.parentOtherWord;
                }
                if (ok != okR || (ok && keccak256(o) != keccak256(oR))) {
                    if (t.caught[v] == 0) emit log_named_bytes(string.concat("first catch ", names[3 + v]), d);
                    ++t.caught[v];
                }
            }
            (bool okFD, bytes memory oFD) = code[9].call{ gas: 100_000_000 }(d);
            (bool okBD, bytes memory oBD) = code[10].call{ gas: 100_000_000 }(d);
            if (okFD != okF || okBD != okB || (okFD && keccak256(oFD) != keccak256(oF))) ++t.dbgMismatch;
            okBD; oBD;
        }
        emit log_named_uint("cases", n);
        emit log_named_uint("accept/accept (FIX,REF)", t.aa);
        emit log_named_uint("reject/reject (FIX,REF)", t.rr);
        emit log_named_uint("FIX!=REF success/return", t.refMismatch);
        emit log_named_uint("FIX!=REF revert data only", t.refRevertDataOnly);
        emit log_named_uint("FIX!=BASE with FIX==REF (not decoder)", t.baseMismatchOther);
        emit log_named_uint("FIX!=BASE with FIX!=REF", t.baseMismatchDecoder);
        emit log_named_uint("  of which canonical (must be 0)", t.baseMismatchCanonical);
        emit log_named_uint("dbg profile disagreement", t.dbgMismatch);
        emit log_named_uint("  revert data REF Panic41 FIX empty", t.rdPanic41);
        emit log_named_uint("  revert data other (must be 0)", t.rdOther);
        emit log_named_uint("PARENT accepts REF rejects", t.parentAcceptOnly);
        emit log_named_uint("PARENT rejects REF accepts", t.parentRejectOnly);
        emit log_named_uint("PARENT other word", t.parentOtherWord);
        for (uint256 v; v < 6; ++v) emit log_named_uint(string.concat("caught ", names[3 + v]), t.caught[v]);
        assertEq(t.refMismatch, 0, "FIX differs from upstream decoding");
        assertEq(t.baseMismatchCanonical, 0, "FIX differs from BASE on canonical input");
        assertEq(t.rdOther, 0, "revert data differs outside the Panic(0x41) class");
    }

    function testBulk00() external { run(0, vm.envOr("BULK_N", uint256(100))); }
    function testBulk01() external { run(1, vm.envOr("BULK_N", uint256(100))); }
    function testBulk02() external { run(2, vm.envOr("BULK_N", uint256(100))); }
    function testBulk03() external { run(3, vm.envOr("BULK_N", uint256(100))); }
    function testBulk04() external { run(4, vm.envOr("BULK_N", uint256(100))); }
    function testBulk05() external { run(5, vm.envOr("BULK_N", uint256(100))); }
    function testBulk06() external { run(6, vm.envOr("BULK_N", uint256(100))); }
    function testBulk07() external { run(7, vm.envOr("BULK_N", uint256(100))); }
    function testBulk08() external { run(8, vm.envOr("BULK_N", uint256(100))); }
    function testBulk09() external { run(9, vm.envOr("BULK_N", uint256(100))); }
    function testBulk10() external { run(10, vm.envOr("BULK_N", uint256(100))); }
    function testBulk11() external { run(11, vm.envOr("BULK_N", uint256(100))); }
    function testBulk12() external { run(12, vm.envOr("BULK_N", uint256(100))); }
    function testBulk13() external { run(13, vm.envOr("BULK_N", uint256(100))); }
    function testBulk14() external { run(14, vm.envOr("BULK_N", uint256(100))); }
    function testBulk15() external { run(15, vm.envOr("BULK_N", uint256(100))); }
}
