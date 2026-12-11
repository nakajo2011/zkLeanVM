# Round 1: dynamic gas profile of the verification transaction

Measurement only; `verifier/src` untouched. Build: `FOUNDRY_PROFILE=deploy forge build --offline` (= BASE e03a000 bytecode,
the numbers reproduce WORKER_RULES exactly). Everything ran in the `gas` container.

| fixture | tx_gas | execution | calldata | calldata bytes (zero / nonzero) |
|---|---:|---:|---:|---|
| leanvm `GroupedLogupKeccakPow28T6` | 7,992,346 | 6,439,350 | 1,531,996 | 101,956 (8,275 / 93,681) |
| `xmss_terminal` | 8,953,053 | 7,119,381 | 1,812,672 | 121,668 (11,168 / 110,500) |

Runtime sizes: Verifier 18,068 B, Constraints 21,922 B, ExecutionClaims 13,308 B, WhirRounds 19,438 B (EIP-170 limit 24,576).

## How it was measured (reproducible)
- `tools/verifier-gas/profile.py` (anvil step trace, gas by source function), output in `gas/profile/out/profile_*.txt`.
- `gas/profile/trace.py`: same deployment, plus a JS `debug_traceTransaction` tracer aggregating per (contract, pc):
  count and gas, KECCAK256 sizes, per-frame peak memory, CALL argument sizes and the exact cost of each call
  beyond the callee's own gas, copy sizes. The sum of all per-pc gas equals execution gas exactly (6,439,350 / 7,119,381).
  `gas/profile/analyze.py` and `classes.py` render it (`out/an_*.md`, `out/classes.md`). Raw JSON traces are not committed (5.6 MB each; rerun trace.py).
- `tools/verifier-gas/probe.py` + `spec_all.py` / `spec_mem.py`: phase gas (`out/phases_*.txt`). The xmss probe test
  (`testProverCalldata`) verifies twice, so xmss phase numbers below are halved. Probe builds keep revert strings, so phase
  numbers are about 1% higher than the deploy build.
- `gas/profile/probe_count.py` + `spec_struct.py`: structural counts (keys logged at probes), `out/struct_*.txt`.
- `gas/profile/calldata.py`: calldata anatomy (`out/cd_*.md`), cross-checked byte-exact against the Merkle counts.

Commands (from worktree root): `docker compose -f docker-compose.gas.yml run --rm -T gas 'python3 -I ../gas/profile/trace.py $PWD/out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json $PWD/testdata/<fixture>/calldata.bin $PWD ../gas/profile/out/trace_<name>.json'`, then `analyze.py`.

## 1. Gas by contract, by phase, by source function

### 1a. Contracts (own execution gas, children excluded) and the calls themselves

| contract | leanvm | % | xmss | % | peak memory (leanvm / xmss) | memory expansion gas (leanvm / xmss) |
|---|---:|---:|---:|---:|---:|---:|
| LeanVmWhirRounds | 2,550,211 | 39.6 | 3,232,404 | 45.4 | 50,368 / 52,800 B | 9,560 / 10,267 |
| LeanVmGroupedTerminalVerifier | 1,595,576 | 24.8 | 1,595,868 | 22.4 | 202,848 / 222,496 B | **97,499 / 115,281** |
| LeanVmConstraints | 1,354,087 | 21.0 | 1,352,481 | 19.0 | 43,168 / 43,104 B | 7,601 / 7,584 |
| LeanVmExecutionClaims | 939,476 | 14.6 | 938,628 | 13.2 | 93,856 / 93,760 B | 25,600 / 25,557 |
| total | 6,439,350 | | 7,119,381 | | | 140,260 / 158,689 |

Cross-contract calls (both fixtures alike; all STATICCALL):

| call | args bytes (leanvm / xmss) | return bytes | cost of the CALL op beyond callee |
|---|---:|---:|---:|
| Verifier -> ExecutionClaims.claim | 25,956 / 25,828 | 21,888 / 21,856 | 2,600 (cold account) |
| ExecutionClaims -> Constraints.evaluate | 13,988 / 13,956 | 32 | 2,600 |
| Verifier -> WhirRounds.verify | 107,108 / 126,820 | 928 | 2,600 |

