// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Test } from "forge-std/Test.sol";

import { LeanVmMerkle as New } from "../../src/leanvm/LeanVmMerkle.sol";
// Byte-identical copy of gasopt-harness:verifier/src/leanvm/LeanVmMerkle.sol (library renamed only).
import { LeanVmMerkleOrig as Orig } from "../audit-merkle/OrigLeanVmMerkle.sol";
// Byte-identical copy of HEAD~1 (pre-r4) verifier/src/leanvm/LeanVmMerkle.sol (library renamed only).
import { LeanVmMerklePrev as Prev } from "./PrevLeanVmMerkle.sol";

/// Adversarial differential audit of the batch Merkle openings (v/merkle) against the original.
/// Every case is sent as hand-trimmed calldata to two otherwise identical targets; the success
/// flag and the complete return / revert data must match. The return data also carries the
/// free memory pointer and the zero slot after the call, and the row arrays of warm-up calls
/// re-encoded after the call under test (so clobbered memory is observable).
struct R4Shape {
    uint256 mode; // 0 openBatch, 1 openTwoBatches, 2 openThreeBatches
    uint256 offset;
    uint256 scalars;
    uint256 height;
    uint256 pre; // bit0 dirty before warm-up, bit1/bit2 warm-up openings, bit3 unused, bit4 dirty after
    uint256 fillMode; // dirty() content: 0 all-ones, 1 every word = fill, 2 word j = (fill >> (j % 32)) + 1
    uint256 fill;
    uint256[] indices;
    bytes32[3] roots;
}

struct R4Warm {
    uint256 scalars;
    uint256 height;
    uint256[] indices;
    bytes32[3] roots;
}

abstract contract R4TargetBase {
    function _one(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r)
        internal pure virtual returns (uint256[] memory, uint256);
    function _two(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r0, bytes32 r1)
        internal pure virtual returns (uint256[] memory, uint256, uint256);
    function _three(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32[3] memory r)
        internal pure virtual returns (uint256[] memory, uint256, uint256);

    function dirty(uint256 mode, uint256 fill) internal pure {
        assembly ("memory-safe") {
            mstore(0x00, not(0))
            mstore(0x20, not(0))
            let f := mload(0x40)
            for { let k := 0 } lt(k, 0x10000) { k := add(k, 32) } {
                let v := not(0)
                if eq(mode, 1) { v := fill }
                if eq(mode, 2) { v := add(shr(mod(shr(5, k), 32), fill), 1) }
                mstore(add(f, k), v)
            }
        }
    }

    // A sequence of openings in one call frame (any mode mix), each with its own proof; the
    // scratch memory of earlier (longer) walks lies just past the frontier of later ones.
    // One library entry point per external function (several in one frame exceed solc's stack).
    function runSeq0(R4Shape[] memory cs, bytes[] calldata proofs) external pure returns (uint256[] memory out) {
        out = new uint256[](4 * cs.length);
        uint256 fmp0;
        assembly ("memory-safe") { fmp0 := mload(0x40) }
        for (uint256 i; i < cs.length; ++i) {
            R4Shape memory c = cs[i];
            if (c.pre & 1 != 0) dirty(c.fillMode, c.fill);
            (uint256[] memory rows, uint256 a) = _one(proofs[i], c.offset, c.scalars, c.height, c.indices, c.roots[0]);
            rec(out, i, rows, a, 0, fmp0);
        }
    }

    function runSeq1(R4Shape[] memory cs, bytes[] calldata proofs) external pure returns (uint256[] memory out) {
        out = new uint256[](4 * cs.length);
        uint256 fmp0;
        assembly ("memory-safe") { fmp0 := mload(0x40) }
        for (uint256 i; i < cs.length; ++i) {
            R4Shape memory c = cs[i];
            if (c.pre & 1 != 0) dirty(c.fillMode, c.fill);
            (uint256[] memory rows, uint256 a, uint256 b) =
                _two(proofs[i], c.offset, c.scalars, c.height, c.indices, c.roots[0], c.roots[1]);
            rec(out, i, rows, a, b, fmp0);
        }
    }

    function runSeq2(R4Shape[] memory cs, bytes[] calldata proofs) external pure returns (uint256[] memory out) {
        out = new uint256[](4 * cs.length);
        uint256 fmp0;
        assembly ("memory-safe") { fmp0 := mload(0x40) }
        for (uint256 i; i < cs.length; ++i) {
            R4Shape memory c = cs[i];
            if (c.pre & 1 != 0) dirty(c.fillMode, c.fill);
            (uint256[] memory rows, uint256 a, uint256 b) =
                _three(proofs[i], c.offset, c.scalars, c.height, c.indices, c.roots);
            rec(out, i, rows, a, b, fmp0);
        }
    }

    // Records without allocating, so the next opening's scratch overlaps this one's.
    function rec(uint256[] memory out, uint256 i, uint256[] memory rows, uint256 a, uint256 b, uint256 fmp0)
        private pure
    {
        uint256 h;
        uint256 d;
        assembly ("memory-safe") {
            h := keccak256(rows, add(32, shl(5, mload(rows))))
            d := sub(mload(0x40), fmp0)
        }
        out[4 * i] = h;
        out[4 * i + 1] = a;
        out[4 * i + 2] = b;
        out[4 * i + 3] = d;
    }

    struct Ctx {
        uint256[] w1;
        uint256[] w2;
        uint256[] rows;
        uint256 a;
        uint256 b;
        uint256 fmpBefore;
    }

    function state() private pure returns (uint256 fmp, uint256 zero) {
        assembly ("memory-safe") {
            fmp := mload(0x40)
            zero := mload(0x60)
        }
    }

    // One entry point per mode keeps a single library function per call frame (solc's
    // stack scheduler fails on the new _sortedUnique when several are inlined together).
    // pre bit1 / bit2: one or two warm-up openings of the same kind on a different proof.
    function run0(R4Shape memory c, R4Warm memory w, bytes calldata warm, bytes calldata proof)
        external pure returns (bytes memory)
    {
        Ctx memory x;
        if (c.pre & 1 != 0) dirty(c.fillMode, c.fill);
        if (c.pre & 2 != 0) (x.w1,) = _one(warm, 0, w.scalars, w.height, w.indices, w.roots[0]);
        if (c.pre & 4 != 0) (x.w2,) = _one(warm, 0, w.scalars, w.height, w.indices, w.roots[0]);
        if (c.pre & 16 != 0) dirty(c.fillMode, c.fill);
        (x.fmpBefore,) = state();
        (x.rows, x.a) = _one(proof, c.offset, c.scalars, c.height, c.indices, c.roots[0]);
        return fin(x, c, w);
    }

    function run1(R4Shape memory c, R4Warm memory w, bytes calldata warm, bytes calldata proof)
        external pure returns (bytes memory)
    {
        Ctx memory x;
        if (c.pre & 1 != 0) dirty(c.fillMode, c.fill);
        if (c.pre & 2 != 0) (x.w1,,) = _two(warm, 0, w.scalars, w.height, w.indices, w.roots[0], w.roots[1]);
        if (c.pre & 4 != 0) (x.w2,,) = _two(warm, 0, w.scalars, w.height, w.indices, w.roots[0], w.roots[1]);
        if (c.pre & 16 != 0) dirty(c.fillMode, c.fill);
        (x.fmpBefore,) = state();
        (x.rows, x.a, x.b) = _two(proof, c.offset, c.scalars, c.height, c.indices, c.roots[0], c.roots[1]);
        return fin(x, c, w);
    }

    function run2(R4Shape memory c, R4Warm memory w, bytes calldata warm, bytes calldata proof)
        external pure returns (bytes memory)
    {
        Ctx memory x;
        if (c.pre & 1 != 0) dirty(c.fillMode, c.fill);
        if (c.pre & 2 != 0) (x.w1,,) = _three(warm, 0, w.scalars, w.height, w.indices, w.roots);
        if (c.pre & 4 != 0) (x.w2,,) = _three(warm, 0, w.scalars, w.height, w.indices, w.roots);
        if (c.pre & 16 != 0) dirty(c.fillMode, c.fill);
        (x.fmpBefore,) = state();
        (x.rows, x.a, x.b) = _three(proof, c.offset, c.scalars, c.height, c.indices, c.roots);
        return fin(x, c, w);
    }

    function fin(Ctx memory x, R4Shape memory c, R4Warm memory w) private pure returns (bytes memory) {
        (uint256 fmp, uint256 zero) = state();
        uint256 rowsPtr;
        uint256[] memory rows = x.rows;
        assembly ("memory-safe") { rowsPtr := rows }
        // Absolute addresses differ between the two targets' codegen; positions relative to the
        // free memory pointer before the call must not.
        return abi.encode(
            x.rows, x.a, x.b, rowsPtr - x.fmpBefore, fmp - x.fmpBefore, zero, x.w1, x.w2, c.indices, w.indices, c.roots
        );
    }
}

