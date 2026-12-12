# Gas optimization of the terminal verifier

This branch changes `verifier/` only. It lowers the gas of `LeanVmGroupedTerminalVerifier.verify(program, proof)` by about 26% for the standard WHIR profiles, without changing the calldata format, the return value or which proofs are accepted. It has one known defect that is not reachable through `verify` (see [Known issues](#known-issues)); read that section before using this code.

Base: `e03a000` (upstream `main`). Nothing outside `verifier/` is touched.

## Result

Transaction gas of one `verify` call (four contracts deployed on a local anvil, deploy profile, `tools/verifier-gas/txgas.py`):

| Proof | Before | After | Change |
|---|---:|---:|---:|
| `testdata/leanvm_terminal/GroupedLogupKeccakPow28T6` (100-bit) | 7,992,346 | 5,894,377 | −26.25% |
| `testdata/xmss_terminal` (90-bit) | 8,953,053 | 6,632,093 | −25.92% |
| 6 further proofs generated with `prover/` (1–12 signatures, 5 profiles, recursive step path) | 7.96M–10.31M | 5.86M–7.68M | −25.53% to −26.38% |

Calldata gas (about 1.53M for the 100-bit proof) is unchanged, because the format is unchanged. Execution gas alone falls from about 6.44M to about 4.34M (−32.6%).

**The 26% figure holds for the fold schedule 5 then 4**, which every bundled profile uses. The new fold kernels cover leaf widths 16 and 32 only; other widths still take the original generic path. Measured on proofs with other schedules:

| Fold schedule | Saving |
|---|---|
| 5 then 4 (14 proofs) | 23.7–27.9%, median 25.9% |
| all folds ≤ 5 | 17.6–27.9% |
| any fold ≥ 6 | 12.6–22.4% |

Runtime sizes (EIP-170 limit 24,576): Verifier 21,250, Constraints 24,142, ExecutionClaims 17,781, WhirRounds 24,186. Constraints has 434 bytes left and WhirRounds 390.

## What changed

| # | Change | Main files |
|---|---|---|
| 1 | Data flow between the four contracts: the verifier forwards its own calldata; hand-written ABI encoding and in-place decoding replace solc's | `LeanVmGroupedTerminalVerifier`, `LeanVmExecutionClaims`, `LeanVmConstraints` |
| 2 | Compiler-inserted array-bounds and overflow checks removed where the bound is enforced on the path; shape checks hoisted to one explicit check | `LeanVmUnchecked` and most libraries |
| 3 | Extension-field arithmetic: fused `mulAdd`, 5-multiplication `eq`, fused cube, inlined add/sub | `field/KoalaBearExt5*`, `KoalaBearPackedField` |
| 4 | Merkle multi-opening: interleaved frontier, sentinel sibling test, bulk canonical check of leaf scalars, binary-insertion sort | `LeanVmMerkle` |
| 5 | WHIR base-row fold kernel for widths 16 and 32; `evaluateBaseEq` in one loop with a pair cache shared between rounds | `LeanVmWhirFolding`, `LeanVmWhirArithmetic` |
| 6 | Transcript: batched extension sampling, direct array absorb, batched range check in `readExtension` | `transcript/KeccakChallenger`, `LeanVmTranscript` |
| 7 | Compiler settings: constant optimizer off, custom Yul optimizer steps, optimizer runs per contract; callee interfaces so that the settings can differ per contract | `foundry.toml`, `ILeanVm*.sol` |
| 8 | Multiply kernel: 3 fewer operations and a statement order with 13 instead of 23 swaps (461 → 413 gas per product) | `field/KoalaBearExt5` |
| 9 | Initial weights: running gamma power, one suffix table per depth | `LeanVmWhir`, `LeanVmWhirWeight` |
| 10 | Constraint evaluation: LogUp fingerprints by running sums, bus values reused from the AIR, Karatsuba-style quintic product | `LeanVmAir`, `LeanVmGroupedLogUp` |
| 11 | Poseidon AIR: full-round MDS split into a cyclic and a negacyclic half; `nextAndEq` with 4 products per coordinate | `LeanVmAirLinear`, `LeanVmPolynomial` |
| 12 | Remaining compiler checks on the WHIR side; `hornerBaseAllEqual` 8 coefficients per step | `LeanVmWhir`, `LeanVmPolynomial` |
| 13 | Merkle second pass | `LeanVmMerkle` |

Not changed: the ABI of `verify`, the calldata format, the return value, every verification check (range and canonical-form checks, shape checks, Merkle paths, transcript absorbs and samples, proof-of-work, sumcheck/WHIR/LogUp equalities), and the sequence of Keccak inputs, which is byte-identical to the original on every valid proof tested.

## How it was checked

Each change was implemented by one agent and then attacked by a separate one that was given the code, not the author's conclusion. Common steps:

- Differential tests against byte-identical copies of the pre-change source (success flag, return data, revert data), on valid, malformed and boundary inputs. These are the test directories added under `verifier/test/`.
- Fault injection: each audit injected 8–33 deliberate faults and confirmed the tests catch them, or showed that a surviving mutant is equivalent.
- End to end on the deploy bytecode: the original and the new build on one anvil, compared on accept/reject and return data over mutated calldata (byte level, ABI layout, array lengths and counts).
- Instrumented builds that revert with a marker if a non-canonical field element reaches a kernel that needs canonical operands, or if freed memory is read.
- Independent references (big-integer schoolbook product, cache-free weight evaluation, dense MDS matrix).
- Shape sweep: the verifier's control flow depends on shape parameters, not on the witness, and the bundled proofs share one shape (23 variables, 3 WHIR rounds, folds 5 then 4). 88 further valid proofs with 81 distinct shapes were generated with an extended prover: 23–27 variables (both parities), 1–6 WHIR rounds, 48 fold schedules with folds 3–9, rates 1–6, zero and non-zero proof-of-work in every position. On all 88 the original and the new build accept and return the same `programId`; 17,578 mutated calldata agree as well.

No input was found that the original rejects and the new build accepts through `verify`.

This is testing and code reading, not a formal proof.

## Known issues

1. **`LeanVmConstraints.evaluate` decodes hostile ABI layouts differently from the original when called directly.** The in-place decoder (change 1) rewrites head words of its calldata copy into memory pointers while later offsets are still read from the same copy. With misaligned or aliasing offsets, a length can be read from bytes of an already-rewritten pointer, so the result depends on where solc placed the copy in memory. On crafted inputs (4,096 cases) the new contract and the original disagreed on accept versus revert in 8 cases, 4 each way, on the deploy bytecode as well.
   - Not reachable through `verify`: `LeanVmGroupedExecution.evaluate` builds this call itself with aligned, forward, non-overlapping offsets. Only direct callers of `LeanVmConstraints` are affected.
   - A prototype fix is in `constraints-decoder-fix-prototype.diff` (pointer tables written to fresh memory, the calldata copy never written). It is **not applied and not audited**. Measured cost: +2,175 gas per verification, Constraints 24,142 → 24,511 bytes (65 bytes left). On the same 4,096 crafted cases it showed no difference from the original.
   - One audit fuzz test, `test/r3audit/R3AuditE2E.t.sol:testFuzzE2E`, fails for seed 654 because of this (both sides reject; the revert data differs). Forge's fuzz inputs vary with the bytecode, so the suite may pass or fail on this test from run to run until the decoder and the test are fixed.
2. **Canonical-operand preconditions.** `mulAdd`, `Packed.eq`, `cubeE`, the fold kernels and several fused loops equal the code they replace only when operand lanes are in range (below `p`, or below 2^31, as stated at each function). Every current call site gets its operands from range-checked transcript reads, rejection-sampled challenges, Merkle-checked rows or reduced outputs. A new call site must establish the same.
3. **Tests do not run the deployed bytecode.** Tests use the default profile (2000 runs everywhere, revert strings kept); the deploy profile uses per-contract runs and strips strings. Solc's output also depends on which files share a compile job. Measure and compare only with `FOUNDRY_PROFILE=deploy forge build`.
4. **Code size.** Constraints and WhirRounds are within 434 and 390 bytes of the limit. Some settings make the deploy profile fail with "too deep in the stack" in `LeanVmMerkle`/`LeanVmWhir` while the default profile still builds.
5. **Test gas limit.** Some audit suites run thousands of cases inside one test: run `forge test --gas-limit 9000000000000000000`. `tools/verifier-gas/measure.sh` runs the suite with the default limit and will report failing tests.
6. **Padding with garbage.** The whole calldata is now copied to memory more than once, so a proof padded with about 1 MB of trailing bytes can run out of gas where the original would not. The new build rejects more in that case, never accepts more.
7. **Untested shapes.** No valid proof was available with a bytecode log size other than 17, other program dimensions or statement structures, 3–4 out-of-domain samples, or more than 27 variables. Those cases rest on unit-level differential tests and code reading.

Observed in the original verifier as well, unrelated to this work: the final round's `ood` and `foldingPow` are not read during verification, and a round `generator` still verifies after adding `p` to it or flipping a high bit. Each such change gives a different `programId`, so callers that pin `programId` are unaffected, but one verification behaviour corresponds to more than one `programId`.

## Tried and not adopted

Higher optimizer runs (size limit), newer solc releases and other EVM versions (no gain), hand-scheduled EVM bytecode for the multiply kernel through `verbatim` (3 gas per product, and about 500 bytes of size headroom lost), wider-lane or Kronecker-style products (more operations), flag factoring in the AIR Horner, a matrix kernel for extension-row folds, lowering the verifier's memory peak by rewinding the free pointer (no dead region).

## Reproduce

```sh
cd verifier
FOUNDRY_PROFILE=deploy forge build
python3 ../tools/verifier-gas/txgas.py \
  "$PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json" \
  "$PWD/testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin" cancun
forge test --gas-limit 9000000000000000000
```

Toolchain used: forge 1.10.1, solc 0.8.28.
