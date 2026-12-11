# Notes for workers, updated each round (read after gas/harness/WORKER_RULES.md)

## Addendum after round 1 (state of the `gasopt` branch)
Adopted and audited so far: raw-calldata forwarding + hand codecs between the contracts, unchecked indexing at ~40 sites
(`LeanVmUnchecked` at/put), ext5 `mulAdd`/`eq`/`cubeE`/inlined add-sub. Combined tx gas on the gasopt branch:
GroupedLogupKeccakPow28T6 7,119,261 (baseline 7,992,346), xmss_terminal 8,063,137 (baseline 8,953,053). check.sh still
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
