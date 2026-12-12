#!/bin/sh
# Inside the gas container (cwd verifier/): eval.sh <variant.sol>... -> one result line per variant.
# Copies each variant over src/leanvm/LeanVmMerkle.sol, runs the deploy build, prints WhirRounds size,
# Merkle-function gas (nodetrace totals) and tx gas on both fixtures. Restores nothing: the caller does.
FX1=testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin; FX2=testdata/xmss_terminal/calldata.bin
FN=_openCanonicalThree,_openCanonicalBatch,_hashRows,_sortedUnique,openBatch,openTwoBatches,openThreeBatches
for v in "$@"; do
  cp "$v" src/leanvm/LeanVmMerkle.sol
  if ! FOUNDRY_PROFILE=deploy forge build --offline >/tmp/b.log 2>&1; then echo "$(basename $v) BUILD-FAIL $(grep -m1 -E 'too deep|Error' /tmp/b.log)"; continue; fi
  sz=$(python3 -I -c "import json;print((len(json.load(open('out-deploy/LeanVmWhirRounds.sol/LeanVmWhirRounds.json'))['deployedBytecode']['object'])-2)//2)")
  m1=$(python3 -I ../gas/r4merkle/nodetrace.py out-deploy $FX1 $FN 0 2>/dev/null | python3 -I -c "import sys,ast; d=ast.literal_eval(sys.stdin.read().split('totals ',1)[1].split(chr(10))[0]); print(sum(d.values()))")
  m2=$(python3 -I ../gas/r4merkle/nodetrace.py out-deploy $FX2 $FN 0 2>/dev/null | python3 -I -c "import sys,ast; d=ast.literal_eval(sys.stdin.read().split('totals ',1)[1].split(chr(10))[0]); print(sum(d.values()))")
  t1=$(python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$FX1 cancun | python3 -I -c "import sys,json;print(json.loads(sys.stdin.read())['tx_gas'])")
  t2=$(python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$FX2 cancun | python3 -I -c "import sys,json;print(json.loads(sys.stdin.read())['tx_gas'])")
  echo "$(basename $v) size $sz merkle $m1 $m2 sum $((m1+m2)) tx $t1 $t2"
done