The CALL opcodes themselves cost only 3 x 2,600 = 7,800 (args memory was already expanded). The real cost of the split is
the marshaling around them, measured by phase (probe build, leanvm): `T2 claim` 2,397,948 vs callee frame 2,293,563 ->
**~104k** caller-side (abi-encode 26 KB args, RETURNDATACOPY + abi-decode of the 21.9 KB `Claimed` return);
`T5 rounds` 2,664,184 vs callee 2,550,211 -> **~114k** caller-side (abi-encode 107 KB args, of which ~97 KB are the
`transcript`+`openings` bytes copied from calldata). Callee-side entry decoding: profile.py's `-:<entry>` bucket
(glue that runs before any source function in a frame) is 86,349 / 86,280. The verifier frame copies 153,162 / 172,744
calldata bytes into memory (3 CALLDATACOPYs = 75,655 gas incl. expansion), and its 200 KB peak memory is set by the WHIR
call buffer (STATICCALL issued at memory size 202,848 with 107,108 bytes of args on top of ~96 KB of earlier allocations).
Total marshaling (caller-side both calls + entry decoding + verifier memory expansion overlap) is roughly 250-300k; not separable more precisely without source changes.

### 1b. Phases (probe.py; leanvm / xmss halved)

| phase (contract) | leanvm | xmss |
|---|---:|---:|
| T1 program copy + publicNodeInfo (Verifier) | 114,585 | 114,533 |
| T2 claim incl. call (ExecutionClaims+Constraints) | 2,397,948 | 2,395,462 |
| -- E0 validate / E1 transcript init+observe public / E2 roots+challenges | 95,881 / 155,941 / 78,926 | 95,881 / 155,919 / 78,783 |
| -- E3 AIR sumcheck / E4 read claims / E6 public statements | 281,819 / 101,687 / 126,496 | 281,705 / 101,336 / 126,458 |
| -- E5 AIR evaluate (Constraints) | 1,396,334 | 1,394,660 |
| T3 build statements (Verifier) | 114,838 | 115,157 |
| T4 validate statements + initialize batch/OOD (Verifier) | 291,254 | 291,263 |
| T5 WHIR rounds incl. call (WhirRounds) | 2,664,184 | 3,365,815 |
| -- S2 Merkle (all openings) | 733,994 | 908,607 |
| -- W4 fold leaves | 656,706 | 962,178 |
| -- W12 continuation weights | 571,417 | 755,953 |
| -- S1 prepare fold weights / S0 PoW+indices | 112,214 / 52,200 | 109,615 / 61,754 |
| -- sumchecks (W2+W6+W10) / OOD+commitments W3 / final poly W9 | 157,048 / 55,930 / 103,632 | 152,318 / 55,895 / 103,666 |
| T6 initial weights, finishThreeCommitments (Verifier) | 910,757 | 891,164 |

Per WHIR round (spec_mem, leanvm): round0 (3-tree opening, 25 q) Merkle 385k + fold 423k; round1 (15 q) 141k + 95k;
round2 (12 q) 113k + 76k; final (10 q) 94k + 63k.

### 1c. Top 30 source functions (profile.py, inclusive of field helpers called from them, sorted by leanvm)

"own" = code mapped to the function; "glue" = solc helpers (index checks, allocation, abi) charged to the function that ran
last; "field" = KoalaBear* library code charged likewise.

