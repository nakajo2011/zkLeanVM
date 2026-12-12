#!/bin/sh
# Audit of 5da1624 (round-4 Poseidon AIR / nextAndEq). Run from the worktree root; containers only.
#   1 vectors : gas/r4audit/gen.py (independent python reference) -> verifier/test/r4audit/{sweep,struct}.hex
#   2 full    : R4AuditTest with R4A_FULL=1 R4A_VEC=1 --ffi (2e6 random fullRoundPair calls in 16 shards, PY vectors,
#               hypercube grids, poisoned-length differentials)
#   3 faults  : gas/r4audit/faults.py (author's 21 + auditor's 10)
#   4 reach   : gas/audit/ext5/run.sh 30000 11 (non-canonical operand markers, incl. nextAndEq's kernels)
set -e
cd "$(dirname "$0")/../.."
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
$C 'python3 -I ../gas/r4audit/gen.py'
$C 'R4A_FULL=1 R4A_VEC=1 forge test --offline --ffi --match-contract R4AuditTest --gas-limit 9000000000000000000 -vv 2>&1 | grep -E "PASS|FAIL|cases|divergences|Suite result"'
$C 'python3 -I ../gas/r4audit/faults.py'
sh gas/audit/ext5/run.sh 30000 11
