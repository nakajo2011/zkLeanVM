#!/bin/sh
# Audit of v/r2-fold (WHIR base-row dot kernel, fused fold32, inlined evaluateBaseEq, stirWithCodec rewind).
# Run from the worktree root; everything runs in the gas container. Outputs in gas/audit/r2fold/out/.
#  1 unit differential  : verifier/test/r2foldaudit (new vs byte-identical pre-change copies), AUDIT_SCALE=15 ~630k cases
#  2 fault injection    : faults.sh (8 faults, each must fail step 1)
#  3 end-to-end         : e2e.sh  (canon+poison instrumented build vs baseline: diff.py + openings mutations;
#                                  early-rewind fault must break the fixtures)
#  4 live-pointer check : instrument.py live (and live,early fault) over the 8 fixtures
#  5 traces             : trace.sh (stale-read tracer; KECCAK256 sequence vs the pre-change base)
set -e
cd "$(dirname "$0")/../../.."
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
$C 'AUDIT_SCALE=${AUDIT_SCALE:-15} forge test --offline --gas-limit 9000000000000000000 --match-path test/r2foldaudit/R2FoldAudit.t.sol -vv > /work/gas/audit/r2fold/out/unit.log 2>&1; grep -E "^\[|Suite" /work/gas/audit/r2fold/out/unit.log'
gas/audit/r2fold/faults.sh
gas/audit/r2fold/e2e.sh 3000 1000 11
$C 'A=/work/gas/audit/r2fold; FX="$(ls /work/verifier/testdata/*/calldata.bin /work/verifier/testdata/*/*/calldata.bin /work/gas/holdout/*/calldata.bin)"
for f in live live,early; do python3 -I $A/instrument.py . /tmp/lv/verifier $f && (cd /tmp/lv/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
python3 -I $A/mut.py /work/gas/harness/baseline /tmp/lv/verifier/out-deploy 0 1 $A/out/mut_$(echo $f | tr , _).json $FX | tail -1 | cut -c1-300; done'
gas/audit/r2fold/trace.sh
