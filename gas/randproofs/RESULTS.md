# Random valid proofs: original vs candidate verifier

The question: was the optimized verifier fitted to the few proofs it was checked against? Before this run,
the accept path had seen 8 valid proofs (2 in `verifier/testdata`, 6 in `gas/holdout`). All 8 have the same
verifier-visible shape: d = 23, fold schedule 5-4-4-4, 3 WHIR rounds, node tables (17, 15|16, 13|14).

The Solidity verifier's control flow depends on the shape parameters, not on what was proved. So this run
sweeps the shape, and varies the witness (keys, message, slot) only as a control. Proofs come from
`prover/examples/randproof.rs`, planned by `plan.py`.

The node size d is moved through the lift profile, as recorded in `profiles/lift_for_d.json`. The terminal
node verifies the lift, so a heavier lift grows the node's memory, its tables and its stacked polynomial.
The example's copy of the node step gives the fixed-program polynomial the node's own dimension. That
dimension can only grow: d >= 23 is forced because the spark program occupies 2^22 entries.

## Result

| | seed 1 | seed 2 | total |
|---|---|---|---|
| valid proofs generated (0 failed) | 48 | 40 | 88 |
| both builds ACCEPT, identical returndata (program id) | 48 | 40 | 88 |
| mutations checked (about 200 per proof), accept/reject + returndata agreement | 9,582 | 7,996 | 17,578 |
| divergences | 0 | 0 | **0** |

- There are 81 distinct verifier-visible shape signatures. A signature is the node memory/tables, the WHIR
  config and rounds, the rate, and the program and prefix dimensions.
- Of the mutated calldata, both builds accept the same items:
  - The 3 trailing-byte extensions (the ABI ignores trailing bytes).
  - In 4 proofs, one change to a verifying-key word: `finalRound.ood` (s1/30, s2/11), `finalRound.foldingPow`
    (s2/29), `finalRound.generator` (s2/17, one bit in a high byte), and a non-canonical `rounds[4].generator`
    (+p, s2/29).
  - The final round's `ood` and `foldingPow` are never read; they only enter the program id.
  - The two generator cases are accepted by the original too, so they are a property of the reference
    verifier, not of the optimization. They are noted here for follow-up and not investigated further.

Reproduce: `gas/randproofs/check.sh gas/randproofs/fixtures` (13 committed proofs). For the full set, regenerate
with `gen.sh 48 1` and `gen.sh 40 2`, then run `check.sh gas/randproofs/out/<seed>`.

## Gas: the saving depends on the fold schedule

The ~26% saving holds for the 5/4 schedule of every existing proof. It falls as soon as a leaf fold has a
width other than 16 or 32 scalars. Leaves of 2^fold scalars go through the rewritten table kernels
`tableFold16` / `tableFold32` only for fold 4 or 5. Every other width takes the generic `foldLeaf` loop, whose
code is byte-identical to the original (`git show e03a000:verifier/src/leanvm/LeanVmWhir.sol`, function
`foldLeaf`).

- The 5/4 schedule saves 23.7–27.9% (14 proofs, median 25.9%). This holds across d = 23..27, rates 1..6 and
  PoW 0..28.
- The 63 proofs with a fold of 6 or more save 12.6–22.4%. The 22.4% is schedule 5-8, with one round.
  These proofs carry 0.18–1.7 MB of calldata and need 16M–476M gas.
- The 25 proofs whose folds are all 5 or less save 17.6–27.9%. The low end is schedule 3-5-5-5-5, whose
  width-8 base leaves also take the generic loop.
- Over all 88 proofs: min 12.58%, median 15.14%, max 27.88%.

I did not profile how gas splits between that loop and the hashing of wide leaves. Every proof with a fold
of 6 or more carries at least 177 KB of calldata, above the 128 KB transaction size limit, so their lower
saving has little practical weight. The saving is stable across every parameter except the leaf width.

"fold path": kernels only = both folds in {4, 5}; mixed = one of them; generic only = neither.

| first fold, next fold | fold path | proofs | saving % min / median / max |
|---|---|---|---|
| 3, 3 | generic only | 2 | 19.86 / 21.43 / 21.43 |
| 3, 5 | mixed | 1 | 17.63 / 17.63 / 17.63 |
| 3, 7 | generic only | 2 | 16.03 / 18.71 / 18.71 |
| 3, 8 | generic only | 1 | 16.44 / 16.44 / 16.44 |
| 3, 9 | generic only | 1 | 14.81 / 14.81 / 14.81 |
| 4, 3 | mixed | 1 | 21.82 / 21.82 / 21.82 |
| 4, 4 | kernels only | 2 | 22.36 / 22.72 / 22.72 |
| 4, 5 | kernels only | 1 | 21.59 / 21.59 / 21.59 |
| 4, 6 | mixed | 1 | 18.58 / 18.58 / 18.58 |
| 4, 7 | mixed | 1 | 18.36 / 18.36 / 18.36 |
| 4, 9 | mixed | 2 | 14.23 / 15.29 / 15.29 |
| 5, 3 | mixed | 2 | 24.01 / 24.47 / 24.47 |
| 5, 4 | kernels only | 14 | 23.66 / 25.92 / 27.88 |
| 5, 5 | kernels only | 2 | 24.3 / 24.88 / 24.88 |
| 5, 6 | mixed | 1 | 19.81 / 19.81 / 19.81 |
| 5, 8 | mixed | 1 | 22.38 / 22.38 / 22.38 |
| 6, 3 | generic only | 3 | 15.61 / 16.32 / 16.61 |
| 6, 4 | mixed | 1 | 17.39 / 17.39 / 17.39 |
| 6, 6 | generic only | 2 | 15.05 / 15.59 / 15.59 |
| 6, 7 | generic only | 1 | 14.57 / 14.57 / 14.57 |
| 6, 8 | generic only | 2 | 14.34 / 15.76 / 15.76 |
| 6, 9 | generic only | 1 | 14.87 / 14.87 / 14.87 |
| 7, 5 | mixed | 2 | 14.0 / 15.63 / 15.63 |
| 7, 6 | generic only | 2 | 14.01 / 14.39 / 14.39 |
| 7, 7 | generic only | 2 | 15.14 / 15.95 / 15.95 |
| 7, 8 | generic only | 2 | 15.21 / 15.92 / 15.92 |
| 8, 3 | generic only | 2 | 13.72 / 13.91 / 13.91 |
| 8, 5 | mixed | 1 | 13.33 / 13.33 / 13.33 |
| 8, 6 | generic only | 3 | 13.41 / 13.88 / 14.11 |
| 8, 7 | generic only | 1 | 14.74 / 14.74 / 14.74 |
| 8, 8 | generic only | 3 | 13.57 / 13.86 / 13.95 |
| 9, 3 | generic only | 6 | 12.69 / 13.63 / 13.82 |
| 9, 4 | mixed | 2 | 13.13 / 13.2 / 13.2 |
| 9, 5 | mixed | 5 | 12.95 / 13.63 / 14.0 |
| 9, 6 | generic only | 3 | 12.79 / 13.33 / 13.46 |
| 9, 7 | generic only | 7 | 12.58 / 13.09 / 13.65 |
| 9, 8 | generic only | 2 | 13.52 / 13.7 / 13.7 |

