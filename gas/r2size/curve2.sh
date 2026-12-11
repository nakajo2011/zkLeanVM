#!/bin/sh
# curve2.sh <refdir> <X> <dir>...: deploy X from each dir, others from refdir.
F1=testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin; F2=testdata/xmss_terminal/calldata.bin
a(){ echo $1/$2.sol/$2.json; }
ref=$1; X=$2; shift 2
for t in "$@"; do
  v=$ref; c=$ref; e=$ref; w=$ref
  case $X in V) v=$t;; C) c=$t;; E) e=$t;; W) w=$t;; esac
  for F in $F1 $F2; do
  g=$(python3 -I ../gas/r2size/mixgas.py $(a $v LeanVmGroupedTerminalVerifier) $(a $c LeanVmConstraints) $(a $e LeanVmExecutionClaims) $(a $w LeanVmWhirRounds) $F nolimit)
  echo "$X $t $(basename $(dirname $F)) $g"; done
done
