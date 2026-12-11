# Holdout fixtures

Valid `verify(program, proof)` calldata that optimization workers never tune against.
`gas/harness/check.sh` picks up every `gas/holdout/*/calldata.bin` and runs the baseline-vs-candidate
differential on it. All were produced at commit e03a000 (BASE) and accepted by the unmodified
baseline verifier (`txgas.py ... cancun`, `rejects_corrupted: true`).

Generation (Rust container, from `prover/`; the drivers are `prover/examples/holdout_xmss.rs` and
`prover/examples/holdout_step.rs`, which write to the given path and never to `verifier/testdata`):

```sh
docker run --rm -u 1000:1000 -e HOME=/tmp -e CARGO_HOME=/cargo \
  -v holdout-rustup:/usr/local/rustup -v holdout-cargo:/cargo -v "$PWD":/work -w /work/prover rust:1 \
  cargo run --release --example holdout_xmss -- <signatures> <profiles.json> <key seed offset> <message seed> <slot> <out>
# key seed of signer i = offset + i (u64 LE in bytes 0..8); message[i] = 31*i + message seed (mod 256)
```

The terminal node's WHIR column is (queries, query PoW, folding PoW) per round, then final (queries, PoW).

| name | how generated (`cargo run --release ...`) | profile | node WHIR | calldata bytes | baseline tx gas | baseline execution gas |
|---|---|---|---|---|---|---|
| xmss_n1_demo90n3 | `--example holdout_xmss -- 1 profiles/demo_90_n3.json 1000 7 111 <out>` | demo_90_n3 (90-bit, node rate 1/8, PoW 28) | (42,28,0) (18,28,0) (13,28,0); (10,28) | 120,484 | 8,924,512 | 7,110,420 |
| xmss_n12_demo90n3g24 | `--example holdout_xmss -- 12 profiles/demo_90_n3_g24.json 2000 42 37 <out>` | demo_90_n3_g24 (90-bit, node rate 1/8, PoW 24); aggregate tables outgrow `min_table_logs` ([14,9,12]) | (45,24,0) (19,24,0) (14,24,0); (11,21) | 129,348 (> 128 KB) | 9,270,267 | 7,319,259 |
| xmss_n6_demo90n2 | `--example holdout_xmss -- 6 profiles/demo_90_n2.json 3000 99 5 <out>` | demo_90_n2 (90-bit, node rate 1/4, PoW 28) | (63,28,0) (21,28,0) (14,28,0); (11,27) | 150,628 (> 128 KB) | 10,309,039 | 8,051,271 |
| xmss_n3_upstream100zk | `--example holdout_xmss -- 3 profiles/upstream_100_zk.json 4000 200 111 <out>` | upstream_100_zk (100-bit, ZK application layer, node rate 1/64) | (25,28,0) (15,28,0) (12,25,4); (10,23) | 100,356 | 7,959,399 | 6,427,023 |
| xmss_n5_upstream100 | `--example holdout_xmss -- 5 profiles/upstream_100.json 5000 123 64 <out>` | upstream_100 (100-bit, node rate 1/64) | (25,28,0) (15,28,0) (12,25,4); (10,23) | 101,476 | 7,955,248 | 6,415,848 |
| step_upstream100zk | `--example holdout_step -- profiles/upstream_100_zk.json 7 <out>` | upstream_100_zk; recursive-step path (`terminal::step_calldata`, statement node over two salted `StepProgram`s, shape 20/[19,18,15], one chain of 2 steps, one of 1) | (25,28,0) (15,28,0) (12,25,4); (10,23) | 102,340 | 8,007,647 | 6,443,539 |

Notes
- Proving re-runs are not guaranteed to be byte-identical (the ZK layer draws randomness), so these files are the reference, not the commands.
- Peak prover memory: ~2.9 GiB (demo profiles), ~15 GiB (upstream profiles, terminal node).