| # | file:function | leanvm total | % | own | glue | field | xmss total | % |
|---:|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | LeanVmAirLinear.sol:partialRounds (*) | 636,039 | 9.9 | 600,699 | 13,268 | 22,072 | 635,646 | 8.9 |
| 2 | LeanVmPolynomial.sol:hornerFrom | 351,572 | 5.5 | 51,036 | 11,685 | 288,851 | 366,471 | 5.1 |
| 3 | LeanVmWhir.sol:groupWeightShared | 343,444 | 5.3 | 58,361 | 65,316 | 219,767 | 342,033 | 4.8 |
| 4 | LeanVmMerkle.sol:_openCanonicalThree | 299,456 | 4.7 | 291,416 | 8,040 | 0 | 399,086 | 5.6 |
| 5 | LeanVmMerkle.sol:_openCanonicalBatch | 248,670 | 3.9 | 236,164 | 12,506 | 0 | 232,628 | 3.3 |
| 6 | LeanVmWhir.sol:statementCommon | 234,261 | 3.6 | 22,666 | 40,937 | 170,658 | 234,261 | 3.3 |
| 7 | LeanVmWhirFolding.sol:_dotBaseRadix80 | 227,100 | 3.5 | 227,100 | 0 | 0 | 381,528 | 5.4 |
| 8 | LeanVmWhirFolding.sol:_evaluateFinalRow16 | 210,826 | 3.3 | 205,165 | 5,661 | 0 | 233,618 | 3.3 |
| 9 | LeanVmTranscript.sol:readExtension | 172,098 | 2.7 | 124,899 | 47,199 | 0 | 172,035 | 2.4 |
| 10 | LeanVmWhirWeight.sol:rangeSum | 155,204 | 2.4 | 26,764 | 33,914 | 94,526 | 146,275 | 2.1 |
| 11 | LeanVmWhirArithmetic.sol:mulForms | 148,044 | 2.3 | 124,722 | 23,322 | 0 | 217,248 | 3.1 |
| 12 | LeanVmWhirArithmetic.sol:evaluatePair | 142,740 | 2.2 | 113,490 | 29,250 | 0 | 208,254 | 2.9 |
| 13 | LeanVmPolynomial.sol:nextAndEq | 120,095 | 1.9 | 6,059 | 16,462 | 97,574 | 116,546 | 1.6 |
| 14 | LeanVmGroupedLogUp.sol:section | 119,568 | 1.9 | 29,109 | 51,837 | 38,622 | 119,605 | 1.7 |
| 15 | LeanVmAirLinear.sol:fullRoundPair | 110,783 | 1.7 | 106,647 | 4,136 | 0 | 110,783 | 1.6 |
| 16 | LeanVmWhirFolding.sol:fold16 | 105,041 | 1.6 | 36,343 | 17,939 | 50,759 | 172,285 | 2.4 |
| 17 | LeanVmMerkle.sol:_hashRows | 104,463 | 1.6 | 103,617 | 846 | 0 | 144,681 | 2.0 |
| 18 | LeanVmPolynomial.sol:hornerBaseAllEqual | 102,731 | 1.6 | 98,201 | 4,530 | 0 | 102,759 | 1.4 |
| 19 | LeanVmWhirArithmetic.sol:evaluateBaseEq | 96,526 | 1.5 | 56,628 | 9,712 | 30,186 | 138,586 | 1.9 |
| 20 | LeanVmGroupedExecution.sol:claim | 94,772 | 1.5 | 6,234 | 88,465 | 73 | 94,592 | 1.3 |
| 21 | LeanVmPolynomial.sol:sumcheck | 94,633 | 1.5 | 30,404 | 36,201 | 28,028 | 94,557 | 1.3 |
| 22 | LeanVmGroupedTerminalVerifier.sol:verify | 93,781 | 1.5 | 5,760 | 88,021 | 0 | 93,678 | 1.3 |
| 23 | LeanVmWhirWeight.sol:selector | 89,514 | 1.4 | 43,340 | 39,514 | 6,660 | 84,145 | 1.2 |
| 24 | LeanVmGroupedExecution.sol:open | 89,014 | 1.4 | 2,997 | 86,017 | 0 | 108,673 | 1.5 |
| 25 | -:&lt;entry&gt; (ABI decode at frame entry) | 86,349 | 1.3 | 0 | 86,349 | 0 | 86,280 | 1.2 |
| 26 | LeanVmTranscript.sol:observe | 83,745 | 1.3 | 82,372 | 1,373 | 0 | 83,745 | 1.2 |
| 27 | LeanVmWhir.sol:powBaseMany | 83,490 | 1.3 | 81,877 | 1,613 | 0 | 93,087 | 1.3 |
| 28 | LeanVmGroupedLogUp.sol:fractions | 82,407 | 1.3 | 25,661 | 42,314 | 14,432 | 82,408 | 1.2 |
| 29 | LeanVmPackedPolynomial.sol:eqPolynomial | 80,878 | 1.3 | 10,459 | 6,266 | 64,153 | 79,820 | 1.1 |
| 30 | LeanVmGroupedTerminalVerifier.sol:publicNodeInfo | 76,540 | 1.2 | 25,427 | 51,113 | 0 | 76,540 | 1.1 |

