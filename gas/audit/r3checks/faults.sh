#!/bin/sh
# Fault injection: for each fault in faults.py (or the ids given as arguments), a minimal copy of verifier/
# (src, lib, the r3audit and r3checks tests) gets the fault in src/, xnew is regenerated (expose.sh), and the
# audit + author tests run; prints the failing tests per fault. Run from the worktree root. Containers only.
# FAULTS_DIR picks the scratch directory so several runs can go in parallel.
D=${FAULTS_DIR:-_faults}; IDS="$*"
docker compose -f docker-compose.gas.yml run --rm -T gas '
S=/work/gas/audit/r3checks; W=$S/'"$D"'/verifier; IDS="'"$IDS"'"
[ -n "$IDS" ] || IDS=$(python3 -I $S/faults.py list | cut -d" " -f1)
for f in $IDS; do
  rm -rf $S/'"$D"' && mkdir -p $W/test
  cp -r /work/verifier/src /work/verifier/lib /work/verifier/foundry.toml /work/verifier/remappings.txt $W/
  cp -r /work/verifier/test/r3checks /work/verifier/test/r3audit $W/test/
  python3 -I $S/faults.py $W $f >/dev/null || { echo "$f: NOT APPLIED"; continue; }
  (cd $W && $S/expose.sh >/dev/null && forge test --offline --gas-limit 100000000000000 --fuzz-runs 30 --no-match-test Debug 2>&1 \
     | grep -E "^\[FAIL" | grep -oE "\] test[A-Za-z0-9_]+" | cut -c3- | sort -u | tr "\n" " " > /tmp/fails)
  n=$(wc -w < /tmp/fails); echo "$f: caught_by=$n :: $(cat /tmp/fails)"
done
rm -rf $S/'"$D"
