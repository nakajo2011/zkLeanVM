#!/bin/sh
# Step 5 of run.sh: instrumented end-to-end builds (instrument.py) against gas/harness/baseline via mut.py.
#   canon,poison,live : N mutations per fixture; any marker or divergence fails
#   canonlow,poison   : positive control - canonical threshold 2^20, markers MUST fire on the valid fixtures
#   poison,live,release / poison,release : FAULT - cache released after prepare; fixtures MUST break
N=${N:-4000}
docker compose -f docker-compose.gas.yml run --rm -T gas '
A=/work/gas/r4whiraudit; FX="$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)"
for f in canon,poison,live canonlow,poison poison,live,release poison,release; do
  python3 -I $A/instrument.py . /tmp/i_$f/verifier $f >/dev/null && (cd /tmp/i_$f/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
  n=0; [ $f = canon,poison,live ] && n='$N'
  echo "== $f n=$n"
  python3 -I ../gas/audit/r2fold/mut.py ../gas/harness/baseline /tmp/i_$f/verifier/out-deploy $n 43 $A/out/mut_$(echo $f | tr , _).json $FX | tail -9 | cut -c1-400
done'