(*) **Attribution artifact**: in LeanVmConstraints solc deduplicated the Yul helper `mulE` inside `partialRounds` with the
identical ext5 multiply; its pcs map to `partialRounds`. Pcs executed exactly 1,023 times account for 477,741 gas
(467 gas/call, identical to `_mulPacked`). `partialRounds` proper is ~123k; the rest is every ext5 multiply of the AIR evaluation.

Leaf/helper buckets by themselves (leanvm / xmss): `KoalaBearExt5._mulPacked` 807,187 / 855,755; `<file scope>` (solc
utility code mapped to the contract: index checks, abi, allocation) Verifier 534,954 / 551,630, ExecutionClaims 288,671,
WhirRounds 252,296 / 305,853, Constraints 117,649, GroupedLogUp 109,278; `KoalaBearExt5.add` 219,340 / 232,454;
`KoalaBearPackedField.eq` 214,369 / 213,546; `-:<generated>` 179,717 / 194,111; `KoalaBearExt5.sub` 79,937 / 83,420.

## 2. Gas by opcode class (exact; sums to execution gas)

| class | leanvm count | leanvm gas | % | xmss count | xmss gas | % |
|---|---:|---:|---:|---:|---:|---:|
| PUSH0-32 | 429,792 | 1,280,932 | 19.89 | 468,120 | 1,395,371 | 19.60 |
| DUP1-16 | 304,400 | 913,200 | 14.18 | 338,043 | 1,014,129 | 14.24 |
| SWAP1-16 | 279,924 | 839,772 | 13.04 | 317,140 | 951,420 | 13.36 |
| AND/OR/XOR/NOT/SHL/SHR | 263,832 | 791,496 | 12.29 | 289,106 | 867,318 | 12.18 |
| JUMP | 62,547 | 500,376 | 7.77 | 67,253 | 538,024 | 7.56 |
| ADD | 148,294 | 444,882 | 6.91 | 165,167 | 495,501 | 6.96 |
| JUMPI | 43,063 | 430,630 | 6.69 | 46,249 | 462,490 | 6.50 |
| LT/GT/EQ/ISZERO | 60,616 | 181,848 | 2.82 | 65,189 | 195,567 | 2.75 |
| MLOAD | 57,529 | 172,587 | 2.68 | 66,067 | 198,201 | 2.78 |
| MUL | 30,929 | 154,645 | 2.40 | 36,422 | 182,110 | 2.56 |
| CALLDATACOPY | 461 | 122,472 | 1.90 | 508 | 143,622 | 2.02 |
| KECCAK256 | 2,386 | 119,568 | 1.86 | 2,900 | 145,008 | 2.04 |
| MOD | 22,667 | 113,335 | 1.76 | 25,392 | 126,960 | 1.78 |
| MSTORE | 20,796 | 98,642 | 1.53 | 22,801 | 104,452 | 1.47 |
| JUMPDEST | 82,207 | 82,207 | 1.28 | 88,688 | 88,688 | 1.25 |
| SUB | 23,333 | 69,999 | 1.09 | 24,840 | 74,520 | 1.05 |
| MULMOD | 4,687 | 37,496 | 0.58 | 5,487 | 43,896 | 0.62 |
| POP | 12,857 | 25,714 | 0.40 | 13,621 | 27,242 | 0.38 |
| CALLDATALOAD | 5,607 | 16,821 | 0.26 | 6,528 | 19,584 | 0.28 |
| ADDMOD | 1,887 | 15,096 | 0.23 | 2,091 | 16,728 | 0.23 |
| MCOPY | 42 | 14,789 | 0.23 | 42 | 15,423 | 0.22 |
| STATICCALL (beyond callee) | 3 | 7,800 | 0.12 | 3 | 7,800 | 0.11 |
| RETURNDATACOPY | 2 | 2,145 | 0.03 | 2 | 2,142 | 0.03 |
| DIV/EXP/other arith | 416 | 2,080 | 0.03 | 475 | 2,375 | 0.03 |
| everything else | 408 | 818 | 0.01 | 404 | 810 | 0.01 |