## Shape coverage: existing 8 vs existing 8 + 88 new

| parameter | existing 8 | existing 8 + new |
|---|---|---|
| d = WHIR variables (committed polynomials) | 23 | 23..27 (5 values) |
| d parity | odd | even, odd (2 values) |
| node log memory | 19 | 19, 20, 21, 22 (4 values) |
| node table logs (exec, ext, poseidon) | (17,15,13), (17,16,13), (17,16,14) (3 values) | (17,15,13), (17,16,13), (17,16,14), (18,16,15), (18,17,16), (19,18,17), (19,20,18) (7 values) |
| grouped sumcheck rounds (max height) | 17 | 17, 18, 19, 20 (4 values) |
| WHIR rounds (+ final) | 3 | 1..6 (6 values) |
| fold schedule | (5,4,4,4) | (3,3,3,3,3,3,3), (3,5,5,5,5), (3,7,7), (3,8,8), (3,9,9), (4,3,3,3,3,3), (4,4,4,4,4), (4,5,5,5), (4,6,6,6), (4,7,7), (4,9,9), (5,3,3,3,3,3), (5,3,3,3,3,3,3), (5,4,4), (5,4,4,4), (5,4,4,4,4), (5,5,5,5), (5,6,6,6), (5,8), (6,3,3,3,3,3), (6,4,4), (6,6,6), (6,7,7), (6,8,8), (6,9), (7,5,5), (7,6,6), (7,7), (7,7,7), (7,8), (8,3,3,3,3), (8,3,3,3,3,3), (8,5,5,5), (8,6,6), (8,7), (8,8), (8,8,8), (9,3,3), (9,3,3,3), (9,3,3,3,3), (9,4,4,4), (9,5), (9,5,5), (9,5,5,5), (9,6,6), (9,7), (9,7,7), (9,8) (48 values) |
| first fold | 5 | 3..9 (7 values) |
| next fold | 4 | 3..9 (7 values) |
| final sumcheck rounds | 6 | 0..10 (11 values) |
| rate (log inv) | 2, 3, 6 (3 values) | 1..6 (5 values) |
| commitment OOD | 1 | 1, 2 (2 values) |
| round OOD | (1,1,1) | (1,1), (1,1,1), (1,1,1,1), (1,1,1,1,1), (1,1,1,1,1,1), (1,1,2), (1,), (2,2), (2,2,2,2), (2,2,2,2,2,2) (10 values) |
| first-round queries | 25, 42, 45, 63 (4 values) | 25..261 (48 values) |
| final queries | 10, 11 (2 values) | 9..75 (24 values) |
| starting folding PoW | 0 | 0..27 (17 values) |
| query PoW (rounds, final) | (24,24,24,21), (28,28,25,23), (28,28,28,27), (28,28,28,28) (4 values) | (0,0), (0,0,0), (0,0,0,0), (0,0,0,0,0,0), (16,16), (16,16,15), (16,16,16), (16,16,16,12), (16,16,16,14,13), (16,16,16,16), (16,16,16,16,15), (16,16,16,16,15,16,12), (16,16,16,16,16,16), (16,16,16,16,16,16,16), (20,20), (20,20,17), (20,20,18), (20,20,18,17), (20,20,19), (20,20,19,20,18), (20,20,20), (20,20,20,20), (20,20,20,20,18,20), (20,20,20,20,19), (20,20,20,20,20,19), (20,20,20,20,20,20), (24,24), (24,24,22), (24,24,24), (24,24,24,21), (24,24,24,22), (24,24,24,22,24), (24,24,24,24,24,22), (28,28), (28,28,25), (28,28,25,23), (28,28,26), (28,28,28), (28,28,28,27), (28,28,28,27,25), (28,28,28,28), (28,28,28,28,27,28,25) (42 values) |
| folding PoW per round | (0,0,0), (0,0,4) (2 values) | (0,0), (0,0,0), (0,0,0,0), (0,0,0,0,0), (0,0,0,0,0,0), (0,0,0,1), (0,0,4), (0,4,0,0,0), (0,), (1,0,0,5,1), (10,13,8), (10,), (11,1), (12,2), (12,), (13,2,7), (13,), (15,13,13,12,16,16), (15,13,16), (15,), (16,15), (17,14,18,17), (18,7), (2,0), (2,5,0,2,12), (2,), (20,13), (24,19), (4,6), (5,1), (5,8), (7,5,10), (8,2), (8,4), (8,8,13,9,7,12), (9,0), (9,2,0,1,0), (9,8), (9,) (39 values) |
| tree heights | (20,20,20,20,19,18), (21,21,21,21,20,19), (24,24,24,24,23,22) (3 values) | (15,15,15,12,11), (15,15,15,12,11,10), (15,15,15,13), (15,15,15,13,12), (15,15,15,14), (16,16,16,10), (16,16,16,10,9), (16,16,16,14), (16,16,16,14,13), (16,16,16,15,14), (16,16,16,17,16,15), (16,16,16,18), (16,16,16,19,18,17), (17,17,17,11,10), (17,17,17,12), (17,17,17,14,13), (17,17,17,16,15), (17,17,17,16,15,14,13,12), (17,17,17,17), (17,17,17,17,16), (17,17,17,19,18,17,16), (17,17,17,20,19,18), (18,18,18,10), (18,18,18,14,13), (18,18,18,15), (18,18,18,15,14), (18,18,18,16,15), (18,18,18,16,15,14), (18,18,18,17,16), (18,18,18,19,18), (18,18,18,19,18,17), (18,18,18,21,20,19,18), (18,18,18,22,21,20,19), (19,19,19,11), (19,19,19,13,12), (19,19,19,14), (19,19,19,14,13), (19,19,19,15), (19,19,19,15,14), (19,19,19,17), (19,19,19,18,17,16,15,14), (20,20,20,11,10), (20,20,20,14), (20,20,20,15,14), (20,20,20,17,16), (20,20,20,18,17), (20,20,20,19,18,17,16,15), (20,20,20,20,19,18), (20,20,20,20,19,18,17,16), (20,20,20,21,20), (21,21,21,14,13), (21,21,21,15,14,13), (21,21,21,16,15), (21,21,21,16,15,14), (21,21,21,17,16), (21,21,21,18,17,16,15,14), (21,21,21,21,20,19), (22,22,22,17,16,15), (22,22,22,19,18), (22,22,22,19,18,17,16), (22,22,22,20,19,18,17), (22,22,22,21,20,19), (22,22,22,21,20,19,18), (22,22,22,21,20,19,18,17), (23,23,23,14,13), (23,23,23,20,19,18,17), (23,23,23,23,22,21,20,19,18), (24,24,24,15,14), (24,24,24,16,15), (24,24,24,19,18), (24,24,24,22,21,20,19,18,17), (24,24,24,23,22,21,20,19,18), (24,24,24,24,23,22) (73 values) |
| leaf widths (lanes) | (32,32,32,80,80,80) | (128,128,128,1280), (128,128,128,160,160), (128,128,128,320,320), (128,128,128,640), (128,128,128,640,640), (16,16,16,160,160,160), (16,16,16,2560,2560), (16,16,16,320,320,320), (16,16,16,40,40,40,40,40), (16,16,16,640,640), (16,16,16,80,80,80,80), (256,256,256,1280), (256,256,256,1280,1280), (256,256,256,160,160,160), (256,256,256,320,320), (256,256,256,40,40,40,40), (256,256,256,40,40,40,40,40), (256,256,256,640), (32,32,32,1280), (32,32,32,160,160,160), (32,32,32,320,320,320), (32,32,32,40,40,40,40,40), (32,32,32,40,40,40,40,40,40), (32,32,32,80,80), (32,32,32,80,80,80), (32,32,32,80,80,80,80), (512,512,512,1280), (512,512,512,160), (512,512,512,160,160), (512,512,512,160,160,160), (512,512,512,320,320), (512,512,512,40,40), (512,512,512,40,40,40), (512,512,512,40,40,40,40), (512,512,512,640), (512,512,512,640,640), (512,512,512,80,80,80), (64,64,64,1280,1280), (64,64,64,2560), (64,64,64,320,320), (64,64,64,40,40,40,40,40), (64,64,64,640,640), (64,64,64,80,80), (8,8,8,1280,1280), (8,8,8,160,160,160,160), (8,8,8,2560,2560), (8,8,8,40,40,40,40,40,40), (8,8,8,640,640) (48 values) |
| openings codec | 1 | 1 |
| bytecode log (node program) | 17 | 17 |
| program dims (spark, lift, node) | (22,21,21) | (22,21,21) |
| fixed-program data length | 8388608 | 8388608 |
| statement prefix lengths | (1,2) | (1,2), (2,3), (3,4), (4,5), (5,6) (5 values) |
| spark / lift point lengths | (22,21) | (22,21) |
| calldata bytes | 100356..150628 (8 values) | 100356..2247364 (95 values) |
| est. Merkle hashes | 2296, 2822, 3007, 3610 (4 values) | 1599..13998 (80 values) |

