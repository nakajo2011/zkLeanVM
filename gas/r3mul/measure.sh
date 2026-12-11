#!/bin/sh
# usage (worktree root): gas/r3mul/measure.sh [frozen|cand|both]
# frozen: deploy build of this worktree. cand: the same src diff (vs HEAD) applied on an export of commit 9477802
# (w/r3-config: constantOptimizer=false, optimizerSteps, per-contract runs) in $S/candbase, built in a scratch copy.
# (During round 3 the worktree was still on the pre-config gasopt; 9477802 has since become gasopt.)
S=/tmp/claude-1000/s/854762538704/scratchpad
W=$(cd "$(dirname "$0")/../.." && pwd); cd "$W" || exit 2
what=${1:-both}
body='FOUNDRY_PROFILE=deploy forge build --offline >/tmp/b.log 2>&1 || { grep -E "Error" -A6 /tmp/b.log | head -20; echo BUILD FAIL; exit 1; }
python3 -I -c "
import json
n=(\"LeanVmGroupedTerminalVerifier\",\"LeanVmConstraints\",\"LeanVmExecutionClaims\",\"LeanVmWhirRounds\")
print(\"sizes\", [ (len(json.load(open(f\"out-deploy/{x}.sol/{x}.json\"))[\"deployedBytecode\"][\"object\"])-2)//2 for x in n])"
for fx in testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin; do
 python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$fx cancun | tr "\n" " "; echo; done'
if [ $what != cand ]; then echo "== frozen"; docker compose -f docker-compose.gas.yml run --rm -T gas "$body"; fi
if [ $what != frozen ]; then
  echo "== cand"; C=$S/candwork; mkdir -p $C
  rsync -a --delete --exclude out-deploy --exclude cache-deploy $S/candbase/ $C/
  git diff HEAD -- verifier/src | (cd $C && git apply 2>&1 | grep -v "^Applied\|Falling" ; true)
  for f in $(git ls-files --others --exclude-standard verifier/src); do cp $f $C/$f; done
  (cd $C && docker compose -f docker-compose.gas.yml run --rm -T gas "$body")
fi
