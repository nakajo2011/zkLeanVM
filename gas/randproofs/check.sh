#!/bin/sh
# Original vs candidate verifier on fresh valid proofs: gas/randproofs/check.sh <dir> [n_mutations=200] [seed=1]
# Builds the current deploy bytecode, then runs check.py over every <dir>/**/calldata.bin (relative to the
# worktree root, or absolute inside it). Writes <dir>/check.jsonl; exit 1 on any failure.
DIR=${1:?usage: check.sh <dir> [n_mutations] [seed]}; N=${2:-200}; SEED=${3:-1}
cd "$(dirname "$0")/../.." || exit 2
ROOT=$PWD
case "$DIR" in /*) ;; *) DIR="$ROOT/$DIR" ;; esac
REL=${DIR#"$ROOT"/}
docker compose -f docker-compose.gas.yml run --rm -T gas "
FOUNDRY_PROFILE=deploy forge build --offline >/tmp/b.log 2>&1 || { tail -30 /tmp/b.log; exit 1; }
fx=\$(find /work/$REL -name calldata.bin | sort)
python3 -I ../gas/randproofs/check.py ../gas/harness/baseline out-deploy $N $SEED \$fx
" | tee "$DIR/check.jsonl"