### (a) Shape parameters with a single value in all 96 valid proofs
- Openings codec = 1.
- Node program: bytecode log 17, ending pc 131071, program dims (spark, lift, node) = (22, 21, 21).
- Fixed-program data length = 2^23; spark / lift bytecode-claim point lengths = (22, 21).
- Grouped mode tag and batching PoW (2 bits).
- The node AIR: 3 tables with fixed column and constraint counts; its statement structure (selector counts,
  `isNext` statements, which statements have an empty point).
- The final round's fold always equals `nextFold`, and every non-first round uses `nextFold`. The Solidity
  config holds one `nextFold`, so a per-round schedule cannot be expressed.

### (b) Shape parameters with a limited range (see the table above)

| parameter | values seen | what the contract allows |
|---|---|---|
| d (WHIR variables) | 23..27, both parities | 23 is the prover minimum (fixed programs); 27 is the largest this 31 GiB host can prove (14 GiB); d = 28 needs about 28 GiB |
| node log memory | 19..22 | 16..26 |
| node table logs | exec 17..19, ext 15..20, poseidon 13..18 | 8..26 / 8..22 |
| grouped sumcheck rounds | 17..20 | — |
| WHIR rounds | 1..6 | at least 1 |
| first fold / next fold | 3..9 / 3..9 | prover validation allows 3..9 |
| final sumcheck rounds | 0..10 | — |
| rate | 1..6 | prover allows 1..6 |
| commitment / round OOD | 1..2 | prover allows 1..4; its grid never derives 3 or 4 |
| queries per round | 9..261 | under 400 |
| query PoW | 0..28 | — |
| folding PoW | 0..24, including non-zero in early rounds | — |
| starting folding PoW | 0..27 | — |
| tree heights | 9..24 | — |
| base / extension leaf widths | 8..512 / 40..2560 lanes | — |
| statement prefix lengths | (1,2)..(5,6) | — |

### (c) Data-dependent branches (a witness can steer them)

Probes are in a copy of the candidate source (`branches.py`). Each cell counts how often each outcome occurred.

| site | existing 8 (8 proofs) | new (88 proofs) |
|---|---|---|
| 10 sampleBase reject (1) / accept (0) | never reached | never reached |
| 11 sampleExt5Packed 4-lane chunk rejected (1) / taken (0) | 0: 812, 1: 54 | 0: 9014, 1: 834 |
| 12 sampleExt5Packed single candidate rejected (1) / accepted (0) | 0: 32, 1: 22 | 0: 531, 1: 303 |
| 20 weights inner == ONE (1) / not (0) | 0: 48, 1: 16 | 0: 528, 1: 176 |
| 21 weights common == ONE (1) / not (0) | 0: 48, 1: 16 | 0: 528, 1: 176 |
| 22 packed eq product acc == ONE (1) / not (0) | 0: 565, 1: 40 | 0: 6350, 1: 440 |
| 23 eq cache: even-distance reuse (0) / odd -> rebuild (1) / first (2) / no base points (3) | 0: 16, 2: 8 | 0: 57, 1: 83, 2: 88 |
| 24 statement with empty point (1) / not (0) | 0: 96, 1: 16 | 0: 1046, 1: 176 |
| 25 hornerFrom acc == 0 start (1) / acc != 0 (0) | 0: 152, 1: 368 | 0: 1651, 1: 4082 |
| 26 LogUp GKR padding 0/1 skipped (1) / combined (0) | never reached | never reached |
| 27 grouped LogUp num == ONE (1) / general (0) | 0: 112, 1: 368 | 0: 1232, 1: 4048 |
| 30 Merkle batches with duplicate indices | 1 of 32 batches (1 proofs), 1 in all | 13 of 316 batches (12 proofs), 47 in all |
| 31 Merkle batches with leaf sibling pairs | 0 of 32 batches (0 proofs), 0 in all | 18 of 316 batches (14 proofs), 47 in all |
| 40 leaf fold width (16, 32 kernels; others generic) | 16: 320, 32: 876 | 8: 3251, 16: 2716, 32: 5432, 64: 4337, 128: 2975, 256: 3667, 512: 8625 |

