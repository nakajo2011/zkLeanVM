#!/bin/sh
# Fault injection for the round-4 Merkle change, scored against BOTH suites:
# A = gas/audit/merkle_unit.sh (first audit), B = gas/audit/r4merkle_unit.sh (this audit).
#   gas/audit/r4merkle_faults.sh [faults_file=gas/audit/r4merkle_faults.txt] [fuzz_runs=500]
cd "$(dirname "$0")/../.."
F=${1:-gas/audit/r4merkle_faults.txt}; R=${2:-500}
caught() { echo "$1" | grep -qE "[1-9][0-9]* failed|Compiler run failed|Error"; }
while IFS= read -r e; do
  a=$(gas/audit/merkle_unit.sh $R . "$e" 2>&1 </dev/null)
  b=$(gas/audit/r4merkle_unit.sh $R . "$e" 2>&1 </dev/null)
  if echo "$a" | grep -q MUTANT-NOT-APPLIED; then echo "NOT-APPLIED $e"; continue; fi
  ra=survived; caught "$a" && ra="CAUGHT($(echo "$a" | grep -oE '\[FAIL[^]]*\] test[A-Za-z]+' | sed 's/.*\] //' | sort -u | tr '\n' ' '))"
  rb=survived; caught "$b" && rb="CAUGHT($(echo "$b" | grep -oE '\[FAIL[^]]*\] test[A-Za-z]+' | sed 's/.*\] //' | sort -u | tr '\n' ' '))"
  echo "A=$ra | B=$rb | $e"
done < "$F"