contract R4NewTarget is R4TargetBase {
    function _one(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r)
        internal pure override returns (uint256[] memory, uint256)
    {
        return New.openBatch(p, o, s, h, i, r);
    }

    function _two(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r0, bytes32 r1)
        internal pure override returns (uint256[] memory, uint256, uint256)
    {
        return New.openTwoBatches(p, o, s, h, i, r0, r1);
    }

    function _three(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32[3] memory r)
        internal pure override returns (uint256[] memory, uint256, uint256)
    {
        return New.openThreeBatches(p, o, s, h, i, r);
    }
}

contract R4OrigTarget is R4TargetBase {
    function _one(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r)
        internal pure override returns (uint256[] memory, uint256)
    {
        return Orig.openBatch(p, o, s, h, i, r);
    }

    function _two(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r0, bytes32 r1)
        internal pure override returns (uint256[] memory, uint256, uint256)
    {
        return Orig.openTwoBatches(p, o, s, h, i, r0, r1);
    }

    function _three(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32[3] memory r)
        internal pure override returns (uint256[] memory, uint256, uint256)
    {
        return Orig.openThreeBatches(p, o, s, h, i, r);
    }
}

contract R4PrevTarget is R4TargetBase {
    function _one(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r)
        internal pure override returns (uint256[] memory, uint256)
    {
        return Prev.openBatch(p, o, s, h, i, r);
    }

    function _two(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32 r0, bytes32 r1)
        internal pure override returns (uint256[] memory, uint256, uint256)
    {
        return Prev.openTwoBatches(p, o, s, h, i, r0, r1);
    }

    function _three(bytes calldata p, uint256 o, uint256 s, uint256 h, uint256[] memory i, bytes32[3] memory r)
        internal pure override returns (uint256[] memory, uint256, uint256)
    {
        return Prev.openThreeBatches(p, o, s, h, i, r);
    }
}

