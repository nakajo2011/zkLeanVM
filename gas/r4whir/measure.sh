#!/bin/sh
# Deploy build + tx gas on both fixtures + runtime sizes. Run from the worktree root (containers only).
docker compose -f docker-compose.gas.yml run --rm -T gas 'FOUNDRY_PROFILE=deploy forge build --offline >/tmp/b.log 2>&1 || { grep -E "Error" -A8 /tmp/b.log | head -30; exit 1; }
for f in testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin; do python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $f cancun | python3 -I -c "import json,sys; d=json.load(sys.stdin); print(d[\"tx_gas\"], d[\"execution_gas\"], d[\"tx_gas\"]-(6090218 if \"Grouped\" in \"$f\" else 6853562), d[\"runtime_bytes\"], d[\"rejects_corrupted\"])"; done' 2>&1 | grep -v "^ Container"
