# Rules for gas-optimization workers (read fully before starting)

Target: `verifier/src/**` (Solidity STARK/WHIR verifier, KoalaBear field, Keccak transcript+Merkle).
Deployed as 4 contracts: LeanVmGroupedTerminalVerifier, LeanVmExecutionClaims, LeanVmConstraints, LeanVmWhirRounds.
BASE commit e03a000. Baseline tx gas: 7,992,346 (GroupedLogupKeccakPow28T6: execution 6,439,350 + calldata 1,531,996 + 21,000)
and 8,953,053 (xmss_terminal: execution 7,119,381).

## Working assumption
The authors already optimized this code (see `verifier/test/ref/src` = their pre-optimization reference, and
`tools/verifier-gas/`). Real savings are expected to be SMALL and hard. A large saving most likely means a
verification step was skipped or weakened. You must be your own first sceptic.

## How to run things (containers only; never run forge/anvil/python on the host)
From YOUR worktree root:
- `docker compose -f docker-compose.gas.yml run --rm -T gas '<sh command>'` (cwd = verifier/, offline, forge 1.10.1, python3)
- Gate: `gas/harness/check.sh [n_mutations=4000] [seed=1]` -> integrity, full tests, deploy build + EIP-170 sizes,
  differential vs the baseline bytecode over mutated calldata. The metric is `candidate_tx_gas` per fixture.
- Quick gas only: `... gas 'FOUNDRY_PROFILE=deploy forge build --offline >/dev/null && python3 -I ../tools/verifier-gas/txgas.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/testdata/leanvm_terminal/GroupedLogupKeccakPow28T6/calldata.bin cancun'`
- Profiling helpers exist in `tools/verifier-gas/` (profile.py, probe.py, spec_all.py) — read before reinventing.

## Hard constraints
1. FROZEN (check.sh fails if touched): `verifier/test/**` existing files, `verifier/testdata`, `verifier/lib`,
   `verifier/foundry.toml`, `verifier/remappings.txt`, `tools/`, `gas/harness/`, `docker-compose.gas.yml`.
   You MAY add new test files under `verifier/test/`. If your task truly needs a frozen file changed, stop and say so in the report.
2. No observable change: same external ABI, same calldata format, same accept/reject for every input, same returndata on accept.
3. Never remove, reorder past its dependency, or weaken a verification check: canonical/range checks on field elements,
   length/shape checks, Merkle path checks, every transcript absorb/squeeze, PoW/grinding checks, sumcheck/WHIR/LogUp
   equalities, final claims. "Provably redundant" requires a written proof in the report, and the orchestrator decides.
4. Compiler-inserted safety checks (overflow, array bounds, memory-safety helpers) MAY be removed (user authorized the
   maximum level) but only where you can prove the condition unreachable, and you add a test that would fail if it were reached.
5. One focused change per task = one commit on your branch. Do not push. Do not touch other worktrees.
6. Do not skip a technique because you believe it is a no-op — apply and measure it. A measured no-op/regression is a valid result.

## Report (final message, <= 45 lines, no prose padding)
- task / change (files, functions) / mechanism: exactly which operations disappeared or got cheaper, with counts
- gas before -> after on BOTH fixtures (tx_gas and execution_gas), and the full JSON lines of the last `check.sh` run
- runtime sizes of the 4 contracts
- checks inventory: every `require`/`revert`/comparison you touched, and what happened to each
- commit hash + branch, or "REVERTED: <reason>" (still report measurements)
- what you would try next, and what is ruled out (with the measurement that rules it out)
Be economical: grep before reading whole files (LeanVmWhir.sol and KeccakChallenger.sol are ~50 KB each).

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
