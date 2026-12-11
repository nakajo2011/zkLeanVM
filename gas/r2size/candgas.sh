#!/bin/sh
# candgas.sh <name>...: build each candidate (cwd verifier/) and measure both fixtures
for n in "$@"; do
FOUNDRY_CONFIG=/work/gas/r2size/cfg/cand_$n.toml FOUNDRY_PROFILE=deploy forge build --offline --root $PWD >/tmp/c.log 2>&1 || { grep -A5 Error /tmp/c.log | head; continue; }
o=out-r2/cand_$n
for F in /work/verifier/testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin /work/verifier/testdata/xmss_terminal/calldata.bin; do
echo "$n $(basename $(dirname $F)) $(python3 -I /work/gas/r2size/mixgas.py $o/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $o/LeanVmConstraints.sol/LeanVmConstraints.json $o/LeanVmExecutionClaims.sol/LeanVmExecutionClaims.json $o/LeanVmWhirRounds.sol/LeanVmWhirRounds.json $F)"
done; done
