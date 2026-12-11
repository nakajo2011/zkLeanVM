#!/bin/sh
# Adversarial audit of the round-3 ext5 kernels (commit a55810e). Run from the worktree root; containers only.
#   1 text     : inline horner mulAdd == EF.mulAdd, cube copies identical, orig copies == HEAD~1
#   2 kernels  : verifier/test/R3MulAudit.t.sol at full scale (NEW vs OLD vs independent REF; ~70M kernel cases)
#   3 faults   : 34 injected faults (33 must be caught, 1 equivalent mutant must pass)
#   4 e2e      : keccak sequence + shape fuzz HEAD~1 vs HEAD over the 8 fixtures (reachability: gas/audit/ext5/run.sh)
set -e
cd "$(dirname "$0")/../.."
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
H=gas/profile/out/r3audit/head1
rm -rf $H && mkdir -p $H && git archive HEAD~1 verifier gas/audit | tar -x -C $H
$C 'cd .. && python3 -I gas/r3mul_audit/text_checks.py'
$C 'cd .. && python3 -I gas/r3mul_audit/gen_audit_test.py'
$C 'R3AUDIT_FULL=1 forge test --offline --match-contract R3MulAuditTest --gas-limit 9000000000000000000 -vv 2>&1 | grep -E "FAIL|Suite result|outside|eq non|^  "'
$C 'python3 -I ../gas/r3mul_audit/faults.py'
$C "cd ../$H/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1; cd /work/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
fx=\$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)
python3 -I ../gas/audit/keccak_seq.py ../$H/verifier/out-deploy out-deploy \$fx
python3 -I ../gas/audit/shape_fuzz.py ../$H/verifier/out-deploy out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json 31 1000 ../gas/profile/out/r3audit/shape_fuzz.json \$fx"