Summary (leanvm): stack shuffling PUSH/DUP/SWAP/POP **3.06M = 47.5%**; control flow JUMP/JUMPI/JUMPDEST **1.01M = 15.7%**;
real arithmetic (ADD/SUB/MUL/MOD/MULMOD/ADDMOD) 0.84M = 13.0%; bitwise/compare 0.97M = 15.1%; memory ops 0.29M;
KECCAK256 0.12M = 1.9%. Arithmetic is mostly done in packed lanes with MUL/MOD, not MULMOD (only 4,687 MULMOD, almost all in WhirRounds).

- KECCAK256: leanvm 2,386 hashes / 184,188 bytes / 119,568 gas; xmss 2,900 / 221,771 / 145,008. Measured gas equals the
  30+6*words floor exactly (the hashed buffers never expand memory). By size: 65 B Merkle node 2,189 / 2,645;
  129 B 3-tree leaf (32 scalars + domain byte) 75 / 126; 321 B fold-16 ext5 leaf 37 / 41; transcript flushes 84 / 87;
  one 2,912 B hash = `keccak256(abi.encode(program))`.
- Memory expansion: per frame in the table in 1a (exact 3w + w^2/512 of the frame's peak). Total 140,260 / 158,689, of
  which the verifier frame's quadratic term alone is 80k / 94k. Dynamic parts by opcode (leanvm): CALLDATACOPY 121,089
  (copy words + expansion), KECCAK words 47,988, MSTORE expansion 36,254, MCOPY 14,663.
- Spill (profile.py: MLOAD/MSTORE at fixed low addresses after PUSH1/2, 6 gas each incl. PUSH): 76,182 / 91,086
  (12,697 / 15,181 accesses); largest in groupWeightShared 8.8k, rangeSum 5.8k, stirThreeCommitments 3.6k/5.8k.
- CALLDATALOAD 5,607 / 6,528 (16.8k / 19.6k gas); CALLDATACOPY 461 / 508 ops, bytes copied: Verifier 153,162 / 172,744,
  WhirRounds 62,720 / 75,504, ExecutionClaims 46,820, Constraints 22,976.
- Solc bounds-checked memory index helper (`JUMPDEST DUP1 MLOAD DUP3 LT ISZERO PUSH2 JUMPI ... SHL ADD ADD SWAP1 JUMP`,
  16 ops, 58 gas): executed 2,323 (Verifier) + 1,080 (ExecutionClaims) + 1,049 (Constraints) + 802/894 (WhirRounds) =
  **5,254 / 5,334 calls = 305k / 309k gas** in the helper alone, plus the caller's push/jump; another ~1,360 inline index checks.

Per-function opcode mix (self gas by pc, top 40) is in `gas/profile/out/an_leanvm.md` / `an_xmss.md`.

## 3. Structural counts (probes; per verification)

| item | leanvm | xmss |
|---|---|---|
| WHIR config (variables, firstFold, nextFold, OOD, finalRounds) | 23, 5, 4, 1, 6 | same |
| round queries (r0 3-tree / r1 / r2 / final) | 25 / 15 / 12 / 10 | 42 / 18 / 13 / 10 |
| query PoW bits (r0 / r1 / r2 / final) | 28 / 28 / 25 / 23 | 28 / 28 / 28 / 28 |
| other PoW checks | 5 x 4 bits (4 folding-PoW in r2 + 1 batching) | 1 x 4 bits |
| 3-tree opening (initial commitments) | 25 unique of 25 queries, height 24, 32 base scalars/leaf, 465 siblings/tree | 42/42, height 21, 32 scalars, 615 siblings/tree |
| fold-16 openings (ext5 rows, 80 scalars/leaf) | heights 24/23/22, unique 15/12/10, siblings 279/224/185 | heights 21/20/19, unique 18/13/10, siblings 281/205/153 |
| Merkle node hashes (65 B) | 2,189 (3x489 + 293 + 235 + 194) | 2,645 |
| leaf hashes | 112 (75 x 129 B, 37 x 321 B) | 167 (126 x 129 B, 41 x 321 B) |
| node hashes per query path | ~19.5 (naive 22-24; multiproof saves ~15-20%) | ~15.8 (naive 19-21) |
| sibling digests in calldata | 2,083 x 30 B | 2,484 x 30 B |
| sumchecks via Polynomial.sumcheck | AIR: 17 rounds, degree 11; WHIR: 5+4+4+4+6 = 23 rounds, degree 2 | same |
| GKR/LogUp sumcheck rounds (GroupedLogUp section/fractions) | not separately counted | not counted |
| transcript reads | 3,077 scalars read (603 ext5 elements in 51 readExtension calls + 16 readBase calls) | 3,073 |
| challenger samples (ext5) / index samples | 85 / 62 | 85 / 83 |
| challenger keccak flushes | 84 | 87 |
| ext5 x ext5 multiplications (packed, 5 MUL + 5 MOD each, 467 gas/call) | **2,752** (1,729 `_mulPacked` + 1,023 deduped `mulE` in Constraints) = **1,284,928 gas (20.0%)** | 2,855, ~1.33M (18.7%) |
| ext5 squares / packed eq / ext add / ext sub | 79 x 413 / 259 x 828 / ~2,048 x 107 / ~683 x 117 gas | 79 / 258 / ~2,169 / ~730 |
| base-field MULMOD / ADDMOD | 4,687 / 1,887 | 5,487 / 2,091 |

## 4. Calldata anatomy (leanvm; xmss in `out/cd_xmss.md`)

| section | bytes | zero | nonzero | gas |
|---|---:|---:|---:|---:|
| openings: Merkle sibling digests (2,083 x 30 B) | 62,490 | 253 | 62,237 | 996,804 |
| openings: leaf rows (BE u32 scalars) | 21,440 | 3,089 | 18,351 | 305,972 |
| transcript (LE u32 scalars in 8-scalar blocks) | 13,088 | 1,136 | 11,952 | 195,776 |
| -- of which block padding (195 zero slots) | 780 | 780 | 0 | 3,120 |
| Program (verifying key: configs, capacity, WHIR rounds) | 2,880 | 2,706 | 174 | 13,608 |
| Proof head + sparkPoint/liftPoint (uint256 words) + length words | 1,984 | 1,024 | 960 | 19,456 |
| ABI tail padding of `openings` | 6 | 6 | 0 | 24 |
| selector + top offsets | 68 | 61 | 7 | 356 |

xmss: siblings 2,484 x 30 = 74,520 B, leaf rows 29,248 B (5,997 zero), transcript 12,960 B (167 padding slots).
Pure ABI padding is negligible (6-8 bytes); left-padded small uint256 words in Program/Proof head cost ~3.7k zero bytes
(~15k gas). Calldata is already a near-minimal byte format; 61% of it is 30-byte sibling digests. Changing it is
forbidden (rule 2), so calldata is reported, not ranked. EIP-7623 floor (3.85M / 4.55M) is not binding.

## 5. Ranked headroom candidates (conservative; leanvm numbers, xmss in brackets)

Floors assume the same algorithm and data format; "headroom" = current - floor; realistic = what I would expect a
careful worker to actually get. Overlaps: #2 and #4 are partly inside the function totals of #1, #5, #8, #9.

| # | candidate | where the gas goes now | floor estimate | headroom (theoretical / realistic) | confidence |
|---:|---|---|---|---|---|
| 1 | ext5 multiply (`_mulPacked`, deduped `mulE`) | 2,752 calls x 467 = 1.285M (20%) [1.33M]; ~62 ALU ops + ~25 PUSH + ~45 DUP/SWAP + call/return per call | ~400 gas/call inlined with ideal scheduling (62 ALU ~230, constants ~75, ~25 DUP/SWAP ~75, no call) | 185k / 60-120k (inlining limited by EIP-170: Constraints has 2.6 KB left). Lazy reduction in sums of products (skip some of the 5 MODs when terms are accumulated) not estimated. | medium-low |
| 2 | solc bounds-checked memory index helper | 5,254 helper calls x 58 + caller ~15 = ~380k [~390k]; plus ~1,360 inline checks | unchecked address calc ~12-17 gas | ~300k / 100-200k (needs a proof per site that i < length, plus a test; code size grows if inlined) | medium |
| 3 | Merkle glue (`_openCanonicalThree/Batch`, `_hashRows`, `_sortedUnique`) | 706k [875k] inclusive, of which keccak 113k [138k]; ~199 gas per node hash in the 3-tree walk, ~327 per hash in the single-tree walk, insertion sort 48k [89k] | keccak + ~40 gas data movement per hash + leaf canonical checks + sort: ~260k [~330k] | ~445k [~545k] / 100-200k (already hand-written Yul; stack-bound: DUP/SWAP 97k in the 3-tree walk) | low-medium |
| 4 | ext5 add/sub kept out of line (`addLanes` with `leave`) | ~2,048 x 107 + ~683 x 117 = 300k [316k] | ~40 gas inline | ~180k / 50-120k (authors kept it out of line to save ~3 KiB; EIP-170 is the constraint) | medium-low |
| 5 | cross-contract marshaling (abi encode/decode of 26 KB + 107 KB args, 21.9 KB `Claimed` return, Program decode) | caller-side ~218k (T2/T5 minus callee frames) + entry decode 86k | raw copies: ~15k copy words + 7,800 cold calls | ~250k / 80-150k (only if callee interfaces may change; WORKER_RULES say "same external ABI" - orchestrator must decide whether the callee ABIs count) | medium-low |
| 6 | transcript read/observe/sample (readExtension, observe, sample, sampleBase, `_sampleUint32`) | ~380k [~382k] for 3,077 scalars, 85 ext samples, 62 indices | ~15 gas/scalar + keccak + sample extraction: ~80k | ~300k / 40-100k (code is already lane-parallel; readExtension averages 3.4k gas per call over 51 calls, ~285 gas per ext5 element incl. absorb; the per-call fixed part is the visible target) | low |
| 7 | WHIR fold-leaves (`_dotBaseRadix80`, `_evaluateFinalRow16`, mulForms, evaluatePair, fold16) | phase W4 657k [962k] | not derived (radix-80 lane arithmetic, no simple per-op floor) | unknown / 30-90k (10%) | low |
| 8 | memory expansion of the Verifier frame | 97.5k [115.3k], quadratic part 80k [94k], set by placing the 107 KB WHIR call buffer above ~96 KB of earlier allocations | C(args + live data); live data before the call not measured | ~60k / 0-50k (needs liveness analysis of the earlier 96 KB) | low |
| 9 | initial-weight evaluation glue (T6: groupWeightShared, statementCommon, rangeSum, selector; helper-glue columns) | T6 911k [891k]; of it, glue ~180k and spill 15k; the rest is ext arithmetic counted in #1/#4 | not derived | ~100k / 30-70k | low |
| 10 | spilled variables (solc memory spill, all contracts) | 76k [91k] at 6 gas per access | 0 if everything stays on the stack (DUP costs 3, so net ~3 per access) | ~40k [~45k] / 10-30k | medium |

Not ranked: Poseidon AIR linear layers (`partialRounds` proper ~123k + `fullRoundPair` 111k + `_transform` 46k = ~280k;
inner loop ~330 gas/iteration vs ~150 achievable in theory, but tail reductions are needed to keep 80-bit lanes from
overflowing; perhaps 30-60k, low confidence). Calldata (format frozen). PoW checks (cheap: one readBase + sampleBits each).

Could not measure / caveats:
- Callee-side ABI decode cost is only approximated by the `<entry>` bucket; with via-IR, decoding inside a function body is spread over the function's own and glue columns.
- profile.py attributes by source map: deduplicated Yul code (the mulE case) and `<file scope>` utility code are charged to whatever source location solc assigned. The ext5 multiply total above corrects one known case; others may exist.
- xmss phase numbers are half of a two-verification probe run (default profile, `submit` path), so they are approximate.
- GKR/LogUp sumcheck rounds are not separately counted.
- All "realistic" numbers are judgement, not measurement; savings of this size usually cost bytecode, and three of the four contracts are within 2.6-6.5 KB of EIP-170.