What the counts show:
- Hit on both sides even by the existing 8:
  - transcript rejection sampling (`sampleExt5Packed`, chunk path and single-candidate path)
  - `inner == ONE` and `common == ONE`, at a fixed ratio of 1 in 4, so the statement structure decides
    them, not the data
  - packed `acc == ONE`
  - `hornerFrom` `acc == 0`
  - grouped LogUp `num == ONE`
- Reached for the first time by the new proofs:
  - duplicate Merkle query indices: 13 batches; the existing 8 had 1
  - leaf sibling pairs: 18 batches; the existing 8 had 0
  - eq-cache rebuild at an odd distance: 83; the existing 8 had 0
  - generic leaf widths 8, 64, 128, 256 and 512
- Tree heights were not recorded per Merkle batch, so I do not know at which heights the duplicates and sibling
  pairs occurred. The existing 8 (heights 20..24) had 1 duplicate and no sibling pair.
- Never reached by any valid proof: `sampleBase`'s rejection loop (sampleBase is not called on this path) and
  the LogUp GKR padding skip (`LeanVmLogUp` is not on the grouped path).
- Not measured: adjacency of query indices above the leaf level of the Merkle frontier walk (this lives in
  Yul inside `_openCanonical*`).

## Verifier paths still not exercised by any valid proof
- WHIR code outside the deployed three-commitment path: `verify`, `verifyTwoCommitments`, `stir`,
  `stirTwoCommitments`, and openings codec 0.
- Node program shapes other than the terminal program's: bytecode log other than 17, program dims other than
  (22, 21, 21), memory log outside 19..22, table heights outside the ranges above.
  - These are fixed by the node program. Changing them needs a different terminal circuit.
  - d < 23 is impossible with the 2^22-entry spark program.
- OOD counts 3 and 4; queries at or above 262; d above 27.
- A different fold per round. Not expressible: one `nextFold` covers every round after the first.
- Interleaved-selector weights (`interleavedWeight`) and any statement mix other than the terminal program's.
- `sampleBase` rejection and the LogUp GKR padding skip.

## Generation cost (rust:1 container, one proof at a time, 16 cores)

| kind | proofs | wall s | peak RSS GiB |
|---|---|---|---|
| control (demo_90_n3, witness only) | 6 | 41..148 | 2.8 |
| step (recursive path, chains 1..3) | 8 | 77..180 | 5.3..7.4 |
| stock demo_90_n2 / n3 / n3_g24 | 4 | 30..74 | 2.8 |
| stock upstream_100 / upstream_100_zk | 2 | 52..65 | 13.8..14.8 |
| d = 23 / 24 / 25 / 26 / 27 | 5 / 5 / 4 / 4 / 4 | 22..81 | 2.8..5.2 / 2.1..3.0 / 3.7..4.1 / 6.3..7.2 / 12.2..13.9 |
| WHIR-shape sweep at d = 23 | 46 | 25..70 | 2.8..6.6 |

Total proving time was 69 minutes for 88 proofs. Some times are inflated, because the checker ran
concurrently for part of seed 2.

## Files
- `gen.sh <count> <seed>`: plans the run (`plan.py`) and proves into `out/<seed>/<name>/` (not committed).
  It records the exact command, parameters, bytes, seconds and peak RSS in `out/<seed>/manifest.jsonl`.
- `check.sh <dir> [n_mutations] [seed]`: original (`gas/harness/baseline`) vs candidate (deploy build) on one
  anvil. It uses diff.py's oracle and mutation generator, plus `--no-request-size-limit` and a 3.5e9 gas cap.
- `describe.py` decodes the verifier-visible shape. `report.py` and `branch_summary.py` produce the tables
  here. `branches.py` holds the branch probes.
- `profiles/lift_for_d.json` holds the lift profiles that set d. `profiles/s<seed>_<name>.json` holds every
  proof's full profile set.
- `results/`: manifests, plans, checker output and branch counts of both seeds.
- `fixtures/`: 13 committed proofs.
  - Under 600 KB each, 3.4 MB in all.
  - They cover d = 23..27 (both parities), 1..6 WHIR rounds and 10 fold schedules.
  - Schedules include 3-3…, 4-4…, 5-5…, 5-8, 6-3…, 6-4…, 7-7… and 4-6…, plus the step path, OOD 2 and
    non-zero early folding PoW.

Rerun with a new seed:

    gas/randproofs/gen.sh 48 <seed>
    gas/randproofs/check.sh gas/randproofs/out/<seed> 200 1

## Per-proof results (seed/name)

