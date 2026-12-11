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
