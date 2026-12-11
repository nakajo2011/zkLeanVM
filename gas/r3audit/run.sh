#!/bin/sh
# Audit of the round-3 initial-weights change (HEAD of v/r3-weights). Run from the worktree root.
# Containers only. Logs go to gas/r3audit/out/.
#   1 forge  : naive oracle (testOracle*), 300k-shape bulk differential vs the byte-identical
#              HEAD~1 copies (testBulk*), plus the author's suite
#   2 e2e    : shape_fuzz over the 8 fixtures vs gas/harness/baseline (full + statement-field focus)
#   3 keccak : Keccak input sequence vs a deploy build of HEAD~1
#   4 faults : 21 injected faults (author's 10 + 11 audit faults), suite that catches each
set -e
cd "$(dirname "$0")/../.."
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
mkdir -p gas/r3audit/out
FX='$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)'
$C "R3AUDIT_FULL=1 forge test --offline --gas-limit 9000000000000000000 --match-path 'test/r3*/*' 2>&1 | grep -E '^\[|Suite|tests passed'" > gas/r3audit/out/forge.txt
$C "FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
python3 -I ../gas/audit/shape_fuzz.py ../gas/harness/baseline out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json 31 2500 ../gas/r3audit/out/shape_fuzz_full.json $FX
python3 -I ../gas/r3audit/shape_fuzz_stmt.py ../gas/harness/baseline out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json 32 6000 ../gas/r3audit/out/shape_fuzz_stmt.json $FX" > gas/r3audit/out/shape_fuzz.txt 2>&1
rm -rf gas/r3audit/_orig_src && mkdir -p gas/r3audit/_orig_src
git archive HEAD~1 verifier/src | tar -x -C gas/r3audit/_orig_src
$C "set -e; mkdir -p /tmp/o && cp -r lib foundry.toml remappings.txt /tmp/o/ && cp -r ../gas/r3audit/_orig_src/verifier/src /tmp/o/src
(cd /tmp/o && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
python3 -I ../gas/audit/keccak_seq.py /tmp/o/out-deploy out-deploy $FX" > gas/r3audit/out/keccak_seq.txt 2>&1
rm -rf gas/r3audit/_orig_src
$C "python3 -I ../gas/r3audit/faults_audit.py" > gas/r3audit/out/faults.txt 2>&1