| proof | d | mem / tables | schedule | rate | queries (rounds; final) | qPoW / fPoW | heights | bytes | prove s | peak GiB | orig gas | cand gas | saving % | muts (orig acc) | ok |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1/00_xmss_d23 | 23 | 19 / 17,16,13 | 8-8+7 | 2 | 81; 33 | 0,0 / 0:0 | 12..17 | 513,124 | 31.3 | 5.15 | 110,529,179 | 95,105,580 | 13.95 | 201 (3) | yes |
| 1/01_xmss_d24 | 24 | 20 / 18,16,15 | 9-3-3-3+6 | 2 | 63,16,13; 11 | 28,28,28,27 / 0:0,0,0 | 17..20 | 486,820 | 54.4 | 2.3 | 143,395,787 | 123,950,191 | 13.56 | 183 (3) | yes |
| 1/02_xmss_d25 | 25 | 20 / 18,17,16 | 6-7-7+5 | 1 | 183,31; 16 | 20,20,18 / 15:4,6 | 17..20 | 486,788 | 25.7 | 3.69 | 73,040,433 | 62,401,420 | 14.57 | 198 (3) | yes |
| 1/03_xmss_d26 | 26 | 21 / 19,18,17 | 5-5-5-5+6 | 1 | 191,38,22; 15 | 16,16,16,16 / 16:13,2,7 | 19..22 | 405,956 | 38.5 | 7.17 | 22,054,313 | 16,694,112 | 24.3 | 205 (3) | yes |
| 1/04_xmss_d27 | 27 | 22 / 19,20,18 | 9-7-7+4 | 1 | 209,51; 21 | 0,0,0 / 0:0,0 | 14..19 | 1,702,468 | 49.6 | 12.15 | 475,658,781 | 415,806,060 | 12.58 | 177 (3) | yes |
| 1/05_xmss_d23 | 23 | 19 / 17,15,13 | 4-5-5-5+4 | 3 | 45,45,19; 13 | 24,24,24,22 / 0:0,0,0 | 15..22 | 164,132 | 30.5 | 2.83 | 10,769,543 | 8,444,506 | 21.59 | 206 (3) | yes |
| 1/06_xmss_d24 | 24 | 20 / 18,16,15 | 9-5+10 | 1 | 155; 20 | 24,24 / 3:0 | 16..18 | 1,118,628 | 21.7 | 2.14 | 348,054,967 | 301,403,964 | 13.4 | 186 (3) | yes |
| 1/07_xmss_d25 | 25 | 20 / 18,17,16 | 6-3-3-3-3-3+4 | 2 | 91,91,46,31,23; 19 | 20,20,20,20,20,20 / 15:9,2,0,1,0 | 14..21 | 298,980 | 29.3 | 4.11 | 40,455,076 | 34,141,584 | 15.61 | 202 (3) | yes |
| 1/08_xmss_d26 | 26 | 21 / 19,18,17 | 9-7-7+3 | 1 | 147,21; 12 | 28,28,25 / 4:0,0 | 16..18 | 1,147,140 | 45.3 | 6.34 | 330,295,924 | 288,275,081 | 12.72 | 172 (3) | yes |
| 1/09_xmss_d27 | 27 | 22 / 19,20,18 | 6-8-8+5 | 1 | 187,31; 15 | 28,28,26 / 27:24,19 | 18..22 | 643,780 | 74.7 | 12.99 | 85,680,787 | 73,390,542 | 14.34 | 204 (3) | yes |
| 1/10_xmss_d23 | 23 | 19 / 17,16,13 | 7-7-7+2 | 4 | 46,31; 16 | 0,0,0 / 0:0,0 | 14..20 | 278,180 | 31.1 | 5.16 | 42,436,615 | 36,009,865 | 15.14 | 204 (3) | yes |
| 1/11_xmss_d24 | 24 | 20 / 18,16,15 | 9-6-6+3 | 1 | 175,175; 29 | 24,24,24 / 14:5,1 | 9..16 | 1,456,260 | 25.0 | 2.14 | 413,040,331 | 357,974,840 | 13.33 | 191 (3) | yes |
| 1/12_xmss_whir | 23 | 19 / 17,15,13 | 3-3-3-3-3-3-3+2 | 4 | 32,25,18,14,12,10; 9 | 28,28,28,28,27,28,25 / 0:0,0,0,0,0,0 | 17..24 | 127,140 | 68.7 | 6.25 | 10,803,178 | 8,487,958 | 21.43 | 206 (3) | yes |
| 1/13_xmss_whir | 23 | 19 / 17,15,13 | 3-9-9+2 | 4 | 47,47; 16 | 28,28,28 / 19:16,15 | 14..24 | 747,268 | 57.5 | 5.71 | 66,146,233 | 56,350,542 | 14.81 | 206 (3) | yes |
| 1/14_xmss_whir | 23 | 19 / 17,16,13 | 7-5-5+6 | 4 | 44,29; 18 | 24,24,24 / 8:8,2 | 16..20 | 186,916 | 31.3 | 5.15 | 32,435,756 | 27,366,418 | 15.63 | 199 (3) | yes |
| 1/15_xmss_whir | 23 | 19 / 17,16,13 | 6-6-6+5 | 1 | 167,55; 21 | 28,28,28 / 12:11,1 | 13..18 | 406,116 | 42.8 | 5.16 | 66,110,528 | 56,160,317 | 15.05 | 203 (3) | yes |
| 1/16_xmss_whir | 23 | 19 / 17,16,13 | 8-3-3-3-3+3 | 2 | 73,21,17,14; 12 | 28,28,28,27,25 / 2:0,0,0,0 | 16..19 | 343,076 | 56.6 | 5.16 | 88,102,743 | 75,845,393 | 13.91 | 196 (3) | yes |
| 1/17_xmss_whir | 23 | 19 / 17,15,13 | 5-8+10 | 2 | 57; 29 | 24,24 / 0:0 | 14..20 | 282,532 | 25.6 | 2.84 | 26,800,336 | 20,801,129 | 22.38 | 206 (3) | yes |
| 1/18_xmss_whir | 23 | 19 / 17,15,13 | 4-6-6-6+1 | 3 | 72,53,24; 16 | 16,16,16,12 / 14:15,13,16 | 15..22 | 275,140 | 30.5 | 2.83 | 20,919,503 | 17,032,486 | 18.58 | 205 (3) | yes |
| 1/19_xmss_whir | 23 | 19 / 17,16,13 | 4-4-4-4-4+3 | 4 | 41,33,21,15; 12 | 20,20,20,20,19 / 0:0,0,0,0 | 17..23 | 146,020 | 34.7 | 5.15 | 9,987,820 | 7,718,360 | 22.72 | 206 (3) | yes |
| 1/20_xmss_whir | 23 | 19 / 17,15,13 | 4-3-3-3-3-3+4 | 3 | 54,33,23,18,15; 13 | 20,20,20,20,20,19 / 2:0,4,0,0,0 | 17..22 | 163,524 | 28.6 | 2.85 | 11,605,891 | 9,073,635 | 21.82 | 206 (3) | yes |
| 1/21_xmss_whir | 23 | 19 / 17,16,13 | 7-8+8 | 3 | 41; 41 | 20,20 / 0:0 | 11..19 | 346,916 | 32.0 | 5.15 | 48,545,144 | 40,816,410 | 15.92 | 206 (3) | yes |
| 1/22_xmss_whir | 23 | 19 / 17,16,13 | 8-6-6+3 | 2 | 61,18; 11 | 20,20,17 / 0:0,0 | 15..17 | 305,476 | 33.4 | 5.16 | 76,097,683 | 65,363,423 | 14.11 | 199 (3) | yes |
| 1/23_xmss_whir | 23 | 19 / 17,16,13 | 6-6-6+5 | 2 | 81,54; 21 | 0,0,0 / 0:0,0 | 13..19 | 275,748 | 31.9 | 5.16 | 39,244,984 | 33,127,021 | 15.59 | 203 (3) | yes |
| 1/24_xmss_whir | 23 | 19 / 17,15,13 | 7-6-6+4 | 2 | 91,46; 21 | 20,20,20 / 13:2,0 | 13..18 | 344,708 | 25.0 | 2.85 | 65,347,113 | 55,943,613 | 14.39 | 204 (3) | yes |
| 1/25_xmss_whir | 23 | 19 / 17,15,13 | 8-8+7 | 1 | 187; 62 | 28,28 / 23:15 | 10..16 | 1,026,596 | 36.4 | 2.85 | 242,016,874 | 209,186,044 | 13.57 | 200 (3) | yes |
| 1/26_xmss_whir | 23 | 19 / 17,15,13 | 9-3-3-3+5 | 4 | 51,41,29; 23 | 20,20,20,20 / 19:10,13,8 | 14..18 | 425,444 | 25.2 | 2.83 | 119,172,685 | 102,928,310 | 13.63 | 197 (3) | yes |
| 1/27_xmss_whir | 23 | 19 / 17,15,13 | 6-3-3-3-3-3+2 | 3 | 54,33,23,18,15; 13 | 0,0,0,0,0,0 / 0:0,0,0,0,0 | 15..20 | 177,604 | 26.3 | 2.85 | 24,950,484 | 20,805,436 | 16.61 | 203 (3) | yes |
| 1/28_xmss_whir | 23 | 19 / 17,16,13 | 4-9-9+1 | 4 | 38,38; 13 | 16,16,15 / 0:0,0 | 13..23 | 615,844 | 34.7 | 5.15 | 53,251,481 | 45,111,388 | 15.29 | 206 (3) | yes |
| 1/29_xmss_whir | 23 | 19 / 17,15,13 | 9-8+6 | 4 | 44; 20 | 24,24 / 8:2 | 15..18 | 441,956 | 26.5 | 2.85 | 110,037,921 | 94,960,006 | 13.7 | 197 (3) | yes |
| 1/30_xmss_whir | 23 | 19 / 17,16,13 | 6-4-4+9 | 3 | 64,24; 18 | 16,16,16 / 8:8,4 | 20..21 | 183,876 | 34.4 | 5.16 | 27,975,587 | 23,111,306 | 17.39 | 203 (4) | yes |
| 1/31_xmss_whir | 23 | 19 / 17,16,13 | 4-9-9+1 | 1 | 183,183; 21 | 20,20,20 / 13:9,0 | 10..20 | 2,247,364 | 33.2 | 5.16 | 204,973,781 | 175,812,113 | 14.23 | 206 (3) | yes |
| 1/32_xmss_whir | 23 | 19 / 17,16,13 | 9-3-3+8 | 3 | 57,57; 34 | 16,16,16 / 0:0,0 | 13..17 | 458,660 | 32.3 | 5.14 | 133,447,721 | 114,999,222 | 13.82 | 198 (3) | yes |
| 1/33_xmss_whir | 23 | 19 / 17,16,13 | 9-7+7 | 1 | 205; 34 | 0,0 / 0:0 | 13..15 | 1,492,036 | 34.3 | 5.15 | 463,728,973 | 402,985,179 | 13.1 | 194 (3) | yes |
| 1/34_xmss_whir | 23 | 19 / 17,15,13 | 9-5-5+4 | 4 | 44,18; 13 | 24,24,22 / 8:5,8 | 18..19 | 365,668 | 27.5 | 2.85 | 102,169,729 | 88,235,916 | 13.64 | 199 (3) | yes |
| 1/35_xmss_whir | 23 | 19 / 17,16,13 | 8-6-6+3 | 2 | 91,91; 26 | 0,0,0 / 0:0,0 | 10..17 | 537,092 | 33.3 | 5.15 | 120,576,022 | 103,844,463 | 13.88 | 202 (3) | yes |
| 1/36_xmss_whir | 23 | 19 / 17,15,13 | 9-7+7 | 2 | 95; 27 | 16,16 / 14:13 | 14..16 | 752,388 | 25.2 | 2.85 | 219,073,641 | 189,969,604 | 13.29 | 196 (3) | yes |
| 1/37_xmss_whir | 23 | 19 / 17,15,13 | 8-6-6+3 | 1 | 217,43; 22 | 16,16,15 / 16:9,8 | 13..16 | 922,468 | 25.6 | 2.85 | 254,294,637 | 220,197,014 | 13.41 | 190 (3) | yes |
| 1/38_stock_demo_90_n3 | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 121,220 | 74.3 | 2.85 | 8,938,051 | 6,620,550 | 25.93 | 205 (3) | yes |
| 1/39_stock_demo_90_n3_g24 | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 45,19,14; 11 | 24,24,24,21 / 0:0,0,0 | 19..21 | 129,796 | 29.6 | 2.83 | 9,280,989 | 6,904,961 | 25.6 | 204 (3) | yes |
| 1/40_stock_upstream_100 | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 6 | 25,15,12; 10 | 28,28,25,23 / 0:0,0,4 | 22..24 | 101,444 | 64.5 | 13.83 | 7,958,981 | 5,871,811 | 26.22 | 206 (3) | yes |
| 1/41_step | 23 | 19 / 17,16,13 | 9-3-3+8 | 1 | 151,75; 38 | 16,16,16 / 0:0,0 | 12..15 | 1,072,996 | 95.5 | 5.29 | 339,967,941 | 295,083,152 | 13.2 | 191 (3) | yes |
| 1/42_step | 23 | 19 / 17,16,13 | 9-5-5+4 | 4 | 29,17; 11 | 24,24,22 / 0:0,0 | 15..18 | 254,116 | 82.3 | 5.29 | 69,114,926 | 59,441,525 | 14.0 | 196 (3) | yes |
| 1/43_step | 23 | 19 / 17,16,13 | 9-7-7+0 | 3 | 43,19; 10 | 16,16,16 / 0:0,0 | 13..17 | 403,524 | 87.7 | 5.31 | 105,376,452 | 90,989,936 | 13.65 | 197 (3) | yes |
| 1/44_step | 23 | 19 / 17,16,13 | 7-7+9 | 3 | 54; 21 | 0,0 / 0:0 | 17..19 | 231,108 | 76.6 | 5.28 | 42,805,524 | 35,976,675 | 15.95 | 203 (3) | yes |
| 1/45_control | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 121,380 | 41.4 | 2.83 | 8,942,028 | 6,624,520 | 25.92 | 204 (3) | yes |
| 1/46_control | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 122,468 | 85.9 | 2.85 | 8,970,513 | 6,651,198 | 25.85 | 206 (3) | yes |
| 1/47_control | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 120,740 | 72.6 | 2.85 | 8,929,572 | 6,615,221 | 25.92 | 205 (3) | yes |
| 2/00_xmss_d23 | 23 | 19 / 17,15,13 | 9-4-4-4+2 | 2 | 102,23,17; 14 | 0,0,0,0 / 0:0,0,0 | 16..19 | 759,908 | 32.3 | 2.85 | 229,391,519 | 199,116,779 | 13.2 | 196 (3) | yes |
| 2/01_xmss_d24 | 24 | 20 / 18,16,15 | 3-5-5-5-5+1 | 1 | 134,45,19,13; 9 | 24,24,24,22,24 / 0:0,0,0,0 | 16..22 | 287,076 | 36.3 | 3.04 | 19,967,194 | 16,447,722 | 17.63 | 206 (3) | yes |
| 2/02_xmss_d25 | 25 | 20 / 18,17,16 | 9-5-5-5+1 | 2 | 91,23,16; 12 | 20,20,18,17 / 15:7,5,10 | 17..19 | 716,964 | 35.1 | 3.73 | 203,667,345 | 177,287,198 | 12.95 | 180 (3) | yes |
| 2/03_xmss_d26 | 26 | 21 / 19,18,17 | 7-5-5+9 | 1 | 261,58; 29 | 0,0,0 / 0:0,0 | 17..20 | 774,436 | 39.1 | 6.44 | 162,113,651 | 139,424,627 | 14.0 | 193 (3) | yes |
| 2/04_xmss_d27 | 27 | 22 / 19,20,18 | 9-6-6+6 | 1 | 197,195; 33 | 24,24,24 / 24:18,7 | 12..19 | 1,733,508 | 79.6 | 12.24 | 462,421,935 | 403,275,785 | 12.79 | 186 (3) | yes |
| 2/05_xmss_d23 | 23 | 19 / 17,15,13 | 8-7+8 | 4 | 49; 33 | 24,24 / 19:10 | 14..19 | 319,428 | 34.3 | 2.86 | 68,343,746 | 58,272,684 | 14.74 | 200 (3) | yes |
| 2/06_xmss_d24 | 24 | 20 / 18,16,15 | 8-8-8+0 | 2 | 73,21; 11 | 28,28,26 / 3:0,0 | 14..18 | 485,764 | 47.0 | 2.33 | 100,235,883 | 86,340,142 | 13.86 | 200 (3) | yes |
| 2/07_xmss_d25 | 25 | 20 / 18,17,16 | 5-5-5-5+5 | 1 | 253,234,46; 26 | 0,0,0,0 / 0:0,0,0 | 14..21 | 656,644 | 24.5 | 3.86 | 37,172,215 | 27,925,123 | 24.88 | 203 (3) | yes |
| 2/08_xmss_d26 | 26 | 21 / 19,18,17 | 9-3-3-3-3+5 | 1 | 151,22,17,14; 12 | 16,16,16,16,15 / 0:0,0,0,0 | 18..21 | 1,122,948 | 28.6 | 6.27 | 333,486,377 | 291,152,145 | 12.69 | 175 (3) | yes |
| 2/09_xmss_d27 | 27 | 22 / 19,20,18 | 5-3-3-3-3-3-3+4 | 1 | 225,54,36,27,22,18; 16 | 16,16,16,16,15,16,12 / 16:15,13,13,12,16,16 | 18..23 | 502,852 | 81.0 | 13.93 | 28,504,674 | 21,660,902 | 24.01 | 203 (3) | yes |
| 2/10_xmss_whir | 23 | 19 / 17,15,13 | 3-7-7+6 | 4 | 36,24; 12 | 20,20,20 / 0:0,0 | 18..24 | 185,572 | 42.0 | 6.64 | 16,481,130 | 13,398,302 | 18.71 | 205 (3) | yes |
| 2/11_xmss_whir | 23 | 19 / 17,15,13 | 5-4-4+10 | 3 | 55,55; 28 | 28,28,28 / 17:12,2 | 16..21 | 181,924 | 69.9 | 2.85 | 16,137,257 | 11,638,734 | 27.88 | 205 (4) | yes |
| 2/12_xmss_whir | 23 | 19 / 17,16,13 | 9-5+9 | 2 | 83; 33 | 28,28 / 13:9 | 14..16 | 632,868 | 36.5 | 5.15 | 190,407,158 | 164,448,529 | 13.63 | 195 (3) | yes |
| 2/13_xmss_whir | 23 | 19 / 17,15,13 | 4-7-7+5 | 2 | 71,36; 15 | 20,20,19 / 0:0,0 | 15..21 | 266,852 | 29.1 | 2.83 | 20,793,838 | 16,975,980 | 18.36 | 206 (3) | yes |
| 2/14_xmss_whir | 23 | 19 / 17,15,13 | 9-8+6 | 3 | 57; 16 | 16,16 / 0:0 | 17..17 | 507,396 | 30.9 | 2.85 | 136,568,135 | 118,102,693 | 13.52 | 192 (3) | yes |
| 2/15_xmss_whir | 23 | 19 / 17,16,13 | 9-6-6+2 | 2 | 61,18; 11 | 20,20,17 / 0:0,0 | 14..16 | 484,452 | 41.7 | 5.15 | 141,417,579 | 122,380,014 | 13.46 | 196 (3) | yes |
| 2/16_xmss_whir | 23 | 19 / 17,15,13 | 8-3-3-3-3-3+0 | 2 | 95,48,32,24,19; 16 | 16,16,16,16,16,16 / 14:1,0,0,5,1 | 12..17 | 451,044 | 30.0 | 2.85 | 114,458,833 | 98,760,591 | 13.72 | 196 (3) | yes |
| 2/17_xmss_whir | 23 | 19 / 17,16,13 | 9-7-7+0 | 1 | 163,33; 15 | 0,0,0 / 0:0,0 | 11..15 | 1,237,828 | 35.7 | 5.13 | 373,068,040 | 324,258,382 | 13.08 | 195 (4) | yes |
| 2/18_xmss_whir | 23 | 19 / 17,15,13 | 5-3-3-3-3-3+3 | 1 | 134,45,27,19,15; 13 | 24,24,24,24,24,22 / 0:0,0,0,0,0 | 14..19 | 259,620 | 32.4 | 2.85 | 16,898,216 | 12,763,673 | 24.47 | 204 (3) | yes |
| 2/19_xmss_whir | 23 | 19 / 17,15,13 | 7-6-6+4 | 1 | 151,22; 13 | 16,16,15 / 0:0,0 | 16..17 | 425,444 | 27.3 | 2.85 | 95,641,716 | 82,241,265 | 14.01 | 202 (3) | yes |
| 2/20_xmss_whir | 23 | 19 / 17,15,13 | 3-7-7+6 | 1 | 195,195; 28 | 24,24,24 / 23:20,13 | 13..21 | 863,268 | 28.0 | 2.85 | 75,293,291 | 63,222,653 | 16.03 | 206 (3) | yes |
| 2/21_xmss_whir | 23 | 19 / 17,15,13 | 9-7+7 | 1 | 187; 27 | 28,28 / 23:12 | 14..15 | 1,355,972 | 58.4 | 2.84 | 421,473,614 | 366,302,546 | 13.09 | 192 (3) | yes |
| 2/22_xmss_whir | 23 | 19 / 17,15,13 | 6-9+8 | 1 | 151; 75 | 16,16 / 0:0 | 10..18 | 1,026,148 | 31.2 | 2.85 | 122,246,800 | 104,067,661 | 14.87 | 205 (3) | yes |
| 2/23_xmss_whir | 23 | 19 / 17,16,13 | 5-6-6-6+0 | 3 | 54,54,21; 13 | 0,0,0,0 / 0:0,0,0 | 13..21 | 243,204 | 36.3 | 5.14 | 19,349,452 | 15,517,274 | 19.81 | 205 (3) | yes |
| 2/24_xmss_whir | 23 | 19 / 17,15,13 | 6-8-8+1 | 4 | 38,30; 13 | 16,16,15 / 0:0,0 | 13..21 | 327,300 | 26.2 | 2.85 | 36,210,940 | 30,504,598 | 15.76 | 205 (3) | yes |
| 2/25_xmss_whir | 23 | 19 / 17,16,13 | 4-4-4-4-4+3 | 3 | 57,29,19,15; 12 | 16,16,16,14,13 / 0:0,0,0,0 | 18..22 | 164,900 | 33.7 | 5.13 | 10,712,215 | 8,316,682 | 22.36 | 206 (3) | yes |
| 2/26_xmss_whir | 23 | 19 / 17,15,13 | 7-8+8 | 3 | 61; 26 | 20,20 / 10:10 | 15..19 | 322,564 | 28.1 | 2.85 | 52,819,546 | 44,784,828 | 15.21 | 203 (3) | yes |
| 2/27_xmss_whir | 23 | 19 / 17,16,13 | 5-4-4-4-4+2 | 4 | 51,34,23,17; 14 | 20,20,20,20,19 / 19:17,14,18,17 | 17..22 | 172,068 | 33.6 | 5.16 | 11,305,800 | 8,631,173 | 23.66 | 205 (3) | yes |
| 2/28_xmss_whir | 23 | 19 / 17,16,13 | 9-4-4-4+2 | 1 | 143,71,29; 18 | 20,20,20,20 / 0:0,0,0 | 10..15 | 1,040,516 | 32.4 | 5.14 | 321,066,705 | 278,902,195 | 13.13 | 188 (3) | yes |
| 2/29_xmss_whir | 23 | 19 / 17,16,13 | 6-3-3-3-3-3+2 | 3 | 61,31,23,19,16; 13 | 20,20,20,20,18,20 / 10:2,5,0,2,12 | 16..20 | 193,540 | 55.8 | 5.16 | 27,294,452 | 22,840,796 | 16.32 | 204 (5) | yes |
| 2/30_stock_demo_90_n2 | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 2 | 63,21,14; 11 | 28,28,28,27 / 0:0,0,0 | 18..20 | 151,236 | 63.4 | 2.85 | 10,325,002 | 7,691,576 | 25.51 | 205 (3) | yes |
| 2/31_stock_demo_90_n3 | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 123,684 | 44.1 | 2.84 | 8,996,308 | 6,680,483 | 25.74 | 205 (3) | yes |
| 2/32_stock_upstream_100_zk | 23 | 19 / 17,16,14 | 5-4-4-4+6 | 6 | 25,15,12; 10 | 28,28,25,23 / 0:0,0,4 | 22..24 | 101,924 | 52.1 | 14.83 | 7,998,003 | 5,895,979 | 26.28 | 206 (3) | yes |
| 2/33_step | 23 | 19 / 17,16,13 | 8-5-5-5+0 | 1 | 163,23,15; 11 | 0,0,0,0 / 0:0,0,0 | 15..17 | 674,052 | 88.3 | 5.27 | 187,965,715 | 162,903,399 | 13.33 | 200 (3) | yes |
| 2/34_step | 23 | 19 / 17,16,13 | 9-3-3-3-3+2 | 4 | 41,15,13,11; 10 | 20,20,19,20,18 / 0:0,0,0,1 | 18..22 | 344,548 | 91.2 | 5.29 | 96,105,919 | 82,939,457 | 13.7 | 197 (3) | yes |
| 2/35_step | 23 | 19 / 17,16,13 | 3-3-3-3-3-3-3+2 | 4 | 48,32,24,19,16,14; 12 | 16,16,16,16,16,16,16 / 9:8,8,13,9,7,12 | 18..24 | 171,268 | 180.2 | 7.35 | 13,337,123 | 10,687,763 | 19.86 | 206 (3) | yes |
| 2/36_step | 23 | 19 / 17,16,13 | 3-8-8+4 | 4 | 36,36; 13 | 20,20,20 / 0:0,0 | 15..24 | 342,948 | 115.4 | 5.91 | 30,291,297 | 25,310,685 | 16.44 | 206 (3) | yes |
| 2/37_control | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 121,956 | 148.1 | 2.81 | 8,956,115 | 6,636,638 | 25.9 | 204 (3) | yes |
| 2/38_control | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 121,444 | 65.2 | 2.85 | 8,948,699 | 6,633,011 | 25.88 | 205 (3) | yes |
| 2/39_control | 23 | 19 / 17,15,13 | 5-4-4-4+6 | 3 | 42,18,13; 10 | 28,28,28,28 / 0:0,0,0 | 19..21 | 120,708 | 55.0 | 2.84 | 8,934,140 | 6,612,612 | 25.98 | 205 (3) | yes |

