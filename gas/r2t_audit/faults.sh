#!/bin/sh
# Non-vacuity of test/r2t_audit: inject each fault into a scratch copy of src and run the audit
# suite (reduced sizes). Also replays the author's gas/r2t/faults.sh faults against this suite.
# usage (gas container, cwd verifier/): sh ../gas/r2t_audit/faults.sh
K=src/transcript/KeccakChallenger.sol; L=src/leanvm/LeanVmTranscript.sol
run() { # name file sed-expr   (ONLY=<prefix> runs just the matching faults)
  if [ -n "$ONLY" ]; then case "$1" in "$ONLY"*) ;; *) return;; esac; fi
  rm -rf /tmp/f && mkdir -p /tmp/f && cp -r src test lib foundry.toml remappings.txt /tmp/f/ 2>/dev/null
  (cd /tmp/f && sed -i "$3" "$2" && if cmp -s "$2" /work/verifier/"$2"; then echo "$1: SED DID NOT APPLY"; return; fi
   r=$(AUDIT_FULL=1 AUDIT_SEQS=80 AUDIT_BULK=6 forge test --offline --gas-limit 9000000000000000000 --match-path "test/r2t_audit/*" 2>&1 | grep -E "Suite result|^\[FAIL" | cut -c1-110 | tr '\n' ' ')
   case "$r" in *"0 failed"*) echo "$1: MISSED  $r";; *FAIL*) echo "$1: CAUGHT  $r";; *) echo "$1: ERROR $r";; esac)
}
# ---- own faults
run "M1 batch takes one lane more than the cursor allows" $K 's/let t := shr(2, index)/let t := add(shr(2, index), 1)/'
run "M2 fallback restarts one lane late" $K 's/let candidate := and(shr(shl(3, and(sub(32, index), 0xff)), digest), 0x7fffffff)/let candidate := and(shr(shl(3, and(sub(36, index), 0xff)), digest), 0x7fffffff)/'
run "M3 batch threshold off by one (accepts p)" $K 's/add(chunk, 0x00ffffff00ffffff00ffffff00ffffff00ffffff)/add(chunk, 0x00fffffe00fffffe00fffffe00fffffe00fffffe)/'
run "M4 single-step threshold off by one" $K 's/if lt(candidate, 0x7f000001) {/if lt(candidate, 0x7f000002) {/'
run "M5 readExtension range drops the odd last element" $L 's/                any := or(any, flags(a))$/                pop(flags(a))/'
run "M6 duplex capacity slack 28 -> 27" $K 's/grows = newLen + 28 < newLen || buffer.length < newLen + 28;/grows = newLen + 27 < newLen || buffer.length < newLen + 27;/; s/_ensureCapacity(self, newLen + 28);/_ensureCapacity(self, newLen + 27);/'
run "M7 observe tail keeps one lane too few (clobbers 4 bytes past the append)" $K 's/let keep := shr(shl(5, rest), not(0))/let keep := shr(shl(5, add(rest, 1)), not(0))/'
run "M8 observeBases8 ignores dirty high bits" $K '0,/bad := or(bad, gt(v, 0x7f000000))/s/bad := or(bad, gt(v, 0x7f000000))/bad := or(bad, gt(and(v, 0xffffffff), 0x7f000000))/'
run "M9 readExtension range threshold off by one" $L 's/f := or(packed, add(packed, 0x00ffffff00ffffff00ffffff00ffffff00ffffff000000000000000000000000))/f := or(packed, add(packed, 0x00fffffe00fffffe00fffffe00fffffe00fffffe000000000000000000000000))/'
run "M10 sampleExt5 does not store the cursor" $K 's/            mstore(add(self, 0x60), index)$/            pop(index)/'
run "M11 observeBaseArray full-word range check skips slot 7" $K '0,/v := mload(add(src, 0xe0))/{n;s/bad := or(bad, gt(v, 0x7f000000))/pop(0)/}'
run "M12 flush inline: realloc threshold 32 -> 31" $K 's/if lt(mload(buffer), 32) {/if lt(mload(buffer), 31) {/'
# ---- the author's faults (gas/r2t/faults.sh), against this suite
run "F1 fast-path bound 33->34" $K 's/if lt(index, 33) {/if lt(index, 34) {/'
run "F2 readExtension drops top-bit term" $L 's/f := or(packed, add(packed,/f := or(0, add(packed,/'
run "F3 readExtension ignores padding" $L '161s/if padding { bad := or(bad,/if padding { pop(/'
run "F4 observe range bound off by one (slot 4)" $K '0,/v := mload(add(src, 0x80))/{n;s/gt(v, 0x7f000000)/gt(v, 0x7f000001)/}'
run "F5 observe tail clobbers following bytes" $K 's/let keep := shr(shl(5, rest), not(0))/let keep := 0/'
run "F6 duplex capacity without the 28-byte reach" $K 's/grows = newLen + 28 < newLen || buffer.length < newLen + 28;/grows = buffer.length < newLen;/'
run "F7 duplex skips trailing zero store" $K 's/            mstore(add(at, 28), 0)//'
run "F8 lane reversal step 2 masks swapped" $K '0,/shl(64, and(lanes,/s/shl(64, and(lanes,/shl(64, and(not(lanes),/'
run "F9 flush keeps a short buffer" $K 's/if lt(mload(buffer), 32) {/if lt(mload(buffer), 0) {/'
