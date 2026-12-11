#!/bin/sh
# Fault injection: each fault must make the audit differential (test/r2foldaudit) fail. Run from worktree root.
docker compose -f docker-compose.gas.yml run --rm -T gas '
for n in 1 2 3 4 5 6 7 8; do
  python3 -I ../gas/audit/r2fold/faults.py . /tmp/fi $n
  (cd /tmp/fi && forge test --offline --gas-limit 9000000000000000000 --match-path test/r2foldaudit/R2FoldAudit.t.sol 2>&1 | grep -E "^\[FAIL|Suite result" | sed "s/(gas.*//" )
done'
