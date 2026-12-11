#!/bin/sh
# Unit differential audit of LeanVmMerkle (v/merkle) against the gasopt-harness original, in a
# minimal scratch project inside the gas container (only the Merkle library + the audit test
# are compiled). Run from the worktree root. Containers only.
#   gas/audit/merkle_unit.sh [fuzz_runs=2000] [match=.] [mutant_sed_expr]
# mutant_sed_expr (optional) is applied to the copied src/leanvm/LeanVmMerkle.sol to check that
# the harness catches injected faults.
set -e
cd "$(dirname "$0")/../.."
RUNS=${1:-2000}; MATCH=${2:-.}; SED=${3:-}; VERB=${VERB:--vv}
docker compose -f docker-compose.gas.yml run --rm -T gas "set -e
rm -rf /tmp/m && mkdir -p /tmp/m/src/leanvm /tmp/m/test
cp -r lib foundry.toml remappings.txt /tmp/m/
cp src/leanvm/LeanVmMerkle.sol /tmp/m/src/leanvm/
cp -r test/audit-merkle /tmp/m/test/
if [ -n '$SED' ]; then sed -i -e '$SED' /tmp/m/src/leanvm/LeanVmMerkle.sol; cmp -s src/leanvm/LeanVmMerkle.sol /tmp/m/src/leanvm/LeanVmMerkle.sol && { echo MUTANT-NOT-APPLIED; exit 3; }; fi
cd /tmp/m && MERKLE_AUDIT_FULL=${FULL:-0} forge test --gas-limit 9000000000000000000 --offline --match-path 'test/audit-merkle/*' --match-test '$MATCH' --fuzz-runs $RUNS $VERB 2>&1 | grep -vE '^\s*$' | tail -60"
