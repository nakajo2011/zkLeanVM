// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
// GENERATED from StepRunner.tmpl by gen.sh (StepNew over ../../src). Do not edit.
import { LeanVmTranscript as T } from "../../src/leanvm/LeanVmTranscript.sol";
import { KeccakChallenger as C } from "../../src/transcript/KeccakChallenger.sol";

/// One transcript operation per external call, from an arbitrary state. Before the operation the
/// buffer is re-allocated at the end of memory and followed by a 128-byte canary (live data, as
/// after the cross-contract hand-off); 4 KiB past the free pointer are filled with garbage, so a
/// missed write or a read of uninitialised memory shows. Reports outputs, the full state, canary
/// and layout violations and the free-pointer delta.
contract StepNew {
    using T for T.State;
    using C for C.State;

    uint256 constant GARBAGE = 0xa5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3a5c3;
    uint256 constant CANARY = 0x5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed5eed;

    function step(
        bytes calldata buf,
        uint256[4] calldata st,
        uint256 op,
        uint256 a,
        uint256 b,
        uint256[] calldata vals,
        bytes calldata transcript
    ) external pure returns (bytes memory) {
        uint256[] memory v = vals;
        uint256[8] memory v8;
        for (uint256 k; k < 8 && k < v.length; ++k) v8[k] = v[k];
        bytes memory nb;
        uint256 canaryAt;
        assembly ("memory-safe") {
            nb := mload(0x40)
            mstore(nb, buf.length)
            calldatacopy(add(nb, 0x20), buf.offset, buf.length)
            canaryAt := add(nb, and(add(add(buf.length, 0x20), 0x1f), not(0x1f)))
            // the last word of the buffer itself may hold stale bytes past buf.length: keep them
            // garbage-like (deterministic) so both builds see the same thing
            for { let i := 0 } lt(i, 0x80) { i := add(i, 0x20) } { mstore(add(canaryAt, i), CANARY) }
            mstore(0x40, add(canaryAt, 0x80))
            for { let i := 0 } lt(i, 0x1000) { i := add(i, 0x20) } { mstore(add(canaryAt, add(0x80, i)), GARBAGE) }
        }
        T.State memory s;
        s.challenger.inputBuffer = nb;
        s.challenger.inputLen = st[0];
        s.challenger.outputBlock = bytes32(st[1]);
        s.challenger.outputIndex = st[2];
        s.offset = st[3];
        uint256 fmp0;
        assembly ("memory-safe") { fmp0 := mload(0x40) }
        bytes memory res;
        uint256 outPtr;
        if (op == 0) {
            uint256[] memory r = s.readExtension(transcript, a);
            assembly ("memory-safe") { outPtr := r }
            res = abi.encode(r);
        } else if (op == 1) {
            uint256[] memory r = s.readBase(transcript, a);
            assembly ("memory-safe") { outPtr := r }
            res = abi.encode(r);
        } else if (op == 2) {
            res = abi.encode(s.readOneExtension(transcript));
        } else if (op == 3) {
            s.observe(v);
        } else if (op == 4) {
            s.observeDigest(v8);
        } else if (op == 5) {
            s.duplex();
        } else if (op == 6) {
            res = abi.encode(s.sample());
        } else if (op == 7) {
            uint256[] memory r = s.sampleMany(a);
            assembly ("memory-safe") { outPtr := r }
            res = abi.encode(r);
        } else if (op == 8) {
            res = abi.encode(s.sampleIndex(a));
        } else if (op == 9) {
            s.checkPow(transcript, a);
        } else if (op == 10) {
            res = abi.encode(s.challenger.sampleBase());
        } else if (op == 11) {
            s.challenger.observeBase(a);
        } else if (op == 12) {
            s.finish(transcript);
        } else if (op == 13) {
            s = T.initialize(v8);
        } else if (op == 14) {
            s.challenger.observeBytesCalldata(transcript, a, b);
        } else if (op == 15) {
            res = abi.encode(s.challenger.sampleExt5Coeffs());
        } else if (op == 16) {
            s.challenger.observeHashU8Digest(bytes32(a));
        } else if (op == 17) {
            res = abi.encode(s.challenger.sampleBitsUnchecked(a));
        } else if (op == 18) {
            res = abi.encode(s.challenger.checkWitness(a, b));
        } else {
            revert("BAD_OP");
        }
        uint256 flags;
        uint256 fmp1;
        bytes memory ob = s.challenger.inputBuffer;
        assembly ("memory-safe") {
            fmp1 := mload(0x40)
            for { let i := 0 } lt(i, 0x80) { i := add(i, 0x20) } {
                if iszero(eq(mload(add(canaryAt, i)), CANARY)) { flags := or(flags, 1) }
            }
            // a reallocated buffer must not overlap the canary or the region before it
            if iszero(eq(ob, nb)) { if lt(ob, add(canaryAt, 0x80)) { flags := or(flags, 2) } }
            if outPtr { if lt(outPtr, add(canaryAt, 0x80)) { flags := or(flags, 4) } }
            if lt(fmp1, fmp0) { flags := or(flags, 8) }
        }
        return abi.encode(
            res,
            ob,
            [s.challenger.inputLen, uint256(s.challenger.outputBlock), s.challenger.outputIndex, s.offset],
            flags,
            fmp1 - fmp0
        );
    }
}
