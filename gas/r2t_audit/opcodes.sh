#!/bin/sh
# Opcode-class diff HEAD~1 vs HEAD on the two metric fixtures (run from worktree root).
set -e
cd "$(dirname "$0")/../.."
rm -rf gas/r2t_audit/_orig_src && mkdir -p gas/r2t_audit/_orig_src gas/r2t_audit/out
git archive HEAD~1 verifier/src | tar -x -C gas/r2t_audit/_orig_src
docker compose -f docker-compose.gas.yml run --rm -T gas 'set -e
mkdir -p /tmp/o && cp -r lib foundry.toml remappings.txt /tmp/o/ && cp -r ../gas/r2t_audit/_orig_src/verifier/src /tmp/o/src
(cd /tmp/o && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1)
FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1
for fx in testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin testdata/xmss_terminal/calldata.bin; do t=$(basename $(dirname $fx))
 (cd /tmp/o && python3 -I /work/gas/profile/trace.py /tmp/o/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json /work/verifier/$fx /tmp/o /tmp/to_$t.json >/dev/null)
 python3 -I /work/gas/profile/trace.py /work/verifier/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json /work/verifier/$fx /work/verifier /tmp/tc_$t.json >/dev/null
 python3 -I ../gas/audit/opcode_diff.py /tmp/to_$t.json /tmp/tc_$t.json > ../gas/r2t_audit/out/opcode_diff_$t.md
 python3 -I ../tools/verifier-gas/txgas.py /tmp/o/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$fx cancun | tail -1 > ../gas/r2t_audit/out/txgas_$t.txt
 python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/$fx cancun | tail -1 >> ../gas/r2t_audit/out/txgas_$t.txt
done'
rm -rf gas/r2t_audit/_orig_src
