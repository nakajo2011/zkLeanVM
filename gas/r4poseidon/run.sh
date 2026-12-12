#!/bin/sh
# Round-4 Poseidon AIR / nextAndEq audit. Run from the worktree root; containers only.
#   1 full scale : R4PoseidonTest with R4P_FULL=1 (>= 1e6 random fullRoundPair calls in 4 shards, 1e6 nextAndEq
#                  coordinate steps, 100k partialRounds+matrix16, 20k AIR vectors, exhaustive grids, boundary lanes)
#   2 faults     : gas/r4poseidon/faults.py (20 injected faults, each must fail a structured test)
set -e
cd "$(dirname "$0")/../.."
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
$C 'R4P_FULL=1 forge test --offline --match-contract R4PoseidonTest --gas-limit 9000000000000000000 2>&1 | grep -E "PASS|FAIL|Suite result"'
$C 'python3 -I ../gas/r4poseidon/faults.py'
