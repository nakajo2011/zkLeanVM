#!/bin/sh
# Trace part of the r2-fold audit (run from the worktree root; containers only).
#  1 stale-read tracer on the 8 fixtures (instrument.py trace), and on the early-rewind FAULT (must report stale reads)
#  2 KECCAK256 sequence (size, output) of the verify tx: pre-change base (default merge-base with gasopt) vs this branch, 8 fixtures
BASE=${1:-$(git merge-base gasopt HEAD)}; echo "pre-change base: $BASE"
git archive $BASE verifier/src | docker compose -f docker-compose.gas.yml run --rm -T gas '
A=/work/gas/audit/r2fold; O=$A/out; mkdir -p $O /tmp/go && tar -x -C /tmp/go && cp -r lib foundry.toml remappings.txt /tmp/go/verifier/
FX="$(ls /work/verifier/testdata/*/calldata.bin /work/verifier/testdata/*/*/calldata.bin /work/gas/holdout/*/calldata.bin)"
python3 -I $A/instrument.py . /tmp/tr/verifier trace >/dev/null && (cd /tmp/tr/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
python3 -I $A/instrument.py . /tmp/tre/verifier trace,early >/dev/null && (cd /tmp/tre/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
(cd /tmp/go/verifier && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
echo "== stale (branch + trace markers)"; python3 -I $A/trace.py /tmp/tr/verifier/out-deploy stale $O/stale.json $FX
echo "== stale (FAULT early rewind)"; python3 -I $A/trace.py /tmp/tre/verifier/out-deploy stale $O/stale_fault.json $FX
echo "== keccak base"; python3 -I $A/trace.py /tmp/go/verifier/out-deploy keccak /tmp/k_go.json $FX | cut -c1-120
echo "== keccak branch"; python3 -I $A/trace.py out-deploy keccak /tmp/k_br.json $FX | cut -c1-120
python3 -I -c "
import json; a=json.load(open(\"/tmp/k_go.json\")); b=json.load(open(\"/tmp/k_br.json\"))
r={k:{\"n\":a[k][\"n\"],\"identical_seq\":a[k][\"seq\"]==b[k][\"seq\"],\"status\":(a[k][\"status\"],b[k][\"status\"]),\"returndata_eq\":a[k][\"returndata\"]==b[k][\"returndata\"],\"gas\":(a[k][\"gasUsed\"],b[k][\"gasUsed\"],b[k][\"gasUsed\"]-a[k][\"gasUsed\"])} for k in a}
print(json.dumps(r,indent=0)); json.dump(r,open(\"$O/keccak_compare.json\",\"w\"),indent=1)"
'
