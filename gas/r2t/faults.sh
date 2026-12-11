#!/bin/sh
# Non-vacuity: inject faults into a scratch copy of src and run the r2transcript differential tests.
# usage (gas container, cwd verifier/): sh ../gas/r2t/faults.sh
K=src/transcript/KeccakChallenger.sol; L=src/leanvm/LeanVmTranscript.sol
run() { # name file sed-expr
  rm -rf /tmp/f && mkdir -p /tmp/f && cp -r src test lib foundry.toml remappings.txt /tmp/f/ 2>/dev/null
  (cd /tmp/f && sed -i "$3" "$2" && if cmp -s "$2" /work/verifier/"$2"; then echo "$1: SED DID NOT APPLY"; return; fi
   r=$(forge test --offline --match-path "test/r2transcript/*" --fuzz-runs 3000 2>&1 | grep -E "Suite result|FAIL" | tr '\n' ' ')
   echo "$1: $r")
}
run "F1 fast-path bound 33->34" $K 's/if lt(index, 33) {/if lt(index, 34) {/'
run "F2 readExtension drops top-bit term" $L 's/f := or(packed, add(packed,/f := or(0, add(packed,/'
run "F3 readExtension ignores padding" $L '161s/if padding { bad := or(bad,/if padding { pop(/'
run "F4 observe range bound off by one (slot 4)" $K '0,/v := mload(add(src, 0x80))/{n;s/gt(v, 0x7f000000)/gt(v, 0x7f000001)/}'
run "F5 observe tail clobbers following bytes" $K 's/let keep := shr(shl(5, rest), not(0))/let keep := 0/'
run "F6 duplex capacity without the 28-byte reach" $K 's/grows = newLen + 28 < newLen || buffer.length < newLen + 28;/grows = buffer.length < newLen;/'
run "F7 duplex skips trailing zero store" $K 's/            mstore(add(at, 28), 0)//'
run "F8 lane reversal step 2 masks swapped" $K '0,/shl(64, and(lanes,/s/shl(64, and(lanes,/shl(64, and(not(lanes),/'
run "F9 flush keeps a short buffer" $K 's/if lt(mload(buffer), 32) {/if lt(mload(buffer), 0) {/'
