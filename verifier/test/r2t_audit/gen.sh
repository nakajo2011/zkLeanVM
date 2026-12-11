#!/bin/sh
# Regenerates StepNew.sol (over src) and StepOrig.sol (over orig/, byte-identical to HEAD~1 src).
cd "$(dirname "$0")"
sed -e 's#__NAME__#StepNew#g' -e 's#__TPATH__#../../src#g' StepRunner.tmpl > StepNew.sol
sed -e 's#__NAME__#StepOrig#g' -e 's#__TPATH__#./orig#g' StepRunner.tmpl > StepOrig.sol
