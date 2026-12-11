#!/bin/sh
# Ext5 audit: build a copy of verifier/ whose changed ext5 kernels (mulAdd, mul, square, eq,
# cubeE) revert with marker 0xa0d17 when any operand lane is >= p, then run the test suite and
# fixtures + mutated calldata against it. Run from the worktree root.
docker compose -f docker-compose.gas.yml run --rm -T gas '
A=../gas/audit/ext5; I=../gas/profile/out/ext5-audit/instr/verifier
python3 -I $A/instrument.py . $I && cd $I && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1 &&
forge test --offline --fuzz-runs 256 --no-match-contract Ext5AuditDiffTest 2>&1 | grep -E "FAIL|test suites"
cd /work/verifier && fx=$(ls $PWD/testdata/*/calldata.bin $PWD/testdata/*/*/calldata.bin $PWD/../gas/holdout/*/calldata.bin 2>/dev/null)
python3 -I $A/reach.py $I/out-deploy '"${1:-4000} ${2:-7}"' $fx'
