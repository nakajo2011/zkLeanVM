# Notes for workers, updated each round (read after gas/harness/WORKER_RULES.md)

## Addendum after round 1 (state of the `gasopt` branch)
Adopted and audited so far: raw-calldata forwarding + hand codecs between the contracts, unchecked indexing at ~40 sites
(`LeanVmUnchecked` at/put), ext5 `mulAdd`/`eq`/`cubeE`/inlined add-sub, Merkle rewrite (interleaved frontier, bulk canonical check),
WHIR base-row fold kernel (`tableFold16/32`) + inlined evaluateBaseEq, transcript (`sampleExt5Packed`,
`observeBaseArray`, batched readExtension range check). Combined tx gas on the gasopt branch (frozen compiler settings):
GroupedLogupKeccakPow28T6 6,605,156 (baseline 7,992,346), xmss_terminal 7,393,124 (baseline 8,953,053).
Runtime sizes: Verifier 19,248, Constraints 22,008, ExecutionClaims 15,787, WhirRounds 22,308. check.sh still
reports deltas against the ORIGINAL baseline bytecode, so compare your result with these gasopt numbers.
Lessons every worker must apply:
- `program` (the verifying key) is attacker-controlled calldata just like `proof`. An invariant holds only if a check on the
  path enforces it for every program/proof, never because honest inputs satisfy it.
- `KoalaBearExt5.mulAdd`, `Packed.eq`, `cubeE` equal the old compositions ONLY for canonical operands (every lane < p).
  Any new call site must have operands whose canonical form is enforced; say where in your report.
- State every conditional equivalence with its precondition. "Identical for all inputs" must be literally true.
- Tests for a rewritten function must compare against a byte-identical copy of the pre-change source (put it under
  verifier/test/<yourtask>/orig/), on malformed as well as valid inputs, compare success + return/revert data, and you must
  show non-vacuity by injecting at least 2 faults into a scratch copy and seeing them caught.
- Other audits' fuzzers live in gas/audit/ (shape_fuzz.py, abi_fuzz.py, ext5/) — reuse them.
- Run python only inside the container too.
- The WHIR fold kernels (`tableFold16/32`, `prepareTable32`) are exact only for canonical row scalars and fold points.
- The transcript buffer has NO spare capacity guarantee: every write path must guard its widest 32-byte store
  (see the table in the transcript audit, `git log --grep "transcript" v/r2-transcript`).
- Solc stack layout is fragile in LeanVmMerkle/LeanVmWhir: a change can make the DEPLOY profile fail with
  "too deep in the stack" while the default profile builds. Always run the deploy build.
- Audit harnesses to re-run when you touch audited code: gas/audit/merkle_unit.sh, gas/audit/r2fold/run.sh,
  gas/r2t_audit/*.sh, gas/audit/ext5/run.sh, gas/audit/run.sh (shape fuzz).

## State after round 3 (10 adopted, audited changes) — supersedes the numbers above
tx gas on `gasopt`: GroupedLogupKeccakPow28T6 6,090,218 (baseline 7,992,346, -23.8%), xmss_terminal 6,853,562
(baseline 8,953,053, -23.5%). Runtime sizes: Verifier 21,709 / Constraints 23,707 / ExecutionClaims 17,853 /
WhirRounds 23,797 (EIP-170 limit 24,576: Constraints 869 B and WhirRounds 779 B spare — any change must report bytes).
Compiler config is now per-contract (verifier/foundry.toml: constantOptimizer=false, custom Yul steps, deploy profile
skips tests, runs V 2000 / C 900 / E 5000 / W 900). The DEPLOY bytecode differs from what unit tests exercise
(default profile), so end-to-end gates on the deploy build are mandatory. Solc output depends on what shares a compile
job: measure only with the real `FOUNDRY_PROFILE=deploy forge build` in the worktree.
Added since: ext5 kernels rewritten (exact for lanes < 2^31; c4 lane carries by design — keep the grid/boundary tests in
verifier/test/R3MulAudit.t.sol passing); initial weights (rangeSumFrom, per-depth suffix table); Constraints (hoisted
shape checks via U.inBounds + unchecked reads, LogUp running sums, bus reuse, Karatsuba quintic product).
The gate now runs forge with --gas-limit 9e18 (audit suites run thousands of cases per test); it takes ~5 minutes.
Random testing is NOT enough for lane arithmetic: an injected dropped-carry fault survived 5,000 random cases and was
caught only by structured grids. Use exhaustive small grids + boundary-constructed operands + an independent reference.
Ruled out by measurement so far: optimizer runs beyond the values above (size), solc 0.8.29-0.8.39, evm_version,
hand-encoding the WhirRounds call, Kronecker/80-bit-lane products, scratch-memory spills in kernels, derived constants,
ext-row matrix fold kernel, A3 flag factoring in the AIR (+27k), branchless Merkle side selection, sentinel insertion
sort, sizing the transcript buffer from transcript.length, lowering the Verifier memory peak by rewind (no dead region).
