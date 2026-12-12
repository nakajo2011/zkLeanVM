#!/bin/sh
# Round-4 Merkle audit: three-way differential (new vs HEAD~1 copy vs round-0 original) plus
# sentinel / sequence / sort / residue suites, in a minimal scratch project in the gas container.
# Run from the worktree root. Containers only.
#   gas/audit/r4merkle_unit.sh [fuzz_runs=2000] [match=.] [mutant_sed_expr]
# FULL=1 enables the exhaustive sizes. mutant_sed_expr is applied to the copied LeanVmMerkle.sol.
set -e
cd "$(dirname "$0")/../.."
RUNS=${1:-2000}; MATCH=${2:-.}; SED=${3:-}; VERB=${VERB:--vv}
docker compose -f docker-compose.gas.yml run --rm -T gas "set -e
rm -rf /tmp/m && mkdir -p /tmp/m/src/leanvm /tmp/m/test
cp -r lib foundry.toml remappings.txt /tmp/m/
cp src/leanvm/LeanVmMerkle.sol /tmp/m/src/leanvm/
cp -r test/audit-merkle test/audit-r4merkle /tmp/m/test/
if [ -n '$SED' ]; then sed -i -e '$SED' /tmp/m/src/leanvm/LeanVmMerkle.sol; cmp -s src/leanvm/LeanVmMerkle.sol /tmp/m/src/leanvm/LeanVmMerkle.sol && { echo MUTANT-NOT-APPLIED; exit 3; }; fi
cd /tmp/m && MERKLE_AUDIT_FULL=${FULL:-0} forge test --gas-limit 9000000000000000000 --offline --match-path 'test/audit-r4merkle/*' --match-test '$MATCH' --fuzz-runs $RUNS $VERB 2>&1 | grep -vE '^\s*$' | tail -60"
