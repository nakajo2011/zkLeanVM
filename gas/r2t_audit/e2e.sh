#!/bin/sh
# End-to-end audit vs the HEAD~1 build (run from worktree root; containers only).
#   tx_fuzz: transcript-region mutations, success + returndata + revert data equal
#   state_compare: Keccak input sequence/digests, cross-contract payloads on the 8 valid fixtures
set -e
cd "$(dirname "$0")/../.."
SEED=${1:-5}; N=${2:-5000}
rm -rf gas/r2t_audit/_orig_src && mkdir -p gas/r2t_audit/_orig_src gas/r2t_audit/out
git archive HEAD~1 verifier/src | tar -x -C gas/r2t_audit/_orig_src
docker compose -f docker-compose.gas.yml run --rm -T -e SKIP_SC=$SKIP_SC gas "set -e
mkdir -p /tmp/o && cp -r lib foundry.toml remappings.txt /tmp/o/ && cp -r ../gas/r2t_audit/_orig_src/verifier/src /tmp/o/src
(cd /tmp/o && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
FX=\$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)
[ -n \"\$SKIP_SC\" ] || python3 -I ../gas/audit/state_compare.py /tmp/o/out-deploy out-deploy ../gas/r2t_audit/out/state_compare.json \$FX | tail -12
python3 -I ../gas/r2t_audit/tx_fuzz.py /tmp/o/out-deploy out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $SEED $N ../gas/r2t_audit/out/tx_fuzz.json \$FX
"
rm -rf gas/r2t_audit/_orig_src
