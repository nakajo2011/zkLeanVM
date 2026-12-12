#!/bin/sh
# Runs verifier/test/decoderfix against src with LeanVmConstraints.sol replaced by each injected
# fault (parent = HEAD~1, the original defect; f2..f6 see variants.py). Every fault must fail at
# least one test. Run from the worktree root; containers only.
set -e
cd "$(dirname "$0")/../.."
D=gas/decoderfix_audit
git show HEAD~1:verifier/src/leanvm/LeanVmConstraints.sol > $D/_parent_constraints.sol
docker compose -p decaudit -f docker-compose.gas.yml run --rm -T gas '
D=../gas/decoderfix_audit
run() { # name
  W=/tmp/f/$1; rm -rf $W && mkdir -p $W/test && cp -r lib foundry.toml remappings.txt src $W/ && cp -r test/decoderfix $W/test/
  rm -f $W/test/decoderfix/R3AuditE2E*.t.sol $W/test/decoderfix/OrigFixDec.sol $W/test/decoderfix/OrigAbi.sol
  if [ $1 = parent ]; then cp $D/_parent_constraints.sol $W/src/leanvm/LeanVmConstraints.sol
  elif [ $1 != fix ]; then python3 -I $D/variants.py $1 src/leanvm/LeanVmConstraints.sol $W/src/leanvm/LeanVmConstraints.sol; fi
  (cd $W && forge test --offline 2>&1 | grep -E "^\[FAIL" | sed "s/(gas.*//; s/^/$1 /" | sort -u; cd $W && forge test --offline 2>&1 | grep -E "^Suite result" | sed "s/^/$1 /")
}
for v in fix parent f2 f3 f4 f5 f6; do run $v & done; wait'
rm -f $D/_parent_constraints.sol
