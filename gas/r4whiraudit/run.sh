#!/bin/sh
# Audit of v/r4-whir (3de643f). Run from the worktree root; containers only. Logs in gas/r4whiraudit/out/.
#  1 forge   : test/r4whiraudit (poisoned shape enumeration vs the byte-identical HEAD~1 copies) + test/r4whir
#  2 eq_ref  : big-integer reference over anvil (eq_ref.py): lane grids + >= 1e6 random eq, >= 1e6 Horner points
#  3 e2e     : shape_fuzz (full + statement focus) vs gas/harness/baseline over the 8 fixtures
#  4 keccak  : Keccak input sequence vs a deploy build of HEAD~1
#  5 instr   : canon+poison+live build, mut.py N/fixture vs baseline (markers = non-canonical value reached a
#              changed kernel, or a cache read while released); release fault must break the fixtures
#  6 faults  : faults.sh (author's 16 + audit's 9)
set -e
cd "$(dirname "$0")/../.."
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
O=gas/r4whiraudit/out; mkdir -p $O
FX='$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)'
N=${N:-4000}
$C "forge test --offline --gas-limit 9000000000000000000 --match-path 'test/r4*/*' -vv 2>&1 | grep -E '^\[|Suite|tests passed|compared|reverted|accepted'" > $O/forge.txt
$C "mkdir -p /tmp/b/test && cp -r src lib foundry.toml remappings.txt /tmp/b/ && cp -r test/r4whir test/r4whiraudit /tmp/b/test/ && cd /tmp/b && forge build --offline >/dev/null 2>&1 && python3 -I /work/gas/r4whiraudit/eq_ref.py 41 1000000 1000000 /work/$O/eq_ref.json" > $O/eq_ref.txt 2>&1
$C "FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
python3 -I ../gas/audit/shape_fuzz.py ../gas/harness/baseline out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json 41 2500 ../$O/shape_fuzz_full.json $FX
python3 -I ../gas/r3audit/shape_fuzz_stmt.py ../gas/harness/baseline out-deploy out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json 42 6000 ../$O/shape_fuzz_stmt.json $FX" > $O/shape_fuzz.txt 2>&1
rm -rf gas/r4whiraudit/_orig_src && mkdir -p gas/r4whiraudit/_orig_src
git archive HEAD~1 verifier/src | tar -x -C gas/r4whiraudit/_orig_src
$C "set -e; mkdir -p /tmp/o && cp -r lib foundry.toml remappings.txt /tmp/o/ && cp -r ../gas/r4whiraudit/_orig_src/verifier/src /tmp/o/src
(cd /tmp/o && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
python3 -I ../gas/audit/keccak_seq.py /tmp/o/out-deploy out-deploy $FX" > $O/keccak_seq.txt 2>&1
rm -rf gas/r4whiraudit/_orig_src
gas/r4whiraudit/instr.sh > $O/instr.txt 2>&1
gas/r4whiraudit/faults.sh > $O/faults.txt 2>&1
