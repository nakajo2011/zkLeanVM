#!/bin/sh
# Ablation: build a scratch copy of verifier/ with src files replaced from a directory of variants and
# report tx gas on both fixtures + sizes. usage: ablate.sh <name> [<file-in-src-relative> <replacement-path>]...
# Run from the worktree root (containers only).
name=$1; shift; args="$*"
docker compose -f docker-compose.gas.yml run --rm -T gas '
set -e; D=/tmp/ab/verifier; rm -rf /tmp/ab; mkdir -p $D
cp -r /work/verifier/src /work/verifier/lib /work/verifier/testdata /work/verifier/foundry.toml /work/verifier/remappings.txt $D/
set -- '"$args"'
while [ $# -ge 2 ]; do cp "$2" "$D/src/$1"; shift 2; done
cd $D && FOUNDRY_PROFILE=deploy forge build --offline >/tmp/b.log 2>&1 || { grep -E "Error" -A6 /tmp/b.log | head; exit 1; }
for f in testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin; do
python3 -I /work/tools/verifier-gas/txgas.py $D/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $f cancun | python3 -I -c "import json,sys; d=json.load(sys.stdin); b=6090218 if \"Grouped\" in \"$f\" else 6853562; print(\"'"$name"'\", d[\"tx_gas\"], d[\"execution_gas\"], d[\"tx_gas\"]-b, d[\"runtime_bytes\"], d[\"rejects_corrupted\"])"; done' 2>&1 | grep -v "Container"
