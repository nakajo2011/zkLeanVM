#!/bin/sh
# Builds the deploy-profile runtime bytecode of LeanVmConstraints for every audit variant into
# gas/decoderfix_audit/build/<name>.hex (not committed). Run from the worktree root; containers only.
#   fix     HEAD                     parent  HEAD~1 (the in-place decoder with the defect = fault f1)
#   ref     upstream ABI-decoding wrapper on HEAD's Grouped library
#   base    gas/harness/baseline (upstream e03a000, deploy profile)
#   f2..f6  injected faults, see variants.py
set -e
cd "$(dirname "$0")/../.."
D=gas/decoderfix_audit
rm -rf $D/build $D/_parent_src && mkdir -p $D/build $D/_parent_src
git archive HEAD~1 verifier/src | tar -x -C $D/_parent_src
docker compose -p decaudit -f docker-compose.gas.yml run --rm -T gas '
set -e
D=../gas/decoderfix_audit
hex() { python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))[\"deployedBytecode\"][\"object\"])" "$1/out-deploy/LeanVmConstraints.sol/LeanVmConstraints.json"; }
build() { # name srcdir [variant]
  rm -rf /tmp/b/$1 && mkdir -p /tmp/b/$1 && cp -r lib foundry.toml remappings.txt /tmp/b/$1/ && cp -r $2 /tmp/b/$1/src
  if [ -n "$3" ]; then python3 -I $D/variants.py $3 $2/leanvm/LeanVmConstraints.sol /tmp/b/$1/src/leanvm/LeanVmConstraints.sol; fi
  (cd /tmp/b/$1 && FOUNDRY_PROFILE=deploy forge build --offline >/dev/null 2>&1) || { echo "build $1 failed"; exit 1; }
  hex /tmp/b/$1 > $D/build/$1.hex
  echo "$1 $(( ($(wc -c < $D/build/$1.hex) - 3) / 2 )) bytes"
}
build fix src &
build parent $D/_parent_src/verifier/src &
build ref src ref &
build f2 src f2 &
wait
build f3 src f3 &
build f4 src f4 &
build f5 src f5 &
build f6 src f6 &
wait
python3 -I -c "import json; b=json.load(open(\"../gas/harness/baseline/LeanVmConstraints.json\"))[\"bytecode\"]; assert b.startswith(\"0x608080604052346015576155a2908161001a8239f35b5f80fdfe\"); r=b[2+2*0x1a:]; assert len(r)==2*0x55a2; print(\"0x\"+r)" > $D/build/base.hex
for f in $D/build/*.hex; do test -s $f || { echo "empty $f"; exit 1; }; done
ls $D/build
'
rm -rf $D/_parent_src
