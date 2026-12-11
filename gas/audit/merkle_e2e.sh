#!/bin/sh
# End-to-end audit of v/merkle (LeanVmMerkle rewrite). Run from the worktree root. Containers only.
#   1 keccak  : ordered KECCAK256 (size, input, digest) sequence + tx gas, pre-change (HEAD~1) vs HEAD
#   2 openings: openings-focused differential fuzz vs gas/harness/baseline and vs HEAD~1
#   3 shape   : the generic structure-aware fuzzer (shape_fuzz.py) vs gas/harness/baseline
# Both sides are built from git archives (not the working tree) in container-local scratch dirs.
set -e
cd "$(dirname "$0")/../.."
SEED=${1:-11}; N=${2:-1500}; NRAND=${3:-1000}
rm -rf gas/audit/_src_o gas/audit/_src_c && mkdir -p gas/audit/_src_o gas/audit/_src_c gas/audit/out
git archive HEAD~1 verifier/src | tar -x -C gas/audit/_src_o
git archive HEAD verifier/src | tar -x -C gas/audit/_src_c
docker compose -f docker-compose.gas.yml run --rm -T gas "set -e
for s in o c; do mkdir -p /tmp/\$s && cp -r lib foundry.toml remappings.txt /tmp/\$s/ && cp -r ../gas/audit/_src_\$s/verifier/src /tmp/\$s/src
 (cd /tmp/\$s && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1); done
FX=\"testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin\"
ALL=\$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)
python3 -I ../gas/audit/keccak_seq.py /tmp/o/out-deploy /tmp/c/out-deploy \$ALL > ../gas/audit/out/merkle_keccak_seq.jsonl || echo KECCAK-SEQ-DIFF
python3 -I ../gas/audit/keccak_seq.py ../gas/harness/baseline /tmp/c/out-deploy \$FX > ../gas/audit/out/merkle_keccak_seq_vs_baseline.jsonl || echo KECCAK-SEQ-DIFF-BASELINE
python3 -I ../gas/audit/openings_fuzz.py ../gas/harness/baseline /tmp/c/out-deploy /tmp/c/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $SEED $N ../gas/audit/out/merkle_openings_vs_baseline.json \$ALL || echo OPENINGS-DIFF-BASELINE
python3 -I ../gas/audit/openings_fuzz.py /tmp/o/out-deploy /tmp/c/out-deploy /tmp/c/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $((SEED + 1)) $N ../gas/audit/out/merkle_openings_vs_prev.json \$ALL || echo OPENINGS-DIFF-PREV
python3 -I ../gas/audit/shape_fuzz.py ../gas/harness/baseline /tmp/c/out-deploy /tmp/c/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $SEED $NRAND ../gas/audit/out/merkle_shape_fuzz.json \$ALL | tail -1 || echo SHAPE-DIFF
"
rm -rf gas/audit/_src_o gas/audit/_src_c
