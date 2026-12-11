// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { Test } from "forge-std/Test.sol";
import { RunnerNew, RunnerOrig } from "./Runners.sol";

/// Differential test of the transcript (LeanVmTranscript + KeccakChallenger) against a
/// byte-identical copy of the pre-change sources: random sequences of read / observe / sample
/// operations over random and adversarial transcripts and start states. Success flag and the
/// complete return or revert data (every output and the full state after every operation)
/// must be equal.
contract TranscriptOpsDiffTest is Test {
    uint256 constant P = 2_130_706_433;
    RunnerNew newRunner;
    RunnerOrig origRunner;

    struct Case {
        bytes transcript;
        uint256[] ops;
        uint256[][] obs;
        uint256[8] cap;
        uint256[5] init;
        bytes initBuf;
    }

    uint256 private rng;

    function setUp() external {
        newRunner = new RunnerNew();
        origRunner = new RunnerOrig();
    }

    function _r() private returns (uint256) {
        rng = uint256(keccak256(abi.encode(rng)));
        return rng;
    }

    function _pick(uint256 n) private returns (uint256) {
        return _r() % n;
    }

    /// Lanes on both sides of every bound the code tests: p, 2^31, 2^32 - 2^24 + 1, 2^32.
    function _edgeLane() private returns (uint256) {
        uint256[12] memory e = [
            uint256(0), 1, P - 1, P, P + 1, 0x7fffffff, 0x80000000, 0xfeffffff, 0xff000000,
            0xff000001, 0xfffffffe, 0xffffffff
        ];
        return e[_pick(12)];
    }

    function _edgeValue() private returns (uint256) {
        uint256 k = _pick(6);
        if (k == 0) return 1 << 32;
        if (k == 1) return type(uint256).max;
        if (k == 2) return P + (1 << 40);
        if (k == 3) return 1 << 255;
        return _edgeLane();
    }

    function _scalar() private returns (uint256) {
        return _pick(16) == 0 ? _edgeLane() % P : _r() % P;
    }

    function _putLe(bytes memory b, uint256 at, uint256 v) private pure {
        for (uint256 k; k < 4; ++k) b[at + k] = bytes1(uint8(v >> (8 * k)));
    }

    function _count(bool ext) private returns (uint256) {
        uint256 k = _pick(20);
        if (k == 0) return ext ? 32 : 64; // grows the buffer
        if (k == 1 && _pick(4) == 0) return [uint256(1) << 64, 1 << 255, type(uint256).max / 5 + 1, type(uint256).max][_pick(4)];
        if (k == 2) return ext ? 1 << 7 : 300;
        return _pick(13);
    }

    function _build(uint256 seed) private returns (Case memory c) {
        rng = seed;
        uint256 n = 1 + _pick(24);
        c.ops = new uint256[](n);
        // transcript laid out to match the reads, then corrupted
        bytes memory t = new bytes(0);
        for (uint256 i; i < n; ++i) {
            uint256 kind = _pick(14);
            if (kind > 12 || (kind == 12 && _pick(4) != 0)) kind = _pick(3) == 0 ? 6 : 0;
            uint256 a;
            uint256 scalars;
            if (kind == 0) {
                a = _count(true);
                scalars = a < 1 << 32 ? 5 * a : 0;
            } else if (kind == 1) {
                a = _count(false);
                scalars = a < 1 << 32 ? a : 0;
            } else if (kind == 2) {
                scalars = 5;
            } else if (kind == 9) {
                a = _pick(3) == 0 ? 0 : _pick(5);
                scalars = a == 0 ? 0 : 1;
            } else if (kind == 8) {
                a = _pick(8) == 0 ? _r() >> 8 : _pick(31);
            } else if (kind == 11) {
                a = _pick(4) == 0 ? _edgeValue() : _r() % P;
            } else {
                a = _r() >> 8;
            }
            c.ops[i] = (a << 8) | kind;
            if (scalars != 0) {
                uint256 at = t.length;
                uint256 padded = ((scalars + 7) / 8) * 8;
                t = bytes.concat(t, new bytes(padded * 4));
                for (uint256 k; k < scalars; ++k) _putLe(t, at + 4 * k, _scalar());
            }
        }
        uint256 mode = _pick(2) == 0 ? 0 : _pick(8);
        if (mode == 1 || mode == 5) {
            // adversarial lanes anywhere (data or padding)
            for (uint256 k = mode == 1 ? 1 : 1 + _pick(6); k != 0 && t.length >= 4; --k) {
                _putLe(t, (_pick(t.length / 4)) * 4, _edgeLane());
            }
        } else if (mode == 2 && t.length != 0) {
            t[_pick(t.length)] = bytes1(uint8(1 + _pick(255)));
        } else if (mode == 3 && t.length != 0) {
            uint256 cut = _pick(t.length + 1);
            assembly ("memory-safe") { mstore(t, cut) }
        } else if (mode == 4) {
            t = bytes.concat(t, abi.encodePacked(_r(), _r()));
            uint256 len = t.length - _pick(64);
            assembly ("memory-safe") { mstore(t, len) }
        } else if (mode == 6) {
            t = abi.encodePacked(_r(), _r(), _r(), _r(), _r(), _r(), _r(), _r());
        } else if (mode == 7) {
            t = new bytes(0);
        }
        c.transcript = t;

        c.obs = new uint256[][](4);
        for (uint256 j; j < 4; ++j) {
            uint256[8] memory lens = [uint256(0), 1, 7, 8, 9, 16, 64, 513];
            uint256 len = _pick(2) == 0 ? lens[_pick(8)] : _pick(20);
            c.obs[j] = new uint256[](len);
            for (uint256 k; k < len; ++k) c.obs[j][k] = _r() % P;
            if (len != 0 && _pick(4) == 0) c.obs[j][_pick(len)] = _edgeValue();
        }

        for (uint256 k; k < 8; ++k) c.cap[k] = _r() % P;
        if (_pick(8) == 0) c.cap[_pick(8)] = _edgeValue();
        if (_pick(2) == 1) {
            // an arbitrary start state with inputLen <= capacity (true of every state the
            // challenger builds; inputLen > capacity makes Keccak read past the buffer)
            uint256[10] memory caps = [uint256(0), 1, 31, 32, 33, 64, 100, 128, 256, 600];
            uint256 capacity = _pick(3) == 0 ? _pick(601) : caps[_pick(10)];
            c.initBuf = new bytes(capacity);
            for (uint256 k; k < capacity; ++k) c.initBuf[k] = bytes1(uint8(_r()));
            c.init[0] = 1;
            c.init[1] = _pick(2) == 0 ? capacity : _pick(capacity + 1);
            if (_pick(2) == 0) {
                c.init[2] = _r();
            } else {
                uint256 b;
                for (uint256 k; k < 8; ++k) b = (b << 32) | (_pick(2) == 0 ? _edgeLane() : _r() & 0xffffffff);
                c.init[2] = b;
            }
            uint256[12] memory idx = [
                uint256(0), 1, 2, 3, 4, 16, 19, 20, 32, 33, 36, type(uint256).max
            ];
            c.init[3] = _pick(2) == 0 ? idx[_pick(12)] : _pick(300);
            uint256 om = _pick(5);
            c.init[4] = om == 0 ? 0 : om == 1 ? t.length : om == 2 ? _pick(t.length + 40)
                : om == 3 ? type(uint256).max - _pick(64) : 4 * _pick(t.length / 4 + 1);
        }
    }

    function _run(address runner, Case memory c) private returns (bool ok, bytes memory ret) {
        (ok, ret) = runner.call{ gas: 50_000_000 }(
            abi.encodeCall(RunnerNew.run, (c.transcript, c.ops, c.obs, c.cap, c.init, c.initBuf))
        );
    }

    function _check(uint256 seed) private returns (bool ok) {
        Case memory c = _build(seed);
        (bool okN, bytes memory retN) = _run(address(newRunner), c);
        (bool okO, bytes memory retO) = _run(address(origRunner), c);
        assertEq(okN, okO, "success");
        assertEq(retN, retO, "return or revert data");
        return okO;
    }

    function checkOne(uint256 seed) external returns (bool) {
        return _check(seed);
    }

    function testFuzzOpsMatchOriginal(uint256 seed) external {
        _check(seed);
    }

    /// A fixed sweep; also counts how many cases run to the end without reverting, so a
    /// generator that only produced reverts would fail here.
    function testSweepOpsMatchOriginal() external {
        uint256 accepted;
        for (uint256 i; i < 400; ++i) {
            if (this.checkOne(uint256(keccak256(abi.encode("sweep", i))))) ++accepted;
        }
        assertGt(accepted, 40, "too few accepted cases");
        assertLt(accepted, 360, "too few rejected cases");
    }

    /// Every start cursor and many blocks with rejected lanes, through sample() and sampleMany.
    function testSampleEveryCursor() external {
        for (uint256 index; index < 48; ++index) {
            for (uint256 j; j < 12; ++j) {
                rng = uint256(keccak256(abi.encode("cursor", index, j)));
                Case memory c;
                c.transcript = new bytes(0);
                c.obs = new uint256[][](1);
                c.obs[0] = new uint256[](0);
                c.initBuf = new bytes(j % 3 == 0 ? 0 : 64);
                c.init[0] = 1;
                c.init[1] = c.initBuf.length == 0 ? 0 : _pick(65);
                uint256 b;
                for (uint256 k; k < 8; ++k) b = (b << 32) | (_pick(3) == 0 ? _edgeLane() : _r() & 0xffffffff);
                c.init[2] = b;
                c.init[3] = index;
                c.ops = new uint256[](4);
                c.ops[0] = 6;
                c.ops[1] = (6 << 8) | 7;
                c.ops[2] = 6;
                c.ops[3] = (30 << 8) | 8; // sampleBits(30)
                (bool okN, bytes memory retN) = _run(address(newRunner), c);
                (bool okO, bytes memory retO) = _run(address(origRunner), c);
                assertTrue(okO);
                assertEq(okN, okO);
                assertEq(retN, retO);
            }
        }
    }

    /// Non-canonical values in every lane of an extension read and every slot of an observe.
    function testEveryLaneRejected() external {
        for (uint256 lane; lane < 15; ++lane) {
            for (uint256 e; e < 24; ++e) {
                rng = uint256(keccak256(abi.encode("lane", lane, e)));
                bool inRead = e % 2 == 0;
                uint256 v = _edgeLane();
                if (!inRead && e % 4 == 1) v |= 1 << 32;
                Case memory c;
                c.transcript = new bytes(64);
                for (uint256 k; k < 15; ++k) _putLe(c.transcript, 4 * k, _r() % P);
                if (inRead) _putLe(c.transcript, 4 * lane, v);
                c.obs = new uint256[][](1);
                c.obs[0] = new uint256[](15);
                for (uint256 k; k < 15; ++k) c.obs[0][k] = _r() % P;
                if (!inRead) c.obs[0][lane] = v;
                c.ops = new uint256[](3);
                c.ops[0] = 3; // observe(obs[0])
                c.ops[1] = (3 << 8) | 0; // readExtension(3)
                c.ops[2] = 6; // sample
                (bool okN, bytes memory retN) = _run(address(newRunner), c);
                (bool okO, bytes memory retO) = _run(address(origRunner), c);
                assertEq(okN, okO);
                assertEq(retN, retO);
                assertEq(okO, v < P);
            }
        }
    }
}
