#!/bin/sh
# Fault injection for the round-4 Merkle change: each line of faults.txt is a sed expression applied by
# gas/audit/merkle_unit.sh to a scratch copy; a fault counts as caught when the audit suite fails.
cd "$(dirname "$0")/../.."
c=0; t=0
while IFS= read -r e; do
  t=$((t+1))
  out=$(gas/audit/merkle_unit.sh ${1:-2000} . "$e" 2>&1 </dev/null); echo "$out" | grep -E "Suite result|failed;|Error" | tail -2 | sed "s/^/    /"
  if echo "$out" | grep -q "MUTANT-NOT-APPLIED"; then echo "NOT-APPLIED $e"; continue; fi
  if echo "$out" | grep -qE "[1-9][0-9]* failed|Compiler run failed|Error"; then c=$((c+1)); echo "CAUGHT $e"; else echo "SURVIVED $e"; fi
done < gas/r4merkle/faults.txt
echo "caught $c / $t"
