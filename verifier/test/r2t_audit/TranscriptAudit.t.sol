// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test, console2 } from "forge-std/Test.sol";
import { StepNew } from "./StepNew.sol";
import { StepOrig } from "./StepOrig.sol";

/// Independent audit of commit 1734713 (transcript): per-operation differential of src against
/// a byte-identical copy of HEAD~1 (orig/), each side carrying its own state, after every op
/// comparing success, return/revert data, outputs, inputLen, capacity, pending bytes, output
/// block, cursor, offset; canary after the buffer, layout, and an independent model of
/// sampleBase that also counts rejection events by (pending coefficient, cursor).
contract TranscriptAuditTest is Test {
    uint256 constant P = 0x7f000001;
    StepNew nw;
    StepOrig og;
    uint256 rng;

    struct S {
        bytes buf;
        uint256[4] st; // inputLen, outputBlock, outputIndex, offset
    }

    struct Op {
        uint256 op;
        uint256 a;
        uint256 b;
        uint256[] vals;
    }

    // statistics
    uint256 public nOps;
    uint256 public nOk;
    uint256 public nRevert;
    uint256 public nStale; // bytes past inputLen differ (never hashed; informational)
    uint256 public nLanes; // candidates drawn by sampleBase in the model
    uint256 public nRej; // of which rejected
    uint256 public maxFmpDiff;
    mapping(uint256 => uint256) public rej; // (pending << 8 | cursorBucket) -> count
    mapping(uint256 => uint256) public opCount;

    /// AUDIT_FULL=1 (with --gas-limit 9000000000000000000) runs the full audit sizes; the default
    /// is a reduced subset that fits the default test gas limit of the full suite.
    function _full() internal view returns (bool) {
        return vm.envOr("AUDIT_FULL", uint256(0)) != 0;
    }

    function setUp() external {
        nw = new StepNew();
        og = new StepOrig();
    }

    // ------------------------------------------------------------------ random
    function _r() internal returns (uint256) {
        rng = uint256(keccak256(abi.encode(rng)));
        return rng;
    }

    function _p(uint256 n) internal returns (uint256) {
        return _r() % n;
    }

    function _edgeLane() internal returns (uint256) {
        uint256[14] memory e = [
            uint256(0), 1, P - 1, P, P + 1, 0x7fffffff, 0x80000000, 0x80000000 | (P - 1),
            0x80000000 | P, 0xfeffffff, 0xff000000, 0xff000001, 0xfffffffe, 0xffffffff
        ];
        return e[_p(14)];
    }

    function _edgeValue() internal returns (uint256) {
        uint256 k = _p(8);
        if (k == 0) return 1 << 32;
        if (k == 1) return type(uint256).max;
        if (k == 2) return (P - 1) | (1 << 40);
        if (k == 3) return 1 << 255;
        if (k == 4) return (1 << 32) | 5;
        return _edgeLane();
    }

    function _block() internal returns (bytes32) {
        if (_p(2) == 0) return bytes32(_r());
        uint256 b;
        for (uint256 k; k < 8; ++k) b = (b << 32) | (_p(2) == 0 ? _edgeLane() : _r() & 0xffffffff);
        return bytes32(b);
    }

    function _putLe(bytes memory t, uint256 at, uint256 v) internal pure {
        for (uint256 k; k < 4; ++k) t[at + k] = bytes1(uint8(v >> (8 * k)));
    }

    function _randState(uint256 tlen) internal returns (S memory s) {
        uint256 cap;
        uint256 k = _p(8);
        if (k == 0) cap = 0;
        else if (k == 1) cap = 64;
        else if (k == 2) cap = [uint256(1), 31, 32, 33, 63, 65, 96, 128][_p(8)];
        else cap = _p(200);
        s.buf = new bytes(cap);
        for (uint256 i; i < cap; ++i) s.buf[i] = bytes1(uint8(_r()));
        s.st[0] = _p(3) == 0 ? cap : _p(cap + 1);
        // trimmed like the ExecutionClaims hand-off: capacity = inputLen rounded up to 32
        if (_p(4) == 0) {
            uint256 rounded = (s.st[0] + 31) & ~uint256(31);
            if (rounded < cap) assembly ("memory-safe") { mstore(mload(s), rounded) }
        }
        s.st[1] = uint256(_block());
        uint256 j = _p(4);
        if (j == 0) s.st[2] = 4 * _p(9);
        else if (j == 1) s.st[2] = _p(41);
        else if (j == 2) s.st[2] = [uint256(0), 32, 36, 33, type(uint256).max, type(uint256).max - 3, 1 << 128, 2][_p(8)];
        else s.st[2] = 4 * _p(9);
        uint256 om = _p(8);
        s.st[3] = om < 5 ? 0 : om == 5 ? _p(tlen + 40) : om == 6 ? type(uint256).max - _p(64) : (1 << 64) - _p(64);
    }

    // ------------------------------------------------------------------ model of sampleBase (HEAD~1 semantics)
    struct M {
        bytes pend;
        bytes32 blk;
        uint256 idx;
    }

    function _mU32(M memory m) internal pure returns (uint256 v, uint256 old) {
        if (m.idx == 0) {
            m.blk = keccak256(m.pend);
            m.pend = abi.encodePacked(m.blk);
            m.idx = 32;
        }
        old = m.idx;
        unchecked {
            m.idx = old - 4;
            uint256 sh = ((32 - old) & 0xff) << 3;
            v = (uint256(m.blk) >> sh) & 0xffffffff;
        }
    }

    function _mBase(M memory m, uint256 pending) internal returns (uint256) {
        while (true) {
            (uint256 v, uint256 old) = _mU32(m);
            v &= 0x7fffffff;
            ++nLanes;
            if (v < P) return v;
            ++nRej;
            ++rej[(pending << 8) | (old <= 32 ? old : 33)];
        }
        return 0;
    }

    function _mExt5(M memory m) internal returns (uint256 x) {
        for (uint256 i; i < 5; ++i) x = (x << 32) | _mBase(m, 5 - i);
        x <<= 96;
    }

    function _model(S memory s) internal pure returns (M memory m) {
        uint256 len = s.st[0];
        bytes memory b = s.buf;
        bytes memory pend = new bytes(len);
        for (uint256 i; i < len; ++i) pend[i] = b[i];
        m.pend = pend;
        m.blk = bytes32(s.st[1]);
        m.idx = s.st[2];
    }

    // ------------------------------------------------------------------ one differential step
    function _call(address r, S memory s, Op memory o, bytes memory t) internal returns (bool ok, bytes memory ret) {
        (ok, ret) = r.call{ gas: 10_000_000 }(abi.encodeCall(StepNew.step, (s.buf, s.st, o.op, o.a, o.b, o.vals, t)));
    }

    function _eqPrefix(bytes memory x, bytes memory y, uint256 n) internal pure returns (bool) {
        if (x.length < n || y.length < n) return false;
        bytes32 hx;
        bytes32 hy;
        assembly ("memory-safe") {
            hx := keccak256(add(x, 0x20), n)
            hy := keccak256(add(y, 0x20), n)
        }
        return hx == hy;
    }

    /// Runs `o` on both sides; on success each side's state advances. Returns success.
    function _step(S memory sn, S memory so, Op memory o, bytes memory t) internal returns (bool) {
        ++nOps;
        ++opCount[o.op];
        // model for the sampling ops, from the (common) pre-state
        bool modeled = (o.op == 6 || o.op == 7 || o.op == 10 || o.op == 15) && so.st[0] <= so.buf.length;
        bytes memory expect;
        if (modeled) {
            M memory m = _model(so);
            if (o.op == 6) {
                expect = abi.encode(_mExt5(m));
            } else if (o.op == 7) {
                uint256[] memory xs = new uint256[](o.a);
                for (uint256 i; i < o.a; ++i) xs[i] = _mExt5(m);
                expect = abi.encode(xs);
            } else if (o.op == 10) {
                expect = abi.encode(_mBase(m, 1));
            } else {
                uint256[5] memory c5;
                for (uint256 i; i < 5; ++i) c5[i] = _mBase(m, 5 - i);
                expect = abi.encode(c5);
            }
        }
        (bool okN, bytes memory rN) = _call(address(nw), sn, o, t);
        (bool okO, bytes memory rO) = _call(address(og), so, o, t);
        if (okN != okO || (!okO && keccak256(rN) != keccak256(rO))) {
            console2.log("op", o.op, o.a);
            console2.log("state len/idx", so.st[0], so.st[2]);
            console2.logBytes(rN);
            console2.logBytes(rO);
        }
        assertEq(okN, okO, "success differs");
        if (!okO) {
            assertEq(rN, rO, "revert data differs");
            ++nRevert;
            return false;
        }
        ++nOk;
        _compare(_dec(rN), _dec(rO), modeled, expect, sn, so);
        return true;
    }

    struct R {
        bytes res;
        bytes buf;
        uint256[4] st;
        uint256 flags;
        uint256 fmp;
    }

    function _dec(bytes memory r) internal pure returns (R memory x) {
        bytes memory inner = abi.decode(r, (bytes));
        (x.res, x.buf, x.st, x.flags, x.fmp) = abi.decode(inner, (bytes, bytes, uint256[4], uint256, uint256));
    }

    function _compare(R memory n, R memory o, bool modeled, bytes memory expect, S memory sn, S memory so) internal {
        assertEq(n.res, o.res, "outputs differ");
        if (modeled) assertEq(o.res, expect, "model differs from orig");
        assertEq(n.flags, 0, "new: canary/layout violation");
        assertEq(o.flags, 0, "orig: canary/layout violation");
        for (uint256 i; i < 4; ++i) assertEq(n.st[i], o.st[i], "state word differs");
        assertEq(n.buf.length, o.buf.length, "capacity differs");
        if (o.st[0] <= o.buf.length) {
            assertTrue(_eqPrefix(n.buf, o.buf, o.st[0]), "pending input differs");
            // what the ExecutionClaims hand-off carries: the buffer cut to inputLen rounded to 32
            uint256 handed = (o.st[0] + 31) & ~uint256(31);
            if (handed > o.buf.length) handed = o.buf.length;
            assertTrue(_eqPrefix(n.buf, o.buf, handed), "hand-off bytes differ");
            if (keccak256(n.buf) != keccak256(o.buf)) ++nStale;
        } else {
            assertEq(n.buf, o.buf, "buffer differs");
        }
        uint256 d = n.fmp > o.fmp ? n.fmp - o.fmp : o.fmp - n.fmp;
        if (d > maxFmpDiff) maxFmpDiff = d;
        sn.buf = n.buf;
        sn.st = n.st;
        so.buf = o.buf;
        so.st = o.st;
    }

    // ------------------------------------------------------------------ random sequences
    function _count(bool ext) internal returns (uint256) {
        uint256 k = _p(24);
        if (k == 0) return ext ? 13 : 64;
        if (k == 1) return [uint256(1) << 64, 1 << 255, type(uint256).max / 5 + 1, type(uint256).max, uint256(1 << 64) / 5][_p(5)];
        return _p(ext ? 7 : 20);
    }

    function _randOp(bytes memory t, uint256 tlen) internal returns (Op memory o, bytes memory t2) {
        t2 = t;
        uint256 k = _p(40);
        if (k < 10) o.op = 6;
        else if (k < 13) o.op = 7;
        else if (k < 16) o.op = 8;
        else if (k < 18) o.op = 10;
        else if (k < 20) o.op = 15;
        else if (k < 22) o.op = 17;
        else if (k < 24) o.op = 3;
        else if (k < 26) o.op = 5;
        else if (k < 27) o.op = 4;
        else if (k < 28) o.op = 11;
        else if (k < 30) o.op = 0;
        else if (k < 32) o.op = 1;
        else if (k < 33) o.op = 2;
        else if (k < 34) o.op = 9;
        else if (k < 35) o.op = 12;
        else if (k < 36) o.op = 13;
        else if (k < 37) o.op = 14;
        else if (k < 38) o.op = 16;
        else if (k < 39) o.op = 18;
        else o.op = 3;
        uint256 scalars;
        if (o.op == 0) { o.a = _count(true); scalars = o.a < 64 ? 5 * o.a : 0; }
        else if (o.op == 1) { o.a = _count(false); scalars = o.a < 64 ? o.a : 0; }
        else if (o.op == 2) scalars = 5;
        else if (o.op == 9) { o.a = _p(3) == 0 ? 0 : _p(4); scalars = o.a == 0 ? 0 : 1; }
        else if (o.op == 7) o.a = _p(8);
        else if (o.op == 8) o.a = _p(8) == 0 ? _r() % 300 : _p(32);
        else if (o.op == 17) o.a = _p(40);
        else if (o.op == 18) { o.a = _p(4); o.b = _p(2) == 0 ? _r() % P : _edgeValue(); }
        else if (o.op == 11) o.a = _p(4) == 0 ? _edgeValue() : _r() % P;
        else if (o.op == 14) {
            o.a = _p(5) == 0 ? _r() : _p(tlen + 8);
            o.b = _p(5) == 0 ? [uint256(type(uint256).max), 1 << 64, 0][_p(3)] : _p(80);
        } else if (o.op == 16) o.a = _r();
        if (o.op == 3 || o.op == 4 || o.op == 13) {
            uint256[10] memory lens = [uint256(0), 1, 7, 8, 9, 15, 16, 17, 33, 300];
            uint256 n = o.op != 3 ? 8 : _p(2) == 0 ? lens[_p(10)] : _p(40);
            o.vals = new uint256[](n);
            for (uint256 i; i < n; ++i) o.vals[i] = _r() % P;
            if (n != 0 && _p(5) == 0) o.vals[_p(n)] = _edgeValue();
            if (n != 0 && _p(10) == 0) o.vals[_p(n)] = _edgeValue();
        } else {
            o.vals = new uint256[](0);
        }
        if (scalars != 0) {
            uint256 at = t.length;
            t2 = bytes.concat(t, new bytes(((scalars + 7) / 8) * 32));
            for (uint256 i; i < scalars; ++i) _putLe(t2, at + 4 * i, _r() % P);
            if (_p(12) == 0) _putLe(t2, at + 4 * _p(((scalars + 7) / 8) * 8), _edgeLane());
            if (_p(30) == 0) t2[at + _p(t2.length - at)] = bytes1(uint8(1 + _p(255)));
        }
    }

    function runSeq(uint256 seed, uint256 maxOps) external {
        rng = seed;
        uint256 n = 1 + _p(maxOps);
        Op[] memory ops = new Op[](n);
        bytes memory t = new bytes(0);
        for (uint256 i; i < n; ++i) (ops[i], t) = _randOp(t, t.length);
        if (_p(6) == 0 && t.length != 0) assembly ("memory-safe") { mstore(t, sub(mload(t), 1)) }
        S memory s0;
        if (_p(3) == 0) {
            s0.buf = new bytes(0);
        } else {
            s0 = _randState(t.length);
        }
        S memory sn = S(s0.buf, s0.st);
        S memory so = S(bytes.concat(s0.buf), s0.st);
        // always start from a reachable state too: initialize first half the time
        if (_p(2) == 0) {
            Op memory init;
            init.op = 13;
            init.vals = new uint256[](8);
            for (uint256 i; i < 8; ++i) init.vals[i] = _r() % P;
            _step(sn, so, init, t);
        }
        for (uint256 i; i < n; ++i) {
            S memory bn = S(sn.buf, sn.st);
            S memory bo = S(so.buf, so.st);
            if (!_step(sn, so, ops[i], t)) {
                sn.buf = bn.buf; sn.st = bn.st; so.buf = bo.buf; so.st = bo.st;
            }
            // occasionally emulate the cross-contract hand-off: trim to inputLen rounded to 32
            if (_p(10) == 0 && sn.st[0] <= sn.buf.length) {
                uint256 rounded = (sn.st[0] + 31) & ~uint256(31);
                if (rounded < sn.buf.length) {
                    bytes memory x = sn.buf;
                    bytes memory y = so.buf;
                    assembly ("memory-safe") { mstore(x, rounded) mstore(y, rounded) }
                    // pending bytes equal; stale tail inside the last word may differ: copy orig's
                    for (uint256 j = sn.st[0]; j < rounded; ++j) x[j] = y[j];
                }
            }
        }
    }

    function _report(string memory tag) internal view {
        console2.log(tag);
        console2.log("ops", nOps, "ok", nOk);
        console2.log("reverts", nRevert, "staleTailDiffs", nStale);
        console2.log("model lanes", nLanes, "rejected", nRej);
        console2.log("maxFmpDiff", maxFmpDiff);
        for (uint256 p = 1; p <= 5; ++p) {
            uint256 tot;
            uint256 cells;
            for (uint256 c; c <= 33; ++c) {
                uint256 x = rej[(p << 8) | c];
                tot += x;
                if (x != 0) ++cells;
            }
            console2.log("rejections at pending/cursor cells hit", p, tot, cells);
        }
    }

    function testRandomSequences() external {
        uint256 n = vm.envOr("AUDIT_SEQS", _full() ? uint256(3000) : 15);
        uint256 base = vm.envOr("AUDIT_SEED", uint256(1));
        for (uint256 i; i < n; ++i) this.runSeq(uint256(keccak256(abi.encode("seq", base, i))), 200);
        _report("random sequences");
    }

    // ------------------------------------------------------------------ bulk sampling (rejections)
    function runBulk(uint256 seed, uint256 steps) external {
        rng = seed;
        S memory s0 = _p(2) == 0 ? _randState(0) : S(new bytes(64), [uint256(_p(65)), _r(), 4 * _p(9), 0]);
        if (s0.st[0] > s0.buf.length) s0.st[0] = s0.buf.length;
        S memory sn = S(s0.buf, s0.st);
        S memory so = S(bytes.concat(s0.buf), s0.st);
        for (uint256 i; i < steps; ++i) {
            Op memory o;
            uint256 k = _p(16);
            if (k == 0) { o.op = 8; o.a = 1 + _p(30); }
            else if (k == 1) { o.op = 10; }
            else if (k == 2) { o.op = 5; }
            else { o.op = 7; o.a = 64; }
            o.vals = new uint256[](0);
            assertTrue(_step(sn, so, o, ""));
        }
    }

    function testBulkSampling() external {
        uint256 n = vm.envOr("AUDIT_BULK", _full() ? uint256(160) : 2);
        for (uint256 i; i < n; ++i) this.runBulk(uint256(keccak256(abi.encode("bulk", i))), 50);
        _report("bulk sampling");
    }

    // ------------------------------------------------------------------ crafted blocks
    /// Every cursor 0..40, every subset of the 8 lanes rejected, two samples (crossing a flush).
    function runCrafted(uint256 idx) external {
        for (uint256 mask; mask < 256; ++mask) {
            rng = uint256(keccak256(abi.encode("craft", idx, mask)));
            uint256 b;
            for (uint256 k; k < 8; ++k) {
                uint256 lane;
                if ((mask >> k) & 1 == 1) {
                    lane = [uint256(P), P + 1, 0x7fffffff, 0xffffffff, 0x80000000 | P, 0xff000001, 0xfeffffff | 0x80000000, P + 0x7fff][_p(8)];
                    if (lane == (0xfeffffff | 0x80000000)) lane = 0xff7fffff; // masked: 0x7f7fffff >= p
                } else {
                    lane = [uint256(0), 1, P - 1, 0x80000000, 0x80000000 | (P - 1), 0xfeffffff, _r() % P, P - 2][_p(8)];
                }
                b |= lane << (32 * k);
            }
            uint256 cap = [uint256(0), 32, 64, 96][_p(4)];
            S memory s0 = S(new bytes(cap), [_p(cap + 1), b, idx, 0]);
            for (uint256 i; i < cap; ++i) s0.buf[i] = bytes1(uint8(_r()));
            S memory sn = S(s0.buf, s0.st);
            S memory so = S(bytes.concat(s0.buf), s0.st);
            Op memory o;
            o.vals = new uint256[](0);
            o.op = 6;
            _step(sn, so, o, "");
            o.op = _p(2) == 0 ? 6 : 15;
            _step(sn, so, o, "");
            o.op = 8;
            o.a = 1 + _p(30);
            _step(sn, so, o, "");
            o.op = 6;
            _step(sn, so, o, "");
        }
    }

    function testCraftedBlocks() external {
        for (uint256 idx; idx <= 40; idx += _full() ? 1 : 27) this.runCrafted(idx);
        _report("crafted blocks");
    }

    // ------------------------------------------------------------------ cursor x pending sweep
    function runCursorPending(uint256 idx) external {
        for (uint256 len; len <= 70; ++len) {
            for (uint256 v; v < 3; ++v) {
                rng = uint256(keccak256(abi.encode("cp", idx, len, v)));
                uint256 cap = v == 0 ? len : v == 1 ? (len + 31) & ~uint256(31) : 64 + len;
                S memory s0 = S(new bytes(cap), [len, uint256(_block()), idx, 0]);
                for (uint256 i; i < cap; ++i) s0.buf[i] = bytes1(uint8(_r()));
                S memory sn = S(s0.buf, s0.st);
                S memory so = S(bytes.concat(s0.buf), s0.st);
                Op memory o;
                o.vals = new uint256[](0);
                o.op = 6;
                _step(sn, so, o, "");
                o.op = 7;
                o.a = 1 + _p(4);
                _step(sn, so, o, "");
                o.op = 8;
                o.a = _p(31);
                _step(sn, so, o, "");
                o.op = [uint256(5), 3, 4, 16][_p(4)];
                o.vals = new uint256[](_p(20));
                for (uint256 i; i < o.vals.length; ++i) o.vals[i] = _r() % P;
                o.a = _r();
                _step(sn, so, o, "");
                o.op = 6;
                _step(sn, so, o, "");
            }
        }
    }

    function testCursorPendingSweep() external {
        for (uint256 idx; idx <= 40; idx += _full() ? 1 : 31) this.runCursorPending(idx);
        this.runCursorPending(type(uint256).max);
        this.runCursorPending(type(uint256).max - 3);
        _report("cursor x pending sweep");
    }

    // ------------------------------------------------------------------ observe sweep: pending x capacity x count
    function runObserve(uint256 len) external {
        for (uint256 cv; cv < 5; ++cv) {
            uint256 cap = cv == 0 ? len : cv == 1 ? (len + 31) & ~uint256(31) : cv == 2 ? ((len + 31) & ~uint256(31)) + 32 : cv == 3 ? 64 : len + 28;
            if (cap < len) continue;
            for (uint256 count; count <= 20; ++count) {
                rng = uint256(keccak256(abi.encode("obs", len, cv, count)));
                S memory s0 = S(new bytes(cap), [len, _r(), 4 * _p(9), 0]);
                for (uint256 i; i < cap; ++i) s0.buf[i] = bytes1(uint8(_r()));
                S memory sn = S(s0.buf, s0.st);
                S memory so = S(bytes.concat(s0.buf), s0.st);
                Op memory o;
                o.op = 3;
                o.vals = new uint256[](count);
                for (uint256 i; i < count; ++i) o.vals[i] = _r() % P;
                if (count != 0 && _p(3) == 0) o.vals[_p(count)] = _edgeValue();
                _step(sn, so, o, "");
                o.op = [uint256(5), 4, 13, 6][_p(4)];
                _step(sn, so, o, "");
                bytes memory t = new bytes(80);
                for (uint256 i; i < 80; ++i) t[i] = bytes1(uint8(_r()));
                o.op = 14;
                o.a = _p(10);
                o.b = count * 3;
                _step(sn, so, o, t);
                o.op = 3;
                _step(sn, so, o, t);
                o.op = 6;
                _step(sn, so, o, t);
            }
        }
    }

    function testObserveSweep() external {
        for (uint256 len; len <= 70; len += _full() ? 1 : 33) this.runObserve(len);
        _report("observe sweep");
    }

    // ------------------------------------------------------------------ range checks of reads and observes
    function runRange(uint256 lanePos, uint256 vi) external {
        uint256[10] memory vs = [uint256(0), 1, P - 1, P, P + 1, 0x7fffffff, 0x80000000, 0xff000000, 0xff000001, 0xffffffff];
        uint256 v = vs[vi];
        for (uint256 rep; rep < 6; ++rep) {
            rng = uint256(keccak256(abi.encode("range", lanePos, vi, rep)));
            // up to 4 extension elements = 20 scalars, padded to 24
            uint256 count = 1 + lanePos / 5 + _p(4 - lanePos / 5);
            bytes memory t = new bytes(96 + 32);
            for (uint256 k; k < 5 * count; ++k) _putLe(t, 4 * k, _r() % P);
            _putLe(t, 4 * lanePos, v);
            if (rep >= 3) {
                // more violations: another lane, maybe nonzero padding
                _putLe(t, 4 * _p(5 * count), [uint256(P), 0xffffffff, 0x80000000, P - 1][_p(4)]);
                if (_p(2) == 0) {
                    uint256 padStart = 20 * count;
                    uint256 padEnd = ((5 * count + 7) / 8) * 32;
                    if (padEnd > padStart) t[padStart + _p(padEnd - padStart)] = bytes1(uint8(1 + _p(255)));
                }
            }
            uint256 tl = [uint256(t.length), ((5 * count + 7) / 8) * 32, ((5 * count + 7) / 8) * 32 - 1, 20 * count][_p(4)];
            assembly ("memory-safe") { mstore(t, tl) }
            S memory s0 = S(new bytes(64), [uint256(_p(65)), _r(), 4 * _p(9), 0]);
            S memory sn = S(s0.buf, s0.st);
            S memory so = S(bytes.concat(s0.buf), s0.st);
            Op memory o;
            o.vals = new uint256[](0);
            o.op = 0;
            o.a = count;
            bool ok = _step(sn, so, o, t);
            if (rep == 0 && tl >= ((5 * count + 7) / 8) * 32) assertEq(ok, v < P, "readExtension accept");
            // same lane as a base read
            S memory sn2 = S(s0.buf, s0.st);
            S memory so2 = S(bytes.concat(s0.buf), s0.st);
            o.op = 1;
            o.a = 5 * count;
            _step(sn2, so2, o, t);
            // and as an observed value (dirty high bits too)
            o.op = rep % 2 == 0 ? 3 : 4;
            o.vals = new uint256[](rep % 2 == 0 ? 1 + _p(20) : 8);
            for (uint256 i; i < o.vals.length; ++i) o.vals[i] = _r() % P;
            o.vals[lanePos % o.vals.length] = rep == 1 ? v | (1 << (32 + _p(224))) : v;
            ok = _step(sn2, so2, o, t);
            if (rep != 1) assertEq(ok, v < P, "observe accept");
            o.op = 11;
            o.a = v;
            _step(sn2, so2, o, t);
        }
    }

    function testRangeChecks() external {
        for (uint256 lane; lane < 20; ++lane) {
            for (uint256 vi; vi < 10; ++vi) this.runRange(lane, vi);
        }
        _report("range checks");
    }

    // ------------------------------------------------------------------ huge counts / offsets
    function testHugeCountsOffsets() external {
        uint256[9] memory counts = [uint256(0), 1, 1 << 32, 1 << 64, uint256(1 << 64) / 5, 1 << 255, type(uint256).max / 5, type(uint256).max / 5 + 1, type(uint256).max];
        uint256[8] memory offs = [uint256(0), 32, 96, (1 << 64) - 1, 1 << 64, type(uint256).max, type(uint256).max - 31, type(uint256).max - 100];
        bytes memory t = new bytes(96);
        for (uint256 c; c < 9; ++c) {
            for (uint256 f; f < 8; f += _full() ? 1 : 2) {
                for (uint256 opk; opk < 4; ++opk) {
                    S memory sn = S(new bytes(64), [uint256(7), 0, 8, offs[f]]);
                    S memory so = S(new bytes(64), [uint256(7), 0, 8, offs[f]]);
                    Op memory o;
                    o.vals = new uint256[](0);
                    o.op = [uint256(0), 1, 14, 9][opk];
                    o.a = opk == 2 ? offs[f] : counts[c];
                    o.b = counts[c];
                    _step(sn, so, o, t);
                }
            }
        }
        _report("huge counts/offsets");
    }
}
