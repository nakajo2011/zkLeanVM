#!/bin/sh
# Fault injection: for each fault in faults.py (or the ids given), a scratch copy of verifier/ (src, lib,
# testdata, the r4whir tests and the end-to-end fixture test) gets the fault and the tests run; prints the
# failing tests per fault. Run from the worktree root. Containers only.
IDS="$*"
docker compose -f docker-compose.gas.yml run --rm -T gas '
S=/work/gas/r4whir; W=/tmp/f/verifier; IDS="'"$IDS"'"
[ -n "$IDS" ] || IDS=$(python3 -I $S/faults.py list | cut -d" " -f1)
for f in $IDS; do
  rm -rf /tmp/f && mkdir -p $W/test
  cp -r /work/verifier/src /work/verifier/lib /work/verifier/testdata /work/verifier/foundry.toml /work/verifier/remappings.txt $W/
  cp -r /work/verifier/test/r4whir /work/verifier/test/r2foldaudit /work/verifier/test/r2fold /work/verifier/test/audit /work/verifier/test/r3weights /work/verifier/test/LeanVmGroupedTerminal_KeccakPow28T6.t.sol $W/test/
  python3 -I $S/faults.py $W $f >/dev/null || { echo "$f: NOT APPLIED"; continue; }
  (cd $W && forge test --offline --gas-limit 9000000000000000000 2>&1 \
     | grep -E "^\[FAIL" | grep -oE "\] test[A-Za-z0-9_]+" | cut -c3- | sort -u | tr "\n" " " > /tmp/fails)
  n=$(wc -w < /tmp/fails); echo "$f: caught_by=$n :: $(cat /tmp/fails)"
done'