contract R4MerkleAuditTest is Test {
    uint256 constant P = 2_130_706_433;
    bytes32 constant MASK = bytes32(type(uint256).max << 16);

    R4NewTarget nt;
    R4OrigTarget ot;
    R4PrevTarget pt;
    uint256 public cases;
    R4Warm warmSpec;
    bytes warmProof;

    struct Rng {
        uint256 s;
    }

    struct Built {
        bytes proof;
        bytes32[3] roots;
        uint256 rowsLen; // per batch
        uint256 sibLen; // per batch
        uint256 batchLen;
        uint256 trees;
        uint256 prefix;
        uint256[] sorted;
    }

    function setUp() public {
        nt = new R4NewTarget();
        ot = new R4OrigTarget();
        pt = new R4PrevTarget();
        Rng memory g = Rng(0xa11ce);
        uint256[] memory idx = new uint256[](5);
        idx[0] = 77;
        idx[1] = 3;
        idx[2] = 76;
        idx[3] = 3;
        idx[4] = 120;
        Built memory b = build(g, 3, 7, 5, idx, 0, 0);
        warmProof = b.proof;
        warmSpec.scalars = 5;
        warmSpec.height = 7;
        warmSpec.indices = idx;
        warmSpec.roots = b.roots;
    }

    // ------------------------------------------------------------------ rng / builder

    function next(Rng memory g) internal pure returns (uint256 v) {
        v = uint256(keccak256(abi.encode(g.s)));
        g.s = v;
    }

    function h2(bytes32 l, bytes32 r) internal pure returns (bytes32 o) {
        assembly ("memory-safe") {
            let f := mload(0x40)
            mstore8(f, 1)
            mstore(add(f, 1), l)
            mstore(add(f, 33), r)
            o := and(keccak256(f, 65), not(0xffff))
        }
    }

    function sortUnique(uint256[] memory idx) internal pure returns (uint256[] memory s) {
        s = new uint256[](idx.length);
        uint256 n;
        for (uint256 i; i < idx.length; ++i) {
            uint256 v = idx[i];
            uint256 j;
            while (j < n && s[j] < v) ++j;
            if (j < n && s[j] == v) continue;
            for (uint256 k = n; k > j; --k) s[k] = s[k - 1];
            s[j] = v;
            ++n;
        }
        assembly ("memory-safe") { mstore(s, n) }
    }

    /// One batch: rows at the sorted unique indices, then 30-byte siblings bottom-up.
    function batchExt(uint256 seed, uint256 height, uint256 scalars, uint256[] memory sorted, uint256 valMode)
        external pure returns (bytes memory out, bytes32 root, uint256 rowsLen, uint256 sibLen, uint256 seedOut)
    {
        Rng memory g = Rng(seed);
        (out, root, rowsLen, sibLen) = batch(g, height, scalars, sorted, valMode);
        seedOut = g.s;
    }

    function batch(Rng memory g, uint256 height, uint256 scalars, uint256[] memory sorted, uint256 valMode)
        internal pure returns (bytes memory out, bytes32 root, uint256 rowsLen, uint256 sibLen)
    {
        uint256 unique = sorted.length;
        uint256 rb = scalars * 4;
        rowsLen = unique * rb;
        bytes memory buf = new bytes(rowsLen + unique * height * 30 + 64);
        uint256 base;
        assembly ("memory-safe") { base := add(buf, 32) }
        uint256 r;
        for (uint256 k; k < unique * scalars; ++k) {
            if (k % 8 == 0) r = next(g);
            uint256 v = uint32(r >> (32 * (k % 8)));
            uint256 sel = valMode == 0 ? (v >> 29) : valMode;
            if (sel == 1) v = P - 1;
            else if (sel == 2) v = 0;
            else if (sel == 3) v = (v & 1) == 0 ? P - 1 : P - 2;
            else v = v % P;
            // valMode >= 16: the LAST row is crafted so that the word [0x00, row[0..30]] that the
            // row hasher leaves at the free pointer equals T = valMode - 16 (needs scalars >= 8).
            if (valMode >= 16 && scalars >= 8 && k / scalars == unique - 1) v = crafted(k % scalars, valMode - 16, v);
            assembly ("memory-safe") {
                let at := add(base, shl(2, k))
                mstore(at, shl(224, v))
            }
        }
        bytes32[] memory dg = new bytes32[](unique);
        uint256[] memory nd = new uint256[](unique);
        for (uint256 i; i < unique; ++i) {
            bytes32 d;
            assembly ("memory-safe") {
                let f := mload(0x40)
                mstore8(f, 0)
                mcopy(add(f, 1), add(base, mul(i, rb)), rb)
                d := and(keccak256(f, add(rb, 1)), not(0xffff))
            }
            dg[i] = d;
            nd[i] = sorted[i];
        }
        uint256 n = unique;
        uint256 sibAt = base + rowsLen;
        for (uint256 lv; lv < height; ++lv) {
            uint256 w;
            uint256 i;
            while (i < n) {
                uint256 node = nd[i];
                bytes32 h;
                if (node & 1 == 0 && i + 1 < n && nd[i + 1] == node + 1) {
                    h = h2(dg[i], dg[i + 1]);
                    i += 2;
                } else {
                    bytes32 s = bytes32(next(g)) & MASK;
                    assembly ("memory-safe") { mstore(sibAt, s) }
                    sibAt += 30;
                    h = node & 1 == 0 ? h2(dg[i], s) : h2(s, dg[i]);
                    i += 1;
                }
                nd[w] = node >> 1;
                dg[w] = h;
                ++w;
            }
            n = w;
        }
        require(n == 1 && nd[0] == 0, "builder");
        root = dg[0];
        sibLen = sibAt - base - rowsLen;
        uint256 len = rowsLen + sibLen;
        assembly ("memory-safe") { mstore(buf, len) }
        out = buf;
    }

    function build(Rng memory g, uint256 trees, uint256 height, uint256 scalars, uint256[] memory idx, uint256 prefix, uint256 valMode)
        internal view returns (Built memory b)
    {
        b.trees = trees;
        b.prefix = prefix;
        b.sorted = sortUnique(idx);
        bytes memory p = new bytes(prefix);
        for (uint256 k; k < prefix; ++k) p[k] = bytes1(uint8(next(g)));
        for (uint256 t; t < trees; ++t) {
            (bytes memory one, bytes32 root, uint256 rl, uint256 sl, uint256 s2) = this.batchExt(g.s, height, scalars, b.sorted, valMode);
            g.s = s2;
            b.roots[t] = root;
            b.rowsLen = rl;
            b.sibLen = sl;
            b.batchLen = one.length;
            p = bytes.concat(p, one);
        }
        b.proof = p;
    }

    // ------------------------------------------------------------------ comparison

    function callBoth(R4Shape memory c, bytes memory proof, uint256 tail, Rng memory g)
        internal returns (bool ok, bytes memory ret)
    {
        bytes memory data = c.mode == 0
            ? abi.encodeCall(R4TargetBase.run0, (c, warmSpec, warmProof, proof))
            : c.mode == 1
                ? abi.encodeCall(R4TargetBase.run1, (c, warmSpec, warmProof, proof))
                : abi.encodeCall(R4TargetBase.run2, (c, warmSpec, warmProof, proof));
        uint256 pad = (32 - proof.length % 32) % 32;
        if (tail == 0) {
            // proof region ends exactly at calldatasize
            assembly ("memory-safe") { mstore(data, sub(mload(data), pad)) }
        } else if (tail == 2) {
            // non-zero bytes after the proof region (inside calldata)
            for (uint256 k; k < pad; ++k) data[data.length - pad + k] = bytes1(uint8(next(g)) | 1);
            data = bytes.concat(data, bytes32(next(g) | 1), bytes32(next(g) | 1));
        }
        (bool okN, bytes memory rN) = address(nt).staticcall(data);
        (bool okO, bytes memory rO) = address(ot).staticcall(data);
        (bool okP, bytes memory rP) = address(pt).staticcall(data);
        cases++;
        if (okN != okO || keccak256(rN) != keccak256(rO) || okP != okO || keccak256(rP) != keccak256(rO)) {
            emit log_named_bytes("prevRet", rP);
            emit log_named_uint("mode", c.mode);
            emit log_named_uint("offset", c.offset);
            emit log_named_uint("scalars", c.scalars);
            emit log_named_uint("height", c.height);
            emit log_named_uint("pre", c.pre);
            emit log_named_uint("tail", tail);
            emit log_named_array("indices", c.indices);
            emit log_named_bytes("proof", proof);
            emit log_named_bytes("newRet", rN);
            emit log_named_bytes("origRet", rO);
            emit log_named_uint("newOk", okN ? 1 : 0);
            emit log_named_uint("origOk", okO ? 1 : 0);
            revert("DIVERGENCE");
        }
        return (okO, rO);
    }

    // ------------------------------------------------------------------ random cases

    function pick(Rng memory g, uint256[6] memory xs) internal pure returns (uint256) {
        return xs[next(g) % 6];
    }

    function genIndices(Rng memory g, uint256 height) internal pure returns (uint256[] memory idx) {
        uint256 count = 1 + next(g) % 64;
        if (next(g) % 4 == 0) count = 1 + next(g) % 4;
        idx = new uint256[](count);
        uint256 limit = 1 << height;
        uint256 style = next(g) % 4;
        uint256 anchor = next(g) % limit;
        for (uint256 i; i < count; ++i) {
            uint256 r = next(g);
            if (style == 0) idx[i] = r % limit;
            else if (style == 1) idx[i] = (anchor + r % 6) % limit; // adjacent / siblings / duplicates
            else if (style == 2) idx[i] = i == 0 ? r % limit : idx[(r >> 8) % i]; // many duplicates
            else idx[i] = (r & 1) == 0 ? (anchor ^ ((r >> 8) % 3)) % limit : r % limit;
        }
    }

    function genScalars(Rng memory g) internal pure returns (uint256 s) {
        uint256 r = next(g) % 10;
        if (r < 4) s = 1 + next(g) % 90;
        else if (r < 8) s = 8 * (1 + next(g) % 11) + (next(g) % 3) - 1; // 8k-1, 8k, 8k+1 (word boundaries)
        else if (r == 8) s = 32 * (1 + next(g) % 3) + (next(g) % 3) - 1;
        else s = next(g) % 3; // 0, 1, 2
        if (s > 90) s = 90;
    }

    uint256 constant KINDS = 16;

    /// Applies one mutation of kind k; returns the (possibly replaced) proof.
    function mutate(Rng memory g, uint256 k, R4Shape memory c, Built memory b, bytes memory p)
        internal pure returns (bytes memory)
    {
        uint256 t = next(g) % b.trees;
        uint256 bstart = b.prefix + t * b.batchLen;
        // A previous mutation may have shortened the proof; skip edits that no longer fit.
        if (k != 5 && k != 6 && k != 7 && k != 8 && k != 9 && k != 10 && k != 15
            && p.length < b.prefix + b.trees * b.batchLen) return p;
        if (k == 1) {
            // non-canonical scalar at a boundary-biased lane
            if (b.rowsLen == 0) return p;
            uint256 total = b.rowsLen / 4;
            uint256 lane;
            uint256 r = next(g) % 8;
            if (r == 0) lane = total - 1;
            else if (r == 1) lane = 0;
            else if (r == 2) lane = (total / 32) * 32; // first lane after the unrolled blocks
            else if (r == 3) lane = (total / 8) * 8; // first tail lane
            else if (r == 4) lane = (total / 8) * 8 == 0 ? 0 : (total / 8) * 8 - 1; // last whole-word lane
            else if (r == 5) lane = (total / 32) * 32 == 0 ? 0 : (total / 32) * 32 - 1;
            else lane = next(g) % total;
            if (lane >= total) lane = total - 1;
            uint256[6] memory vs = [P, P + 1, (1 << 31) - 1, 1 << 31, (1 << 32) - 1, P - 1];
            uint256 v = vs[next(g) % 6];
            if (next(g) % 4 == 0) v = P + next(g) % ((1 << 32) - P);
            uint256 at = bstart + 4 * lane;
            for (uint256 q; q < 4; ++q) p[at + q] = bytes1(uint8(v >> (24 - 8 * q)));
        } else if (k == 2) {
            // corrupt one sibling byte
            if (b.sibLen == 0) return p;
            uint256 at = bstart + b.rowsLen + next(g) % b.sibLen;
            p[at] = bytes1(uint8(p[at]) ^ uint8(1 + next(g) % 255));
        } else if (k == 3) {
            // one sibling fewer (remove 30 bytes at the end of a batch)
            if (b.sibLen == 0) return p;
            uint256 cut = bstart + b.batchLen - 30;
            bytes memory q = new bytes(p.length - 30);
            for (uint256 i; i < cut; ++i) q[i] = p[i];
            for (uint256 i = cut; i < q.length; ++i) q[i] = p[i + 30];
            return q;
        } else if (k == 4) {
            // one sibling more (30 random bytes inserted at the end of a batch, or zeros)
            uint256 ins = bstart + b.batchLen;
            bytes memory q = new bytes(p.length + 30);
            for (uint256 i; i < ins; ++i) q[i] = p[i];
            bool z = next(g) % 2 == 0;
            for (uint256 i; i < 30; ++i) q[ins + i] = z ? bytes1(0) : bytes1(uint8(next(g)));
            for (uint256 i = ins; i < p.length; ++i) q[i + 30] = p[i];
            return q;
        } else if (k == 5) {
            // trailing bytes after the whole opening
            return bytes.concat(p, abi.encodePacked(next(g), next(g)));
        } else if (k == 6) {
            // truncate by 1..31 (or 32..61)
            uint256 cut = 1 + next(g) % (next(g) % 3 == 0 ? 61 : 31);
            if (cut > p.length) cut = p.length;
            assembly ("memory-safe") { mstore(p, sub(mload(p), cut)) }
        } else if (k == 7) {
            // index edits
            uint256 n = c.indices.length;
            uint256 i = next(g) % n;
            uint256 r = next(g) % 8;
            uint256 lim = 1 << c.height;
            if (r == 0) c.indices[i] = lim;
            else if (r == 1) c.indices[i] = lim + next(g) % 7;
            else if (r == 2) c.indices[i] = type(uint256).max - next(g) % 3;
            else if (r == 3) c.indices[i] = (c.indices[i] | (uint256(1) << (240 + next(g) % 16)));
            else if (r == 4) c.indices[i] = c.indices[next(g) % n]; // duplicate (may change unique set)
            else if (r == 5) c.indices[i] = c.indices[i] ^ 1; // sibling
            else if (r == 6) {
                // shuffle (same set)
                uint256 j = next(g) % n;
                (c.indices[i], c.indices[j]) = (c.indices[j], c.indices[i]);
            } else c.indices[i] = next(g) % lim;
        } else if (k == 8) {
            unchecked {
            uint256 r = next(g) % 10;
            if (r == 0) c.height += 1;
            else if (r == 1 && c.height > 0) c.height -= 1;
            else if (r == 2) c.height = 31 + next(g) % 3;
            else if (r == 3) c.scalars += 1;
            else if (r == 4 && c.scalars > 0) c.scalars -= 1;
            else if (r == 5) c.scalars = pick(g, [uint256(1) << 254, (uint256(1) << 255) + 1, type(uint256).max, uint256(1) << 62, (type(uint256).max / 4) + 1, uint256(1) << 128]);
            else if (r == 6) c.offset = pick(g, [p.length, p.length + 1, type(uint256).max, type(uint256).max - 31, uint256(1) << 255, uint256(1) << 64]);
            else if (r == 7) c.offset += 1;
            else if (r == 8 && c.offset > 0) c.offset -= 1;
            else c.scalars = c.scalars * 2 + 1;
            }
        } else if (k == 9) {
            uint256 r = next(g) % 4;
            uint256 which = next(g) % 3;
            if (r == 0) c.roots[which] = bytes32(uint256(c.roots[which]) | (1 + next(g) % 0xffff));
            else if (r == 1) c.roots[which] = bytes32(uint256(c.roots[which]) ^ (uint256(1) << (16 + next(g) % 240)));
            else if (r == 2) (c.roots[0], c.roots[1]) = (c.roots[1], c.roots[0]);
            else c.roots[which] = bytes32(0);
        } else if (k == 10) {
            if (p.length == 0) return p;
            uint256 at = next(g) % p.length;
            p[at] = bytes1(uint8(p[at]) ^ uint8(1 + next(g) % 255));
        } else if (k == 11) {
            // swap two adjacent siblings
            if (b.sibLen < 60) return p;
            uint256 at = bstart + b.rowsLen + 30 * (next(g) % (b.sibLen / 30 - 1));
            for (uint256 q; q < 30; ++q) (p[at + q], p[at + 30 + q]) = (p[at + 30 + q], p[at + q]);
        } else if (k == 12) {
            // swap two rows
            uint256 u = b.sorted.length;
            if (u < 2 || b.rowsLen == 0) return p;
            uint256 rb = b.rowsLen / u;
            uint256 i = next(g) % (u - 1);
            uint256 at = bstart + rb * i;
            for (uint256 q; q < rb; ++q) (p[at + q], p[at + rb + q]) = (p[at + rb + q], p[at + q]);
        } else if (k == 13) {
            // swap two trees' batches (3-tree) or the two batches
            if (b.trees < 2) return p;
            uint256 a0 = b.prefix;
            uint256 a1 = b.prefix + b.batchLen;
            for (uint256 q; q < b.batchLen; ++q) (p[a0 + q], p[a1 + q]) = (p[a1 + q], p[a0 + q]);
        } else if (k == 14) {
            // set the final sibling's last bytes to zero then truncate those zero bytes away
            if (b.sibLen == 0) return p;
            uint256 z = 1 + next(g) % 30;
            uint256 end = b.prefix + b.trees * b.batchLen;
            if (end != p.length) return p;
            for (uint256 q; q < z; ++q) p[end - 1 - q] = 0;
            assembly ("memory-safe") { mstore(p, sub(mload(p), z)) }
        } else if (k == 15) {
            // drop all siblings of the last tree, or the whole last tree
            uint256 drop = next(g) % 2 == 0 ? b.sibLen : b.batchLen;
            if (drop > p.length) drop = p.length;
            assembly ("memory-safe") { mstore(p, sub(mload(p), drop)) }
        }
        return p;
    }

    function oneCase(uint256 seed) internal returns (bool ok, uint256 kind) {
        Rng memory g = Rng(seed);
        R4Shape memory c;
        c.mode = next(g) % 3;
        c.height = next(g) % 25;
        if (next(g) % 3 == 0) c.height = next(g) % 4;
        c.scalars = genScalars(g);
        c.indices = genIndices(g, c.height);
        uint256 prefixLen = next(g) % 3 == 0 ? next(g) % 70 : 0;
        c.offset = prefixLen;
        c.pre = next(g) % 32;
        uint256 trees = c.mode == 0 ? 1 : c.mode == 1 ? 2 : 3;
        // Sentinel-targeted scratch content: node + 1 of the largest live node at some level.
        uint256 big = maxOf(c.indices);
        c.fillMode = next(g) % 3;
        c.fill = c.fillMode == 1 ? (big >> (next(g) % (c.height + 1))) + 1 : big;
        if (c.fillMode == 1 && next(g) % 4 == 0) c.fill = next(g);
        uint256 vm_ = next(g) % 4;
        if (c.scalars >= 8 && next(g) % 3 == 0) vm_ = 16 + big + 1; // row word at the free pointer = big + 1
        Built memory b = build(g, trees, c.height, c.scalars, c.indices, prefixLen, vm_);
        c.roots = b.roots;
        bytes memory p = b.proof;
        kind = next(g) % KINDS;
        p = mutate(g, kind, c, b, p);
        if (next(g) % 5 == 0) p = mutate(g, next(g) % KINDS, c, b, p);
        (ok,) = callBoth(c, p, next(g) % 3, g);
    }

    function testFuzzDiff(uint256 seed) external {
        for (uint256 i; i < 10; ++i) {
            uint256 fp;
            assembly ("memory-safe") { fp := mload(0x40) }
            oneCase(uint256(keccak256(abi.encode(seed, i))));
            assembly ("memory-safe") { mstore(0x40, fp) }
        }
    }

    /// The builder produces valid openings and each mutation kind is exercised and (mostly) rejected.
    function testNonVacuous() external {
        uint256[KINDS] memory acc;
        uint256[KINDS] memory tot;
        uint256 n = full() ? 3000 : 300;
        for (uint256 i; i < n; ++i) {
            uint256 fp;
            assembly ("memory-safe") { fp := mload(0x40) }
            (bool ok, uint256 kind) = oneCase(uint256(keccak256(abi.encode("nv", i))));
            tot[kind]++;
            if (ok) acc[kind]++;
            assembly ("memory-safe") { mstore(0x40, fp) }
        }
        for (uint256 k; k < KINDS; ++k) {
            emit log_named_uint(string.concat("kind ", vm.toString(k), " total"), tot[k]);
            emit log_named_uint(string.concat("kind ", vm.toString(k), " accepted"), acc[k]);
        }
        // kind 0 has an extra mutation 20% of the time
        assertGt(acc[0] * 10, tot[0] * 7, "valid openings mostly accepted");
        assertGt(acc[5] * 10, tot[5] * 6, "trailing bytes accepted");
        assertLt(acc[2] * 10, tot[2] * 3, "sibling corruption rejected");
        assertLt(acc[1] * 10, tot[1] * 5, "non-canonical rejected");
    }

    // ------------------------------------------------------------------ exhaustive lanes

    /// Every lane of every row region for widths 0..90 and 1..3 unique rows (single, 3-tree),
    /// with each boundary value, including the last lane and lanes around unroll/word/tail edges.
    /// The exhaustive tests are scaled down unless MERKLE_AUDIT_FULL=1 (they need a large
    /// --gas-limit; see gas/audit/merkle_unit.sh), so the default suite stays fast.
    function full() internal view returns (bool) {
        return vm.envOr("MERKLE_AUDIT_FULL", uint256(0)) != 0;
    }
    // lanes(): covered by the original suite (gas/audit/merkle_unit.sh) and by residues() below.


    /// Every sibling position corrupted (every byte of every sibling) for a few shapes and modes.
    function testEverySiblingByte() external {
        for (uint256 mode; mode < 3; ++mode) {
            for (uint256 shape; shape < 4; ++shape) {
                if (!full() && shape > 1) continue;
                Rng memory g = Rng(mode * 100 + shape);
                uint256 height = [uint256(1), 3, 6, 9][shape];
                uint256[] memory idx = genIndices(g, height);
                uint256 trees = mode + 1;
                Built memory b = build(g, trees, height, 3 + shape, idx, shape * 7, 0);
                R4Shape memory c;
                c.mode = mode;
                c.offset = shape * 7;
                c.scalars = 3 + shape;
                c.height = height;
                c.indices = idx;
                c.roots = b.roots;
                (bool ok,) = callBoth(c, b.proof, 0, g);
                require(ok, "valid rejected");
                for (uint256 t; t < trees; ++t) {
                    for (uint256 k; k < b.sibLen; ++k) {
                        uint256 fq;
                        assembly ("memory-safe") { fq := mload(0x40) }
                        bytes memory p = bytes.concat(b.proof);
                        uint256 at = c.offset + t * b.batchLen + b.rowsLen + k;
                        p[at] = bytes1(uint8(p[at]) ^ uint8(1 << (k % 8)));
                        c.pre = k % 32;
                        (ok,) = callBoth(c, p, k % 3, g);
                        require(!ok, "corrupt sibling accepted");
                        assembly ("memory-safe") { mstore(0x40, fq) }
                    }
                }
            }
        }
    }

    function testHugeCount() external {
        R4Shape memory c;
        c.indices = new uint256[](65536);
        c.height = 3;
        c.scalars = 1;
        Rng memory g = Rng(1);
        for (uint256 mode; mode < 3; ++mode) {
            c.mode = mode;
            (bool ok,) = callBoth(c, new bytes(100), 0, g);
            require(!ok);
        }
        c.indices = new uint256[](0);
        for (uint256 mode; mode < 3; ++mode) {
            c.mode = mode;
            (bool ok,) = callBoth(c, new bytes(100), 0, g);
            require(!ok);
        }
    }

    // ================================================================== round-4 additions

    function crafted(uint256 lane, uint256 tv, uint256 v) internal pure returns (uint256) {
        if (lane < 6) return 0;
        if (lane == 6) return tv >> 24;
        if (lane == 7) return (tv & 0xffffff) << 8;
        return v;
    }

    function maxOf(uint256[] memory xs) internal pure returns (uint256 m) {
        for (uint256 i; i < xs.length; ++i) if (xs[i] > m) m = xs[i];
    }

    function shapeFor(uint256 mode, uint256 height, uint256 scalars, uint256[] memory idx, Built memory b)
        internal pure returns (R4Shape memory c)
    {
        c.mode = mode;
        c.height = height;
        c.scalars = scalars;
        c.indices = idx;
        c.roots = b.roots;
        c.offset = b.prefix;
    }

    function arr(uint256 a) internal pure returns (uint256[] memory x) { x = new uint256[](1); x[0] = a; }
    function arr(uint256 a, uint256 b2) internal pure returns (uint256[] memory x) { x = new uint256[](2); x[0] = a; x[1] = b2; }
    function arr(uint256 a, uint256 b2, uint256 c2) internal pure returns (uint256[] memory x) {
        x = new uint256[](3); x[0] = a; x[1] = b2; x[2] = c2;
    }

    /// Heights 0..30 at the index extremes (max index 2^h - 1, pairs ending at it, duplicates),
    /// valid and with a corrupted last sibling, every mode; heights >= 31 must revert identically.
    function testHeights() external {
        Rng memory g = Rng(0x4e16);
        for (uint256 h; h <= 33; ++h) {
            uint256 max = (1 << h) - 1;
            for (uint256 set; set < 6; ++set) {
                uint256[] memory idx;
                if (set == 0) idx = arr(max);
                else if (set == 1) idx = arr(0, max);
                else if (set == 2) idx = arr(max, max == 0 ? 0 : max - 1);
                else if (set == 3) idx = arr(max, max, max == 0 ? 0 : max - 1);
                else if (set == 4) idx = arr(max & ~uint256(1), max); // max is odd for h>0: pair
                else idx = arr(max & ~uint256(1), max & ~uint256(1), max >> 1); // last even, sibling absent
                for (uint256 mode; mode < 3; ++mode) {
                    uint256 fp;
                    assembly ("memory-safe") { fp := mload(0x40) }
                    uint256 scalars = 1 + (h + set) % 9;
                    Built memory b = build(g, mode + 1, h, scalars, idx, set % 2 == 0 ? 0 : 5, 0);
                    R4Shape memory c = shapeFor(mode, h, scalars, idx, b);
                    c.pre = (h + set + mode) % 32;
                    c.fillMode = 1;
                    c.fill = maxOf(idx) + 1;
                    (bool ok,) = callBoth(c, b.proof, h % 3, g);
                    require(ok == (h < 31), "height verdict");
                    if (b.sibLen != 0) {
                        bytes memory p = bytes.concat(b.proof);
                        p[b.prefix + b.rowsLen + b.sibLen - 1] ^= 0x01;
                        (ok,) = callBoth(c, p, 0, g);
                        require(!ok, "corrupt accepted");
                    }
                    assembly ("memory-safe") { mstore(0x40, fp) }
                }
            }
        }
        // Far beyond the bound (indices still below 2^h): junk proofs, must revert identically.
        uint256[4] memory hs = [uint256(64), 240, 255, 256];
        for (uint256 k; k < 4; ++k) {
            for (uint256 mode; mode < 3; ++mode) {
                R4Shape memory c;
                c.mode = mode;
                c.height = hs[k];
                c.scalars = 1;
                c.indices = arr(1 << 40, 0);
                (bool ok,) = callBoth(c, new bytes(4000), 0, g);
                require(!ok);
            }
        }
    }

    /// Engineered sentinel cases: the largest node even with its sibling absent / present, with and
    /// without duplicates (so the first-level sentinel slot is inside / at the end of the frontier
    /// allocation), scratch memory pre-filled with node + 1 of the last live entry of every level,
    /// and the last row crafted so the row hasher leaves big + 1 at the free pointer.
    function testSentinelCrafted() external {
        uint256 n = full() ? 1500 : 150;
        for (uint256 it; it < n; ++it) {
            uint256 fp;
            assembly ("memory-safe") { fp := mload(0x40) }
            Rng memory g = Rng(uint256(keccak256(abi.encode("sent", it))));
            uint256 h = 1 + next(g) % 14;
            uint256 lim = 1 << h;
            uint256 cnt = 1 + next(g) % 12;
            uint256[] memory idx = new uint256[](cnt);
            uint256 big = (next(g) % lim) & ~uint256(1); // even
            bool sib = next(g) % 2 == 0 && big + 1 < lim;
            for (uint256 i; i < cnt; ++i) {
                uint256 r = next(g) % 4;
                if (r == 0) idx[i] = big;
                else if (r == 1 && big > 0) idx[i] = big - 1;
                else idx[i] = next(g) % (big + 1);
            }
            idx[next(g) % cnt] = big;
            if (sib) idx[next(g) % cnt] = big + 1;
            uint256 top = maxOf(idx);
            uint256 scalars = [uint256(8), 9, 16, 1, 3, 17][next(g) % 6];
            for (uint256 mode; mode < 3; ++mode) {
                sentinelLevels(g, mode, h, scalars, idx, 0);
                sentinelLevels(g, mode, h, scalars, idx, 16 + maxOf(idx) + 1);
            }
            assembly ("memory-safe") { mstore(0x40, fp) }
        }
    }

    function sentinelLevels(Rng memory g, uint256 mode, uint256 h, uint256 scalars, uint256[] memory idx, uint256 vm_)
        internal
    {
        uint256 top = maxOf(idx);
        Built memory b = build(g, mode + 1, h, scalars, idx, 0, vm_);
        R4Shape memory c = shapeFor(mode, h, scalars, idx, b);
        for (uint256 l; l <= h + 1; ++l) {
            uint256 fq;
            assembly ("memory-safe") { fq := mload(0x40) }
            c.pre = 1 | (l % 2 == 0 ? 16 : 0) | ((l % 3) << 1);
            c.fillMode = l == h + 1 ? 2 : 1;
            c.fill = l == h + 1 ? top : (top >> l) + 1;
            (bool ok,) = callBoth(c, b.proof, l % 3, g);
            require(ok, "valid sentinel case rejected");
            assembly ("memory-safe") { mstore(0x40, fq) }
        }
    }

    function callSeq(R4Shape[] memory cs, bytes[] memory proofs) internal returns (bool ok) {
        uint256 m = cs[0].mode;
        bytes memory data = m == 0 ? abi.encodeCall(R4TargetBase.runSeq0, (cs, proofs))
            : m == 1 ? abi.encodeCall(R4TargetBase.runSeq1, (cs, proofs)) : abi.encodeCall(R4TargetBase.runSeq2, (cs, proofs));
        (bool okN, bytes memory rN) = address(nt).staticcall(data);
        (bool okO, bytes memory rO) = address(ot).staticcall(data);
        (bool okP, bytes memory rP) = address(pt).staticcall(data);
        cases++;
        if (okN != okO || okP != okO || keccak256(rN) != keccak256(rO) || keccak256(rP) != keccak256(rO)) {
            emit log_named_bytes("newRet", rN);
            emit log_named_bytes("origRet", rO);
            emit log_named_bytes("prevRet", rP);
            revert("SEQ DIVERGENCE");
        }
        return okO;
    }

    /// 3-4 openings of one mode per call frame with decreasing query counts and mixed heights, so each
    /// walk runs over scratch left by a longer one; the last one sometimes corrupted.
    function testSequences() external {
        uint256 n = full() ? 3000 : 200;
        uint256 accepted;
        for (uint256 it; it < n; ++it) {
            uint256 fp;
            assembly ("memory-safe") { fp := mload(0x40) }
            Rng memory g = Rng(uint256(keccak256(abi.encode("seq", it))));
            uint256 k = 3 + next(g) % 2;
            R4Shape[] memory cs = new R4Shape[](k);
            bytes[] memory proofs = new bytes[](k);
            uint256 cnt = 24 + next(g) % 40;
            for (uint256 j; j < k; ++j) {
                uint256 h = 1 + next(g) % 12;
                uint256 mode = it % 3;
                uint256 scalars = 1 + next(g) % 20;
                uint256[] memory idx = new uint256[](cnt);
                uint256 lim = 1 << h;
                uint256 anchor = next(g) % lim;
                for (uint256 i; i < cnt; ++i) {
                    uint256 r = next(g);
                    idx[i] = r % 3 == 0 ? (anchor + (r >> 8) % 4) % lim : (r >> 8) % lim;
                }
                Built memory b = build(g, mode + 1, h, scalars, idx, 0, next(g) % 4);
                cs[j] = shapeFor(mode, h, scalars, idx, b);
                cs[j].pre = next(g) % 4 == 0 ? 1 : 0;
                cs[j].fillMode = 1 + next(g) % 2;
                cs[j].fill = cs[j].fillMode == 1 ? (maxOf(idx) >> (next(g) % (h + 1))) + 1 : maxOf(idx);
                proofs[j] = b.proof;
                if (j == k - 1 && next(g) % 3 == 0 && b.sibLen != 0) {
                    proofs[j][b.rowsLen + next(g) % b.sibLen] ^= 0x10;
                }
                cnt = 1 + cnt / (2 + next(g) % 3);
            }
            if (callSeq(cs, proofs)) accepted++;
            assembly ("memory-safe") { mstore(0x40, fp) }
        }
        emit log_named_uint("sequences accepted", accepted);
        assertGt(accepted * 10, n * 5);
    }

    /// Every word over a 3-letter alphabet of length 1..7 (all permutations of all multisets of
    /// <= 7 queries over 3 distinct indices); the row maps (dedup choice per query) must match.
    function testSortPermutations() external {
        uint256 total;
        for (uint256 a; a < 3; ++a) {
            if (!full() && a > 0) continue;
            for (uint256 len = 1; len <= 7; ++len) {
                for (uint256 w; w < 3 ** len; ++w) {
                    permCase(a, len, w);
                    total++;
                }
            }
        }
        emit log_named_uint("permutation cases", total);
    }

    function permCase(uint256 a, uint256 len, uint256 w) internal {
        uint256[3][3] memory alph = [[uint256(4), 5, 9], [uint256(15), 0, 14], [uint256(7), 6, 8]];
        uint256 fp;
        assembly ("memory-safe") { fp := mload(0x40) }
        uint256[] memory idx = new uint256[](len);
        uint256 x = w;
        for (uint256 i; i < len; ++i) {
            idx[i] = alph[a][x % 3];
            x /= 3;
        }
        Rng memory g = Rng(w * 31 + len);
        uint256 mode = (w + len + a) % 3;
        Built memory b = build(g, mode + 1, 4, 2, idx, 0, 0);
        R4Shape memory c = shapeFor(mode, 4, 2, idx, b);
        c.pre = w % 32;
        (bool ok,) = callBoth(c, b.proof, 0, g);
        require(ok, "perm rejected");
        assembly ("memory-safe") { mstore(0x40, fp) }
    }

    // Literal copies of the pre-change (insertion) and post-change (binary search + mcopy) sorts.
    function sortOld(uint256[] memory src) internal pure returns (uint256[] memory outKeys) {
        outKeys = new uint256[](src.length);
        assembly ("memory-safe") {
            let base := add(outKeys, 32)
            let source := add(src, 32)
            let count_ := mload(src)
            mstore(base, shl(16, mload(source)))
            for { let i := 1 } lt(i, count_) { i := add(i, 1) } {
                let key := or(shl(16, mload(add(source, shl(5, i)))), i)
                let slot := add(base, shl(5, i))
                for { } gt(slot, base) { slot := sub(slot, 32) } {
                    let previous := mload(sub(slot, 32))
                    if lt(previous, key) { break }
                    mstore(slot, previous)
                }
                mstore(slot, key)
            }
        }
    }

    function sortNew(uint256[] memory src) internal pure returns (uint256[] memory outKeys) {
        outKeys = new uint256[](src.length);
        assembly ("memory-safe") {
            let base := add(outKeys, 32)
            let source := add(src, 32)
            let count_ := mload(src)
            mstore(base, shl(16, mload(source)))
            for { let i := 1 } lt(i, count_) { i := add(i, 1) } {
                let key := or(shl(16, mload(add(source, shl(5, i)))), i)
                let end := add(base, shl(5, i))
                let lo := base
                for { let hi := end } lt(lo, hi) { } {
                    let mid := add(lo, shl(5, shr(6, sub(hi, lo))))
                    switch lt(mload(mid), key)
                    case 0 { hi := mid }
                    default { lo := add(mid, 32) }
                }
                mcopy(add(lo, 32), lo, sub(end, lo))
                mstore(lo, key)
            }
        }
    }

    /// Direct key-array comparison of the two sorts (values with bits >= 2^240, collisions).
    function testSortKeysDirect() external {
        uint256 n = full() ? 4000 : 400;
        for (uint256 it; it < n; ++it) {
            uint256 fp;
            assembly ("memory-safe") { fp := mload(0x40) }
            Rng memory g = Rng(uint256(keccak256(abi.encode("sk", it))));
            uint256 len = 1 + next(g) % (it % 10 == 0 ? 600 : 40);
            uint256[] memory v = new uint256[](len);
            uint256 sp = 1 + next(g) % 8;
            for (uint256 i; i < len; ++i) {
                uint256 r = next(g);
                v[i] = r % 4 == 0 ? r : r % 4 == 1 ? ((r >> 8) % sp) | (uint256(r % 3) << 240) : (r >> 8) % (sp * 3);
            }
            assertEq(keccak256(abi.encode(sortOld(v))), keccak256(abi.encode(sortNew(v))));
            assembly ("memory-safe") { mstore(0x40, fp) }
        }
    }

    /// LEAF_SCALAR: total scalar counts 0..300 (every residue mod 128 scalars = 16 words, and
    /// mod 8), a bad value at every lane, single tree; three trees for totals 0..150.
    function residues(uint256 tMin, uint256 tMax, uint256 mode) internal {
        uint256[3] memory vs = [P - 1, P, uint256(0xffffffff)];
        for (uint256 total = tMin; total <= tMax; ++total) {
            if (!full() && total % 37 != 5) continue;
            uint256 fp;
            assembly ("memory-safe") { fp := mload(0x40) }
            Rng memory g = Rng(total * 7 + mode);
            uint256[] memory idx = arr(2);
            uint256 trees = mode + 1;
            Built memory b = build(g, trees, 2, total, idx, 0, 1);
            R4Shape memory c = shapeFor(mode, 2, total, idx, b);
            for (uint256 t; t < trees; ++t) {
                for (uint256 lane; lane < total; ++lane) {
                    for (uint256 vi; vi < 3; ++vi) {
                        if (vi == 0 && lane % 16 != 3) continue;
                        uint256 fq;
                        assembly ("memory-safe") { fq := mload(0x40) }
                        bytes memory p = bytes.concat(b.proof);
                        uint256 at = t * b.batchLen + 4 * lane;
                        for (uint256 q; q < 4; ++q) p[at + q] = bytes1(uint8(vs[vi] >> (24 - 8 * q)));
                        (bool ok,) = callBoth(c, p, (lane + vi) % 3, g);
                        require(ok == (vi == 0), "lane verdict");
                        assembly ("memory-safe") { mstore(0x40, fq) }
                    }
                }
            }
            assembly ("memory-safe") { mstore(0x40, fp) }
        }
    }

    function testResiduesSingleA() external { residues(0, 150, 0); }
    function testResiduesSingleB() external { residues(151, 300, 0); }
    function testResiduesThree() external { residues(0, 150, 2); }
}
