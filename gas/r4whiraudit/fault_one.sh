#!/bin/sh
# One fault (a:<id> author's gas/r4whir/faults.py, m:<id> audit's gas/r4whiraudit/faults.py); see faults.sh.
f=$1; set=${f%%:*}; id=${f#*:}; W=/tmp/f_$id/verifier
rm -rf /tmp/f_$id && mkdir -p $W/test
cp -r /work/verifier/src /work/verifier/lib /work/verifier/testdata /work/verifier/foundry.toml /work/verifier/remappings.txt $W/
for t in ref r4whir r4whiraudit r2foldaudit r2fold audit audit-merkle r3weights MerkleDiff.t.sol MerkleMutationDiff.t.sol LeanVmGroupedTerminal_KeccakPow28T6.t.sol; do
  cp -r /work/verifier/test/$t $W/test/; done
if [ $set = a ]; then S=/work/gas/r4whir/faults.py; else S=/work/gas/r4whiraudit/faults.py; fi
python3 -I $S $W $id >/dev/null || { echo "$f: NOT APPLIED"; exit 0; }
(cd $W && forge test --offline --gas-limit 9000000000000000000 > /tmp/log_$id 2>&1; grep -q "Compiler run failed" /tmp/log_$id && echo COMPILE_FAILED; grep -E "^\[FAIL" /tmp/log_$id | grep -oE "\] test[A-Za-z0-9_]+" | cut -c3- | sort -u | tr "\n" " " > /tmp/fails_$id)
echo "$f: caught_by=$(wc -w < /tmp/fails_$id) :: $(cat /tmp/fails_$id)"
rm -rf /tmp/f_$id
