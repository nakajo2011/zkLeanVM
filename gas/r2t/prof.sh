#!/bin/sh
# usage: prof.sh <fixture calldata> <out> [functions]  (cwd verifier/)
f=$1; o=$2; shift 2
python3 -I ../tools/verifier-gas/profile.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$f $PWD "$@" > $o 2>&1
