# Work history of the verifier gas optimization

This branch is the full working history behind the `gas-optimization` branch: every adopted change as its own commit, the independent audit of each change, the gate that decided adoption, the generated proofs, and the measurements. The summary for readers is `OPTIMIZATION.md` on the `gas-optimization` branch; this branch is for checking it in detail.

Base: upstream `main` at `e03a000`. `verifier/src` at the tip of this branch is the same as on `gas-optimization`, apart from two comment-level edits made for publication. That branch carries only the tests that need no copy of earlier sources, a reworked deployment script, one extra read permission in `foundry.toml`, and the documents.

## How a change was adopted

1. A worker implemented one change on its own branch and reported measurements.
2. A different worker audited it adversarially: it received the diff, not the author's conclusion, and was asked to break it.
3. The change was merged here only if the gate passed on the combined tree.

The gate is `gas/harness/check.sh`: (1) reference implementation, bundled fixtures and pre-existing tests unchanged; (2) the whole test suite; (3) deploy build with every contract within EIP-170; (4) `gas/harness/diff.py`: the original bytecode (`gas/harness/baseline/`) and the candidate on one anvil, compared on accept/reject and return data over about 4,000 mutated calldata for each of 8 valid proofs. Everything runs in the container defined by `docker-compose.gas.yml` and `gas/harness/Dockerfile` (forge 1.10.1, solc 0.8.28).

`gas/harness/WORKER_RULES.md` and `gas/ROUND_NOTES.md` are the instructions the workers were given.

## Where each change is

Numbers are those of `OPTIMIZATION.md`. "Implementation" and "Audit" are commits on this branch (`git show <hash>`). Audit tests live under `verifier/test/`; audit scripts and logs under `gas/`.

| # | Change | Implementation | Audit | Audit tests | Audit scripts |
|---|---|---|---|---|---|
| 1 | Data flow between the contracts | `5618292` | `281fdd6` | `CrossContractCodec.t.sol` | `gas/audit/abi_fuzz.py`, `state_compare.py` |
| 2 | Removing compiler-inserted checks | `5dc3f99` | `0ad4fdc` | `UncheckedIndexing.t.sol`, `audit/` | `gas/audit/shape_fuzz.py`, `run.sh` |
| 3 | Extension-field arithmetic | `9648035` | `a9d3f0f` | `Ext5ArithmeticDiff.t.sol`, `Ext5AuditDiff.t.sol`, `ext5/`, `ext5audit/` | `gas/audit/ext5/` |
| 4 | Merkle multi-opening | `ac11a37`, fix `0816e8e` | `e9cba98` | `MerkleMutationDiff.t.sol`, `audit-merkle/` | `gas/audit/merkle_unit.sh`, `merkle_e2e.sh`, `openings_fuzz.py`, `keccak_seq.py` |
| 5 | WHIR fold kernel | `9a4a94d` | `970e96a` | `r2fold/`, `r2foldaudit/` | `gas/audit/r2fold/` |
| 6 | Transcript | `1734713` | `7ef11c7` | `r2transcript/`, `r2t_audit/` | `gas/r2t/`, `gas/r2t_audit/` |
| 7 | Compiler settings | `2f18008`, merged and re-tuned in `9477802` | re-run of all end-to-end harnesses, `gas/r3config/` | `r2size/` | `gas/round-1-flags.md`, `gas/round-2-size.md`, `gas/round-3-config.md` |
| 8 | Multiply kernel | `a55810e` | `21ecb3e` | `R3MulDiff.t.sol`, `R3MulAudit.t.sol`, `r3mul/` | `gas/r3mul/`, `gas/r3mul_audit/` |
| 9 | Initial weights | `388a995` | `3f0caa2` | `r3weights/`, `r3audit/R3WeightsOracle.t.sol` | `gas/r3weights/`, `gas/r3audit/` |
| 10 | Constraint evaluation | `252ddc5` | `430f7f7` | `r3checks/`, `r3audit/R3Audit*.t.sol` | `gas/audit/r3checks/` |
| 11 | Poseidon AIR and `nextAndEq` | `5da1624` | `5c3cf4d` | `r4poseidon/`, `r4audit/` | `gas/r4poseidon/`, `gas/r4audit/` |
| 12 | Remaining checks; WHIR-side loops | `3de643f` | `35832c1` | `r4whir/`, `r4whiraudit/` | `gas/r4whir/`, `gas/r4whiraudit/` |
| 13 | Merkle, second pass | `96e9c5a` | `c0cd460` | `audit-r4merkle/` | `gas/r4merkle/`, `gas/audit/r4merkle_*` |

The merges on the first-parent history (`git log --first-parent`) show the order of adoption and the conflict resolutions made when two changes touched the same lines (`ee828e3`, `72804d6`).

## Other material

| Path | Content |
|---|---|
| `gas/round-1-profile.md`, `gas/round-3-profile.md`, `gas/profile/` | Dynamic gas profiles before the work and after six changes, with the trace scripts |
| `gas/holdout/` | Six valid proofs generated with `prover/examples/holdout_*.rs`; the gate runs on them |
| `gas/randproofs/` | Shape sweep: 88 valid proofs of 81 shapes (13 committed under `fixtures/`), generator, checker and `RESULTS.md` |
| `gas/known-issues/` | The defect in the in-place decoder of `LeanVmConstraints.evaluate`: evidence and the prototype of the fix |
| `gas/decoderfix_audit/`, `verifier/test/decoderfix/` | Audit of the decoder fix (fix `19fd6fd`, audit `e3a1d08`): differential fuzz against the ABI decoder, fault injection, regression tests |
| `prover/examples/holdout_*.rs`, `randproof.rs` | Prover drivers added to generate those proofs; nothing else outside `verifier/` and `gas/` is changed |

## State of this branch

- The decoder defect is fixed at the tip (`19fd6fd`, +2,175 gas, Constraints 24,511 bytes) and the gate passes: 521 tests, no divergence from the upstream bytecode. `R3AuditE2E` failed on the fix at first, because its reference copy (`verifier/test/r3checks/orig`) and its canonicity probe still held the defective decoder; both now use the fixed decoder with the pre-round-3 evaluation body (`ceb517d`). Before the fix that test failed for some fuzz seeds (654, 1743).
- Two pieces of work are not on this branch: a hand-scheduled-bytecode experiment for the multiply kernel (rejected: 3 gas per product), and a split-form Horner chain (audited, −25,586 gas, not adopted because the gate was failing for the reason above).
- Some scripts expect to run from a worktree of this repository inside the gas container; a few reference sibling branches by name (`w/…`, `v/…`) that are not published.
