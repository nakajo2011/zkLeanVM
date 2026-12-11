#!/bin/sh
# build.sh <tag> <runs> <flags: base|w1>  (inside container, cwd verifier/) -> out-r2/<tag>
tag=$1; runs=$2; fl=$3; [ -n "$PROJ" ] && cd $PROJ
cfg=/work/gas/r2size/cfg/${PFX}$tag.toml
cat > $cfg <<T
[profile.default]
src = "src"
out = "out"
libs = ["lib"]
solc = "0.8.28"
via_ir = true
optimizer = true
optimizer_runs = $runs
revert_strings = "strip"
skip = ["*/test/**", "*/script/**"]
T
if [ "$fl" = w1 ]; then cat >> $cfg <<'T'
[profile.default.optimizer_details]
constantOptimizer = false
yul = true
[profile.default.optimizer_details.yulDetails]
stackAllocation = true
optimizerSteps = "dhfoDgvulfnTUtnIf[xa[r]EscLMVcul [j]Trpeulxa[r]cLgvifMCTUca[r]LSsTFOtfDnca[r]Iulc xa[r]EscLMcCTUtTOntnfDIulLculVcul]jmul[jul] VcTOcul jmul:fDnTOcmuO"
T
fi
FOUNDRY_CONFIG=$cfg FOUNDRY_OUT=out-r2/$tag FOUNDRY_CACHE_PATH=cache-r2/$tag forge build --offline --root "$PWD" >/tmp/$tag.log 2>&1 || { tail -20 /tmp/$tag.log; exit 1; }
python3 -I - $tag <<'P'
import json,sys
t=sys.argv[1]
print(t, {n[6:9]:(len(json.load(open(f"out-r2/{t}/{n}.sol/{n}.json"))["deployedBytecode"]["object"])-2)//2 for n in ("LeanVmGroupedTerminalVerifier","LeanVmConstraints","LeanVmExecutionClaims","LeanVmWhirRounds")})
P
