#!/bin/sh
# mkcand.sh <name> <C runs> <E runs> <W runs> [flags toml] -> cfg/cand_<name>.toml (deploy profile out-r2/cand_<name>)
n=$1; c=$2; e=$3; w=$4; src=${5:-flags_foundry.toml}
awk '/^\[profile.deploy\]/{exit} {print}' $src > cfg/cand_$n.toml
cat >> cfg/cand_$n.toml <<T
[profile.deploy]
revert_strings = "strip"
out = "out-r2/cand_$n"
cache_path = "cache-r2/cand_$n"
skip = ["*/test/**", "*/script/**"]
additional_compiler_profiles = [
  { name = "constraints", optimizer_runs = $c },
  { name = "claims", optimizer_runs = $e },
  { name = "whir", optimizer_runs = $w },
]
compilation_restrictions = [
  { paths = "src/leanvm/LeanVmConstraints.sol", optimizer_runs = $c },
  { paths = "src/leanvm/LeanVmExecutionClaims.sol", optimizer_runs = $e },
  { paths = "src/leanvm/LeanVmWhirRounds.sol", optimizer_runs = $w },
]
T
