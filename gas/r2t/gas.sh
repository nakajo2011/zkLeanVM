#!/bin/sh
# usage: gas.sh  (cwd verifier/ in container)
FOUNDRY_PROFILE=deploy forge build --offline >/dev/null || exit 1
for f in testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin; do
python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$f cancun
done
