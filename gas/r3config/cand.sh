#!/bin/sh
# cand.sh <flags w1|d1|base> <variant> <V runs> <C runs> <E runs> <W runs>
# Deploy-profile build (strip, skip test/script, per-contract runs via compilation_restrictions)
# of var/<variant> with the given flags; prints sizes and tx gas on the two bundled fixtures.
f=$1; v=$2; V=$3; C=$4; E=$5; W=$6; n=${f}_${v}_${V}_${C}_${E}_${W}
R=/work/gas/r3config; d=$R/var/$v; cfg=$R/cfg/$n.toml; mkdir -p $R/cfg $R/log
cat > $cfg <<T
[profile.default]
src = "src"
out = "out"
libs = ["lib"]
solc = "0.8.28"
via_ir = true
optimizer = true
optimizer_runs = $V
T
[ $f != base ] && cat >> $cfg <<'T'
[profile.default.optimizer_details]
constantOptimizer = false
yul = true
T
[ $f = w1 ] && cat >> $cfg <<'T'
[profile.default.optimizer_details.yulDetails]
stackAllocation = true
optimizerSteps = "dhfoDgvulfnTUtnIf[xa[r]EscLMVcul [j]Trpeulxa[r]cLgvifMCTUca[r]LSsTFOtfDnca[r]Iulc xa[r]EscLMcCTUtTOntnfDIulLculVcul]jmul[jul] VcTOcul jmul:fDnTOcmuO"
T
cat >> $cfg <<T
[profile.deploy]
revert_strings = "strip"
out = "$R/out/$n"
cache_path = "$R/cache/$n"
skip = ["*/test/**", "*/script/**"]
additional_compiler_profiles = [
  { name = "constraints", optimizer_runs = $C },
  { name = "claims", optimizer_runs = $E },
  { name = "whir", optimizer_runs = $W },
]
compilation_restrictions = [
  { paths = "src/leanvm/LeanVmConstraints.sol", optimizer_runs = $C },
  { paths = "src/leanvm/LeanVmExecutionClaims.sol", optimizer_runs = $E },
  { paths = "src/leanvm/LeanVmWhirRounds.sol", optimizer_runs = $W },
]
T
cd $d
FOUNDRY_CONFIG=$cfg FOUNDRY_PROFILE=deploy forge build --offline --root $d >$R/log/$n.log 2>&1 || { echo "$n BUILD_FAIL $(grep -m1 -i 'error' -A2 $R/log/$n.log | tr '\n' ' ' | cut -c1-200)"; exit 0; }
o=$R/out/$n
g=""
for F in /work/verifier/testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin /work/verifier/testdata/xmss_terminal/calldata.bin; do
g="$g $(python3 -I /work/gas/r2size/mixgas.py $o/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $o/LeanVmConstraints.sol/LeanVmConstraints.json $o/LeanVmExecutionClaims.sol/LeanVmExecutionClaims.json $o/LeanVmWhirRounds.sol/LeanVmWhirRounds.json $F nolimit | python3 -I -c 'import json,sys;j=json.load(sys.stdin);print(j["tx_gas"])')"
done
python3 -I - $o "$n" "$g" <<'P'
import json,sys
o,n,g=sys.argv[1:4]
s=[(len(json.load(open(f"{o}/{c}.sol/{c}.json"))["deployedBytecode"]["object"])-2)//2 for c in ("LeanVmGroupedTerminalVerifier","LeanVmConstraints","LeanVmExecutionClaims","LeanVmWhirRounds")]
print(n, "/".join(map(str,s)), g.strip(), "FITS" if max(s)<=24576-250 else ("fits<250" if max(s)<=24576 else "OVER"))
P
rm -rf $R/cache/$n
