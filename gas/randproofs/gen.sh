#!/bin/sh
# Fresh random valid calldata: gas/randproofs/gen.sh <count> <seed>
#   -> gas/randproofs/out/<seed>/<name>/{profiles.json,calldata.bin,prove.log} and out/<seed>/manifest.jsonl
# Plans with plan.py (gas container), proves with prover/examples/randproof.rs (rust:1 container, volumes
# holdout-rustup / holdout-cargo), one proof at a time. Resumable: a proof whose calldata exists is skipped.
# Each manifest line: name, exact command, parameters, bytes, wall seconds and peak RSS (from the prover).
COUNT=${1:?usage: gen.sh <count> <seed>}; SEED=${2:?usage: gen.sh <count> <seed>}
cd "$(dirname "$0")/../.." || exit 2
OUT=gas/randproofs/out/$SEED; EXP=gas/randproofs/out/explore
mkdir -p "$OUT" "$EXP"
rust() {
  docker run --rm -u 1000:1000 -e HOME=/tmp -e CARGO_HOME=/cargo -v holdout-rustup:/usr/local/rustup \
    -v holdout-cargo:/cargo -v "$PWD":/work -w /work/prover rust:1 "$@"
}
rust cargo build --release --offline --example randproof 2>&1 | grep -E "^error" -A10 && exit 1
for d in $(grep -o '"[0-9][0-9]"' gas/randproofs/profiles/lift_for_d.json | tr -d '"'); do
  [ -s "$EXP/$d.jsonl" ] || rust ./target/release/examples/randproof explore "$d" > "$EXP/$d.jsonl"
done
[ -s "$OUT/plan.jsonl" ] || docker compose -f docker-compose.gas.yml run --rm -T gas \
  "python3 -I ../gas/randproofs/plan.py $COUNT $SEED ../$OUT ../$EXP" || exit 1
paste "$OUT/plan.tsv" "$OUT/plan.jsonl" | while IFS="$(printf '\t')" read -r name args line; do
  args=$(echo "$args" | sed "s#PROFILES#/work/$OUT/$name/profiles.json#; s#OUT#/work/$OUT/$name/calldata.bin#")
  [ -s "$OUT/$name/calldata.bin" ] && continue
  cmd="./target/release/examples/randproof $args"
  echo "[$(date +%T)] $name: $cmd" >&2
  rust $cmd > "$OUT/$name/prove.log" 2>&1
  stats=$(grep '^RANDPROOF ' "$OUT/$name/prove.log" | sed 's/^RANDPROOF //')
  [ -n "$stats" ] || { stats='{"failed": true}'; rm -f "$OUT/$name/calldata.bin"; tail -3 "$OUT/$name/prove.log" >&2; }
  echo "{\"name\": \"$name\", \"command\": \"(cd prover && cargo run --release --example randproof -- $(echo "$args" | sed "s#/work/#../#g"))\", \"plan\": $line, \"result\": $stats}" >> "$OUT/manifest.jsonl"
done
echo "done: $(grep -c '"seconds"' "$OUT/manifest.jsonl") proved, $(grep -c '"failed"' "$OUT/manifest.jsonl") failed" >&2
