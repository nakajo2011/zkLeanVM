// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
// Generated: two copies of one runner, over the pre-change sources (test/r2transcript/orig,
// byte-identical to gasopt) and over src.
import { Test } from "forge-std/Test.sol";
import { LeanVmTranscript as NewT } from "../../src/leanvm/LeanVmTranscript.sol";
import { KeccakChallenger as NewC } from "../../src/transcript/KeccakChallenger.sol";
import { LeanVmTranscript as OrigT } from "./orig/leanvm/LeanVmTranscript.sol";
import { KeccakChallenger as OrigC } from "./orig/transcript/KeccakChallenger.sol";

/// Runs a sequence of transcript operations from a given start state and logs every output and
/// the full transcript state (pending input, its length, the buffer capacity, the bytes a
/// cross-contract hand-off carries, output block and cursor, offset) after every operation.
contract RunnerNew {
    using NewT for NewT.State;
    using NewC for NewC.State;

    function run(
        bytes calldata transcript,
        uint256[] calldata ops,
        uint256[][] calldata obs,
        uint256[8] calldata cap,
        uint256[5] calldata init,
        bytes calldata initBuf
    ) external pure returns (bytes memory log) {
        NewT.State memory s;
        if (init[0] == 0) {
            s = NewT.initialize(cap);
        } else {
            s.challenger.inputBuffer = initBuf;
            s.challenger.inputLen = init[1];
            s.challenger.outputBlock = bytes32(init[2]);
            s.challenger.outputIndex = init[3];
            s.offset = init[4];
        }
        log = _state(log, s);
        for (uint256 i; i < ops.length; ++i) {
            uint256 kind = ops[i] & 0xff;
            uint256 a = ops[i] >> 8;
            if (kind == 0) {
                log = abi.encodePacked(log, s.readExtension(transcript, a));
            } else if (kind == 1) {
                log = abi.encodePacked(log, s.readBase(transcript, a));
            } else if (kind == 2) {
                log = abi.encodePacked(log, s.readOneExtension(transcript));
            } else if (kind == 3) {
                s.observe(obs[a % obs.length]);
            } else if (kind == 4) {
                uint256[] calldata v = obs[a % obs.length];
                uint256[8] memory d;
                for (uint256 k; k < 8 && k < v.length; ++k) d[k] = v[k];
                s.observeDigest(d);
            } else if (kind == 5) {
                s.duplex();
            } else if (kind == 6) {
                log = abi.encodePacked(log, s.sample());
            } else if (kind == 7) {
                log = abi.encodePacked(log, s.sampleMany(a % 7));
            } else if (kind == 8) {
                log = abi.encodePacked(log, s.sampleIndex(a % 40));
            } else if (kind == 9) {
                s.checkPow(transcript, a % 24);
            } else if (kind == 10) {
                log = abi.encodePacked(log, s.challenger.sampleBase());
            } else if (kind == 11) {
                s.challenger.observeBase(a);
            } else {
                s.finish(transcript);
            }
            log = _state(log, s);
        }
    }

    function _state(bytes memory log, NewT.State memory s) private pure returns (bytes memory) {
        bytes memory buffer = s.challenger.inputBuffer;
        uint256 len = s.challenger.inputLen;
        uint256 cap = buffer.length;
        // what LeanVmExecutionClaims hands on: the buffer cut to the pending length rounded up
        uint256 handed = (len + 31) & ~uint256(31);
        if (handed > cap) handed = cap;
        bytes32 pending;
        bytes32 carried;
        assembly ("memory-safe") {
            pending := keccak256(add(buffer, 0x20), len)
            carried := keccak256(add(buffer, 0x20), handed)
        }
        return abi.encodePacked(
            log, pending, carried, len, cap, s.challenger.outputBlock, s.challenger.outputIndex, s.offset
        );
    }
}

/// Runs a sequence of transcript operations from a given start state and logs every output and
/// the full transcript state (pending input, its length, the buffer capacity, the bytes a
/// cross-contract hand-off carries, output block and cursor, offset) after every operation.
contract RunnerOrig {
    using OrigT for OrigT.State;
    using OrigC for OrigC.State;

    function run(
        bytes calldata transcript,
        uint256[] calldata ops,
        uint256[][] calldata obs,
        uint256[8] calldata cap,
        uint256[5] calldata init,
        bytes calldata initBuf
    ) external pure returns (bytes memory log) {
        OrigT.State memory s;
        if (init[0] == 0) {
            s = OrigT.initialize(cap);
        } else {
            s.challenger.inputBuffer = initBuf;
            s.challenger.inputLen = init[1];
            s.challenger.outputBlock = bytes32(init[2]);
            s.challenger.outputIndex = init[3];
            s.offset = init[4];
        }
        log = _state(log, s);
        for (uint256 i; i < ops.length; ++i) {
            uint256 kind = ops[i] & 0xff;
            uint256 a = ops[i] >> 8;
            if (kind == 0) {
                log = abi.encodePacked(log, s.readExtension(transcript, a));
            } else if (kind == 1) {
                log = abi.encodePacked(log, s.readBase(transcript, a));
            } else if (kind == 2) {
                log = abi.encodePacked(log, s.readOneExtension(transcript));
            } else if (kind == 3) {
                s.observe(obs[a % obs.length]);
            } else if (kind == 4) {
                uint256[] calldata v = obs[a % obs.length];
                uint256[8] memory d;
                for (uint256 k; k < 8 && k < v.length; ++k) d[k] = v[k];
                s.observeDigest(d);
            } else if (kind == 5) {
                s.duplex();
            } else if (kind == 6) {
                log = abi.encodePacked(log, s.sample());
            } else if (kind == 7) {
                log = abi.encodePacked(log, s.sampleMany(a % 7));
            } else if (kind == 8) {
                log = abi.encodePacked(log, s.sampleIndex(a % 40));
            } else if (kind == 9) {
                s.checkPow(transcript, a % 24);
            } else if (kind == 10) {
                log = abi.encodePacked(log, s.challenger.sampleBase());
            } else if (kind == 11) {
                s.challenger.observeBase(a);
            } else {
                s.finish(transcript);
            }
            log = _state(log, s);
        }
    }

    function _state(bytes memory log, OrigT.State memory s) private pure returns (bytes memory) {
        bytes memory buffer = s.challenger.inputBuffer;
        uint256 len = s.challenger.inputLen;
        uint256 cap = buffer.length;
        // what LeanVmExecutionClaims hands on: the buffer cut to the pending length rounded up
        uint256 handed = (len + 31) & ~uint256(31);
        if (handed > cap) handed = cap;
        bytes32 pending;
        bytes32 carried;
        assembly ("memory-safe") {
            pending := keccak256(add(buffer, 0x20), len)
            carried := keccak256(add(buffer, 0x20), handed)
        }
        return abi.encodePacked(
            log, pending, carried, len, cap, s.challenger.outputBlock, s.challenger.outputIndex, s.offset
        );
    }
}
