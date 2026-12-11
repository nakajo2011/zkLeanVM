#!/bin/sh
# curve.sh <flagset> <runs...>: per contract X, deploy X from out-r2/<flagset>_<runs>, the others from <flagset>_2000.
fl=$1; shift
F1=testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin; F2=testdata/xmss_terminal/calldata.bin
a(){ echo out-r2/$1/$2.sol/$2.json; }
for r in "$@"; do for X in V C E W; do
  v=${fl}_2000; c=$v; e=$v; w=$v; t=${fl}_$r
  case $X in V) v=$t;; C) c=$t;; E) e=$t;; W) w=$t;; esac
  g1=$(python3 -I ../gas/r2size/mixgas.py $(a $v LeanVmGroupedTerminalVerifier) $(a $c LeanVmConstraints) $(a $e LeanVmExecutionClaims) $(a $w LeanVmWhirRounds) $F1 nolimit)
  g2=$(python3 -I ../gas/r2size/mixgas.py $(a $v LeanVmGroupedTerminalVerifier) $(a $c LeanVmConstraints) $(a $e LeanVmExecutionClaims) $(a $w LeanVmWhirRounds) $F2 nolimit)
  echo "$fl $r $X $g1 $g2"
done; done
