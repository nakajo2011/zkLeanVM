#!/bin/sh
# Audit of the v/bounds change (gasopt..HEAD). Run from the worktree root. Containers only.
#   1 shape fuzz : structure-aware differential over the 8 fixtures (orig = gas/harness/baseline)
#   2 unit diff  : Foundry differential of every changed function vs a copy of gasopt src (test/audit/orig)
#   3 opcodes    : trace original and candidate, compare executed opcode classes and calldata reads
set -e
cd "$(dirname "$0")/../.."
SEED=${1:-7}; NRAND=${2:-2500}
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
rm -rf gas/audit/_orig_src && mkdir -p gas/audit/_orig_src gas/audit/out
git archive gasopt verifier/src | tar -x -C gas/audit/_orig_src
$C "FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
python3 -I ../gas/audit/shape_fuzz.py ../gas/harness/baseline out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $SEED $NRAND ../gas/audit/out/shape_fuzz_full.json \$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)"
$C 'forge test --offline --match-path test/audit/UncheckedDifferential.t.sol --fuzz-runs 5000 2>&1 | grep -E "^\[|Suite"'
$C 'set -e; mkdir -p /tmp/o && cp -r lib foundry.toml remappings.txt /tmp/o/ && cp -r ../gas/audit/_orig_src/verifier/src /tmp/o/src
(cd /tmp/o && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
for fx in testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin; do t=$(basename $(dirname $fx))
 (cd /tmp/o && python3 -I /work/gas/profile/trace.py /tmp/o/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json /work/verifier/$fx /tmp/o /work/gas/audit/out/trace_orig_$t.json)
 python3 -I /work/gas/profile/trace.py /work/verifier/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json /work/verifier/$fx /work/verifier /work/gas/audit/out/trace_cand_$t.json
 python3 -I ../gas/audit/opcode_diff.py ../gas/audit/out/trace_orig_$t.json ../gas/audit/out/trace_cand_$t.json > ../gas/audit/out/opcode_diff_$t.md
done
python3 -I ../gas/audit/calldata_reads.py ../gas/harness/baseline out-deploy testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin > ../gas/audit/out/calldata_reads.txt'
rm -rf gas/audit/_orig_src
