#!/bin/sh
# End-to-end part of the r2-fold audit (run from the worktree root; containers only).
#  1 canon+poison build vs baseline bytecode: diff.py mutations (N1/fixture) + openings fuzz (N2/fixture);
#    any marker (non-canonical value reached a changed kernel) or accept/revert-data divergence fails.
#  2 early-rewind FAULT + poison: the 8 fixtures must stop verifying (non-vacuity of the poison check).
N1=${1:-3000}; N2=${2:-1000}; SEED=${3:-11}
docker compose -f docker-compose.gas.yml run --rm -T gas '
A=/work/gas/audit/r2fold; O=$A/out; mkdir -p $O
FX="$(ls /work/verifier/testdata/*/calldata.bin /work/verifier/testdata/*/*/calldata.bin /work/gas/holdout/*/calldata.bin)"
python3 -I $A/instrument.py . /tmp/ins/verifier canon,poison >/dev/null && (cd /tmp/ins/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
python3 -I $A/mut.py /work/gas/harness/baseline /tmp/ins/verifier/out-deploy '$N1' '$SEED' $O/mut_canon_poison.json $FX
python3 -I $A/openings_fuzz.py /work/gas/harness/baseline /tmp/ins/verifier/out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json '$SEED' '$N2' $O/openings_canon_poison.json $FX 2>&1 | tail -10
python3 -I $A/instrument.py . /tmp/early/verifier poison,early >/dev/null && (cd /tmp/early/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
python3 -I $A/mut.py /work/gas/harness/baseline /tmp/early/verifier/out-deploy 0 1 $O/mut_fault_early.json $FX 2>&1 | tail -1
'
