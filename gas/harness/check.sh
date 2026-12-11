#!/bin/sh
# Adoption gate. Run from a worktree root: gas/harness/check.sh [n_mutations] [seed]
# Prints one JSON line per stage; exit 0 only if every stage passes.
#   1 integrity : reference impl, fixtures and pre-existing tests are byte-identical to BASE; harness and
#                 foundry.toml are identical to the orchestrator's `gasopt-harness` tag
#   2 tests     : full forge suite (default profile, revert reasons kept), >= 46 tests, 0 failed
#   3 deploy    : FOUNDRY_PROFILE=deploy build, each of the 4 contracts <= 24576 bytes
#   4 diff      : baseline vs candidate on anvil over mutated calldata (accept/reject + returndata equal)
BASE=e03a00000bc436a902957b3f5593aba115e871fb
N=${1:-4000}; SEED=${2:-1}
cd "$(dirname "$0")/../.." || exit 2
FROZEN="verifier/test verifier/testdata verifier/lib verifier/remappings.txt tools"
chg=$(git diff --name-only --diff-filter=MDRT "$BASE" -- $FROZEN; git diff --name-only "$(git rev-parse gasopt-harness 2>/dev/null || echo HEAD)" -- gas/harness docker-compose.gas.yml verifier/foundry.toml)
if [ -n "$chg" ]; then echo "{\"stage\":\"integrity\",\"ok\":false,\"changed\":\"$(echo $chg)\"}"; exit 1; fi
echo '{"stage":"integrity","ok":true}'
exec docker compose -f docker-compose.gas.yml run --rm -T gas '
# The gas limit is raised because some audit suites run thousands of cases inside one test.
out=$(forge test --offline --threads 4 --fuzz-runs 256 --gas-limit 9000000000000000000 2>&1)
line=$(echo "$out" | grep "test suites" | tail -1)
passed=$(echo "$line" | sed -n "s/.*: \([0-9]*\) tests passed, \([0-9]*\) failed.*/\1/p"); failed=$(echo "$line" | sed -n "s/.*: \([0-9]*\) tests passed, \([0-9]*\) failed.*/\2/p")
if [ "${failed:-1}" != 0 ] || [ "${passed:-0}" -lt 46 ]; then echo "$out" | grep -E "FAIL|Error|error" | head -20; echo "{\"stage\":\"tests\",\"ok\":false,\"passed\":\"$passed\",\"failed\":\"$failed\"}"; exit 1; fi
echo "{\"stage\":\"tests\",\"ok\":true,\"passed\":$passed}"
FOUNDRY_PROFILE=deploy forge build --offline >/tmp/b.log 2>&1 || { grep -E "Error" -A6 /tmp/b.log | head -30; echo "{\"stage\":\"deploy\",\"ok\":false}"; exit 1; }
python3 -I - <<PY || exit 1
import json,sys
names=("LeanVmGroupedTerminalVerifier","LeanVmConstraints","LeanVmExecutionClaims","LeanVmWhirRounds")
sz={n:(len(json.load(open(f"out-deploy/{n}.sol/{n}.json"))["deployedBytecode"]["object"])-2)//2 for n in names}
ok=all(v<=24576 for v in sz.values()); print(json.dumps({"stage":"deploy","ok":ok,"runtime_bytes":sz})); sys.exit(0 if ok else 1)
PY
fx=$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin 2>/dev/null)
python3 -I ../gas/harness/diff.py ../gas/harness/baseline out-deploy '"$N $SEED"' $fx
'
