#!/bin/sh
# Adversarial audit of the LeanVmConstraints decoder fix (19fd6fd). Run from the worktree root;
# containers only. Logs go to gas/decoderfix_audit/out/.
#   build.sh     deploy runtime of FIX, PARENT (defect), REF (upstream ABI decoding on HEAD's Grouped),
#                BASE (gas/harness/baseline), faults F2..F6; default-profile FIX/PARENT/BASE (*_dbg)
#   capture.py   the evaluate() calldata verify() sends on all 8 fixtures (seeds/), verify() accepts
#   DecoderBulk  structure-aware differential fuzz from the real seeds (BULK_N x 16 tests)
#   CraftSweep   the diag654 crafted corpus (4,096 cases)
#   R3SeedTriage the R3AuditE2E seeds failing on 19fd6fd, against every build
#   faults.sh    test/decoderfix against each injected fault
#   make_r3abi   R3AuditE2E with its reference decoders replaced (abi | fixdec), 2,000 seeds
set -e
cd "$(dirname "$0")/../.."
D=gas/decoderfix_audit
C="docker compose -p decaudit -f docker-compose.gas.yml run --rm -T gas"
mkdir -p $D/out
$D/build.sh > $D/out/build.txt 2>&1
$C "FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1; python3 -I ../$D/capture.py out-deploy ../$D/seeds \$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)" > $D/out/capture.txt 2>&1
mkdir -p verifier/test/decoderfix_bulk && cp $D/DecoderBulk.t.sol $D/CraftSweep.t.sol $D/R3SeedTriage.t.sol verifier/test/decoderfix_bulk/
$C ". ../$D/env.sh; BULK_N=\${BULK_N:-25000} forge test --offline --gas-limit 9000000000000000000 --match-path test/decoderfix_bulk/DecoderBulk.t.sol -vv" > $D/out/bulk.txt 2>&1 || true
$C ". ../$D/env.sh; NIN=2 RLO=0 RHI=256 forge test --offline --gas-limit 9000000000000000000 --match-path test/decoderfix_bulk/CraftSweep.t.sol -vv" > $D/out/craft.txt 2>&1 || true
$C ". ../$D/env.sh; forge test --offline --gas-limit 9000000000000000000 --match-path test/decoderfix_bulk/R3SeedTriage.t.sol --match-test 'testTriageSeed' -vv" > $D/out/triage.txt 2>&1 || true
rm -rf verifier/test/decoderfix_bulk
$D/faults.sh > $D/out/faults.txt 2>&1
for m in abi fixdec; do
  $C "python3 -I ../$D/make_r3abi.py $m test/decoderfix/R3AuditE2E_$m.t.sol && forge test --offline --gas-limit 9000000000000000000 --match-path test/decoderfix/R3AuditE2E_$m.t.sol --no-match-test NonCanonicalMap" > $D/out/r3_$m.txt 2>&1 || true
  rm -f verifier/test/decoderfix/R3AuditE2E_$m.t.sol verifier/test/decoderfix/OrigFixDec.sol
done
grep -hE "Suite result|^  [a-zA-Z/ =!(),0-9]+: [0-9]+$" $D/out/*.txt | awk -F': ' '/: [0-9]+$/ {s[$1]+=$2; next} {print} END {for (k in s) print s[k], k}'
