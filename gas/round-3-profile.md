# Round 3: profile of `gasopt` after 6 adopted changes (measurement + analysis only)

Branch `w/r3-profile` = `gasopt` b6237e9. `verifier/src` untouched. Build `FOUNDRY_PROFILE=deploy` (frozen settings; the
separately landed compiler-settings change is ignored). Everything ran in the `gas` container. Reproduces the round notes:

| fixture | tx gas (round 0 -> now) | execution (round 0 -> now) | calldata gas | runtime bytes V / C / E / W |
|---|---|---|---:|---|
| GroupedLogupKeccakPow28T6 (leanvm) | 7,992,346 -> **6,605,156** | 6,439,350 -> **5,052,160** (-21.5%) | 1,531,996 | 19,248 / 22,008 / 15,787 / 22,308 |
| xmss_terminal | 8,953,053 -> **7,393,124** | 7,119,381 -> **5,559,452** (-21.9%) | 1,812,672 | same |

Files (all under `gas/profile/r3/`, scripts reusable):
`profile_*.txt` (tools profile.py), `attr.py`/`attr_*.{txt,json}` (profile.py with `LeanVmUnchecked` and `KoalaBearExt5Shared`
added to the leaf set, so leaf code is charged to the calling *source* function; also per (caller, leaf) pairs),
`trace_*.log`/`an_*.md`/`classes.md` (gas/profile/trace.py + analyze.py; raw JSON not committed, 6 MB each),
`jumps.py` + `callsites.py` (per-call-site kernel counts from a JUMP trace; finds the mulAdd/mulBase call sites only, since
`_mulPacked`'s entry is shared by deduplicated copies; raw JSON not committed),
`bounds_*.txt` (gas/profile/bounds.py), `spec_phases.py` -> `phases_leanvm.txt`/`phases_xmss2x.txt` (tools probe.py, anchors
updated, finer T6/E5/W12 split), `spec_struct.py` -> `struct_*.txt` (probe_count.py), `spec_gws.py` -> `gws_*.txt`
(per-statement split of `groupWeightShared`), `bycount.py` (gas of one pc-attributed function grouped by execution count,
which separates deduplicated bodies), `helper.py` (per-execution cost of a solc helper), `top40.py` -> `top40.md`.
xmss probe numbers are from `testProverCalldata` (two verifications) and are halved below; probe builds keep the
console.log probes, each costing ~2k, so sub-phase sums are 1-3% above the deploy trace.

## 1. Where the 5.05M / 5.56M go now

### 1a. Contracts (own execution gas; calls cost 3 x 2,600 = 7,800 beyond the callees)

| contract | leanvm | % | xmss | % | round 0 leanvm | peak memory (leanvm / xmss) | expansion gas (leanvm / xmss) [round 0] |
|---|---:|---:|---:|---:|---:|---:|---:|
| LeanVmWhirRounds | 2,094,176 | 41.5 | 2,602,529 | 46.8 | 2,550,211 | 38,144 / 40,448 B | 6,351 / 6,912 [9,560] |
| LeanVmConstraints | 1,174,686 | 23.3 | 1,173,387 | 21.1 | 1,354,087 | 44,832 / 44,768 B | 8,036 / 8,019 [7,601] |
| LeanVmGroupedTerminalVerifier | 1,135,409 | 22.5 | 1,136,527 | 20.4 | 1,595,576 | 150,976 / 170,656 B | **57,629 / 71,547** [97,499] |
| LeanVmExecutionClaims | 647,889 | 12.8 | 647,009 | 11.6 | 939,476 | 91,168 / 91,072 B | 24,400 / 24,357 [25,600] |

Memory expansion total 96,416 / 110,835 (round 0 140,260 / 158,689). The verifier's 151 KB peak is the WHIR call:
`rounds.verify(transcript, openings, ...)` ABI-encodes 99,172 B (xmss 118,884 B) of calldata copies on top of ~52 KB live data.
CALLDATACOPY bytes: V 226,602 (forward of all 101,956 B to E + the W args), W 106,138, C 37,536, E 45,604.

### 1b. Phases (probe build; xmss halved). Round-0 numbers from gas/round-1-profile.md

| phase | leanvm r0 | leanvm now | xmss r0 | xmss now |
|---|---:|---:|---:|---:|
| T1 program copy (+publicNodeInfo in r0, now inside E) | 114,585 | 11,069 | 114,533 | 11,052 |
| T2 claimProof call (E + C) | 2,397,948 | 1,919,395 | 2,395,462 | 1,929,965 |
| -- E0 validate / E1 transcript init+observe public / E2 roots+challenges | 95,881 / 155,941 / 78,926 | 52,743 / 87,912 / 48,260 | same as leanvm | 52,743 / 87,890 / 47,586 |
| -- E3 AIR sumcheck (17 rounds, degree 11) | 281,819 | 209,283 | 281,705 | 209,283 |
| -- E4 read claims / E6 public statements | 101,687 / 126,496 | 75,164 / 98,071 | 101,336 / 126,458 | 75,005 / 98,071 |
| -- **E5 AIR + LogUp evaluation (Constraints call)** | 1,396,334 | **1,210,977** | 1,394,660 | 1,209,673 |
| T3 buildStatements | 114,838 | 71,474 | 115,157 | 70,979 |
| T4 beginThreeCommitments (statement gamma sums 262 values, OOD, batching) | 291,254 | 236,815 | 291,263 | 236,603 |
| T5 WHIR rounds (WhirRounds call) | 2,664,184 | 2,164,287 | 3,365,815 | 2,677,151 |
| -- S2 Merkle openings | 733,994 | 577,978 | 908,607 | 719,480 |
| -- W4 fold leaves | 656,706 | 470,532 | 962,178 | 648,752 |
| -- **W12 continuation weights** (W12a evaluateBaseEq part / W12b OOD statementCommon) | 571,417 | **515,520** (457,106 / 57,504) | 755,953 | **688,395** (629,969 / 57,512) |
| -- S1 prepare fold weights / S0 PoW+indices | 112,214 / 52,200 | 128,806 / 48,980 | 109,615 / 61,754 | 126,205 / 57,627 |
| -- sumchecks W2+W6+W10 / W3 OOD+commit / W5 combine / W9 final poly | 157,048 / 55,930 / 55,487 / 103,632 | 112,251 / 45,208 / 42,493 / 102,664 | 152,318 / 55,895 / - / 103,666 | 108,746 / 44,998 / 55,366 / 102,667 |
| **T6 initial weights** (finishThreeCommitments) | 910,757 | **724,777** | 891,164 | **708,582** |
| -- T6a OOD statementCommon (23 coords) / T6b+c setup | | 30,000 / 24,232 | | 30,010 / 24,231 |
| -- T6d groupWeightShared group 0 (11 stmts) / group 1 (3) / group 2 (5) | | 441,387 / 107,354 / 119,402 | | 432,853 / 108,188 / 110,898 |

Constraints (E5) split by section, leanvm = xmss within 0.1% (sections in evaluation order kind 2, 0, 3, 1, 4):

| kind (table) | AIR constraint values | fractions | fraction products + Horner | alpha power | eqPolynomial | total |
|---|---:|---:|---:|---:|---:|---:|
| 0 memory | 2,828 | 28,327 | 17,008 | 1,757 | 21,232 | 71,152 |
| 1 bytecode | 2,865 | 24,583 | 17,048 | 1,773 | 18,731 | 65,000 |
| 2 execution (14 constraints) | 29,912 | 32,844 | 18,501 | 4,517 | 22,488 | 108,262 |
| 3 extension (35) | 98,090 | 42,426 | 50,069 | 5,708 | 21,258 | 217,551 |
| 4 Poseidon (96) | **490,479** | 76,962 | 123,619 | 6,827 | 17,520 | **715,407** |
| sum | 624,174 | 205,142 | 226,245 | 20,582 | 101,229 | 1,177,372 + decode 9,635 + padding 7,249 |

### 1c. Top 40 source functions (leanvm; `attr.py`: leaves incl. Unchecked/Shared charged to the calling function)

| # | file:function | leanvm total | % exec | own (self) | leaves charged | xmss total | round-0 total / own |
|---:|---|---:|---:|---:|---:|---:|---|
| 1 | LeanVmWhirArithmetic.sol:evaluateBaseEq (*a) | 348,530 | 6.9 | 274,950 | 73,580 | 508,568 | 387,310 incl. evaluatePair+mulForms |
| 2 | LeanVmPolynomial.sol:hornerFrom | 338,024 | 6.7 | 54,946 | 283,078 | 350,897 | 351,572 / 51,036 |
| 3 | LeanVmWhir.sol:groupWeightShared (*b) | 263,354 | 5.2 | 48,319 | 215,035 | 260,492 | 343,444 / 58,361 |
| 4 | LeanVmMerkle.sol:_openCanonicalThree | 251,449 | 5.0 | 241,690 | 9,759 | 334,548 | 299,456 / 291,416 |
| 5 | LeanVmAirLinear.sol:partialRounds (*c) | 241,311 | 4.8 | 230,034 | 11,277 | 241,310 | 636,039 / 600,699 |
| 6 | LeanVmWhirFolding.sol:_evaluateFinalRow16 | 211,270 | 4.2 | 205,609 | 5,661 | 234,110 | 210,826 / 205,165 |
| 7 | LeanVmMerkle.sol:_openCanonicalBatch | 205,061 | 4.1 | 200,213 | 4,848 | 192,727 | 248,670 / 236,164 |
| 8 | LeanVmGroupedLogUp.sol:section (incl. inlined fractions muls) | 193,896 | 3.8 | 16,354 | 177,542 | 193,871 | 119,568 / 29,109 |
| 9 | LeanVmWhir.sol:statementCommon | 159,294 | 3.2 | 10,440 | 148,854 | 159,294 | 234,261 / 22,666 |
| 10 | LeanVmWhirFolding.sol:_fold (base-row table fold) | 137,850 | 2.7 | 137,850 | 0 | 231,588 | (new; was _dotBaseRadix80 227,100) |
| 11 | LeanVmTranscript.sol:readExtension | 134,483 | 2.7 | 117,302 | 17,181 | 134,482 | 172,098 / 124,899 |
| 12 | LeanVmAirLinear.sol:fullRoundPair (its cubes are in #5) | 109,023 | 2.2 | 101,815 | 7,208 | 109,023 | 110,783 / 106,647 |
| 13 | LeanVmAir.sol:extensionConstraints | 106,598 | 2.1 | 5,976 | 100,622 | 106,598 | 22,249 (muls were in #5) |
| 14 | LeanVmPolynomial.sol:hornerBaseAllEqual | 102,039 | 2.0 | 97,509 | 4,530 | 102,043 | 102,731 / 98,201 |
| 15 | LeanVmPolynomial.sol:nextAndEq | 98,084 | 1.9 | 3,512 | 94,572 | 95,124 | 120,095 / 6,059 |
| 16 | LeanVmPackedPolynomial.sol:eqPolynomial | 97,263 | 1.9 | 10,307 | 86,956 | 95,990 | 80,878 / 10,459 |
| 17 | LeanVmAir.sol:executionConstraints | 90,246 | 1.8 | 2,618 | 87,628 | 90,223 | 30,151 (muls were in #5) |
| 18 | LeanVmWhir.sol:powBaseMany | 82,818 | 1.6 | 81,321 | 1,497 | 92,310 | 83,490 / 81,877 |
| 19 | LeanVmGroupedLogUp.sol:fractions | 70,824 | 1.4 | 23,399 | 47,425 | 70,824 | 82,407 / 25,661 |
| 20 | LeanVmWhirWeight.sol:rangeSum | 66,424 | 1.3 | 19,913 | 46,511 | 63,919 | 155,204 / 26,764 |
| 21 | LeanVmWhirWeight.sol:selector | 66,363 | 1.3 | 33,485 | 32,878 | 62,101 | 89,514 / 43,340 |
| 22 | KeccakChallenger.sol:sampleExt5Packed | 65,846 | 1.3 | 65,636 | 210 | 66,591 | (new) |
| 23 | LeanVmWhirArithmetic.sol:prepareBaseEq | 63,242 | 1.3 | 4,971 | 58,271 | 63,086 | 67,043 / 5,097 |
| 24 | LeanVmMerkle.sol:_sortedUnique | 58,174 | 1.2 | 49,781 | 8,393 | 105,004 | 53,588 / 47,964 |
| 25 | LeanVmMerkle.sol:_hashRows | 57,948 | 1.1 | 57,201 | 747 | 79,965 | 104,463 / 103,617 |
| 26 | LeanVmAir.sol:poseidonConstraints | 57,839 | 1.1 | 12,978 | 44,861 | 57,791 | 53,057 / 13,019 |
| 27 | LeanVmPackedPolynomial.sol:evaluateBaseHypercube | 57,446 | 1.1 | 44,480 | 12,966 | 57,446 | 61,214 / 45,342 |
| 28 | LeanVmPolynomial.sol:sumcheck | 55,127 | 1.1 | 20,115 | 35,012 | 55,127 | 94,633 / 30,404 |
| 29 | LeanVmWhir.sol:stirThreeCommitments | 52,856 | 1.0 | 11,464 | 41,392 | 86,958 | 59,809 / 11,433 |
| 30 | LeanVmGroupedTerminalVerifier.sol:claimProof (forward + returndata) | 47,691 | 0.9 | 47,555 | 136 | 60,302 | (new) |
| 31 | LeanVmAirLinear.sol:_transform | 45,757 | 0.9 | 44,665 | 1,092 | 45,757 | 46,026 / 45,094 |
| 32 | LeanVmWhirWeight.sol:_get8 (rangeSum muls charged here) | 42,208 | 0.8 | 1,488 | 40,720 | 38,304 | - |
| 33 | LeanVmGroupedExecution.sol:open | 41,940 | 0.8 | 2,943 | 38,997 | 46,940 | 89,014 / 2,997 |
| 34 | LeanVmPolynomial.sol:coefficients | 39,214 | 0.8 | 6,152 | 33,062 | 39,214 | 44,966 / 5,585 |
| 35 | LeanVmWhir.sol:sharedCommon | 38,243 | 0.8 | 15,133 | 23,110 | 38,243 | 35,067 / 20,071 |
| 36 | LeanVmWhir.sol:evaluateContinuationWeights | 35,637 | 0.7 | 3,831 | 31,806 | 47,985 | 20,430 / 5,505 |
| 37 | LeanVmPackedPolynomial.sol:eqTable | 35,303 | 0.7 | 2,985 | 32,318 | 35,303 | 61,514 / 7,677 |
| 38 | LeanVmPolynomial.sol:expand | 34,213 | 0.7 | 2,861 | 31,352 | 34,213 | 38,932 / 4,998 |
| 39 | LeanVmTwoCommitmentExecution.sol:matchPublicMemoryExtension | 33,615 | 0.7 | 15,795 | 17,820 | 33,615 | 72,540 / 25,335 |
| 40 | LeanVmAir.sol:_word (= _quinticProduct's 50 muls) | 33,571 | 0.7 | 2,784 | 30,787 | 33,617 | 31,259 |

Mis-attribution corrected (by execution-count grouping, `bycount.py`):
- (*a) the evaluateBaseEq loop has 62k more mapped to `LeanVmWhirRounds.sol:<file scope>` (pcs executed 390 x 94 and 338 x 75 gas,
  same counts as its pair/mulForms iterations): true cost **~337k leanvm / ~490k xmss = 6.5k per call**.
- (*b) `statementCommon`'s product multiplies (~130) are charged to `groupWeightShared` (it is inlined through `sharedCommon`).
- (*c) solc deduplicated `cubeE` of `fullRoundPair` into `partialRounds`: pcs executed 148 times (128 full-round + 20 partial cubes)
  = 115,292 gas = **779 per cube**; the partial-round inner loop is 300 x 306 = 91,800; the rest 23k. `fullRoundPair` proper
  (round-constant add, lane spreading, MDS rows) is 101,815 for 8 rounds.
- The round-0 `mulE` artifact is gone: every ext5 multiply now maps to `KoalaBearExt5.sol:_mulPacked`.

Leaf kernels by themselves (pc-attributed; calls from MUL counts / per-call cost):

| kernel | leanvm | xmss | calls (leanvm) | gas per call (self) | round 0 |
|---|---:|---:|---:|---:|---:|
| `KoalaBearExt5._mulPacked` | 703,452 | 702,530 | 1,530 (C 727, V 597, W 157, E 49) | 461 | 807,187 (+477,741 deduped) |
| `KoalaBearExt5.mulAdd` | 443,777 | 471,587 | 867 (V 416, W 244, E 207) | 512 | - |
| `KoalaBearPackedField.eq` | 158,759 | 158,175 | 259 (V 141, C 76, W 42) | 613 | 214,369 |
| `KoalaBearExt5Shared.add` / `.sub` (out of line, C and W) | 77,598 / 48,938 | same | ~2,000 / ~1,100 | 24-31 + call | (Shared new in r1) |
| `LeanVmUnchecked.at` / `.put` | 73,212 / 23,091 | same | | | - |
| `_squarePacked` / `_scalarMul` (mulBase) | 31,727 / 13,227 | same | 77 / 69 | 413 / 192 | 32,660 / - |
| `<file scope>` V / W / E / C / GroupedLogUp | 192,383 / 185,905 / 106,657 / 71,441 / 60,882 | 196,399 / 229,748 / 106,604 / 71,361 / 60,882 | | | 534,954 / 252,296 / 288,671 / 117,649 / 109,278 |

ext5 multiply family total (mul + mulAdd + eq + square + cubes): 703k + 444k + 159k + 32k + 115k = **1.45M = 28.8% of execution**
(xmss 1.48M, 26.6%), for 2,733 ext products + 148 cubes. Round 0: 1.28M (20%) for 2,752 multiplies + cubes inside: the count barely
moved, the per-call price went from 467 to 461 (mul) and the add was folded into 867 mulAdds.

## 2. Opcode classes (exact; sum = execution gas)

| class | leanvm count | leanvm gas | % | xmss gas | % | round-0 leanvm gas | % |
|---|---:|---:|---:|---:|---:|---:|---:|
| PUSH0-32 | 345,742 | 1,030,905 | 20.41 | 1,116,774 | 20.09 | 1,280,932 | 19.89 |
| DUP1-16 | 246,844 | 740,532 | 14.66 | 821,859 | 14.78 | 913,200 | 14.18 |
| SWAP1-16 | 217,083 | 651,249 | 12.89 | 720,468 | 12.96 | 839,772 | 13.04 |
| POP | 9,616 | 19,232 | 0.38 | 21,114 | 0.38 | 25,714 | 0.40 |
| AND/OR/XOR/NOT/SHL/SHR | 219,150 | 657,450 | 13.01 | 716,100 | 12.88 | 791,496 | 12.29 |
| LT/GT/EQ/ISZERO | 35,110 | 105,330 | 2.08 | 115,176 | 2.07 | 181,848 | 2.82 |
| JUMP / JUMPI / JUMPDEST | 35,850 / 28,374 / 53,405 | 286,800 / 283,740 / 53,405 | 12.35 | 304,504 / 309,800 / 57,389 | 12.08 | 500,376 / 430,630 / 82,207 | 15.74 |
| ADD / SUB | 126,343 / 20,927 | 379,029 / 62,781 | 8.74 | 416,775 / 65,634 | 8.68 | 444,882 / 69,999 | 8.00 |
| MUL / MOD | 27,934 / 21,997 | 139,670 / 109,985 | 4.94 | 158,185 / 121,060 | 5.02 | 154,645 / 113,335 | 4.16 |
| MULMOD / ADDMOD | 4,687 / 1,887 | 37,496 / 15,096 | 1.04 | 43,896 / 16,728 | 1.09 | 37,496 / 15,096 | 0.82 |
| MLOAD / MSTORE / MCOPY (incl. expansion) | 47,186 / 16,567 / 85 | 141,565 / 66,724 / 13,159 | 4.38 | 162,532 / 71,962 / 13,147 | 4.45 | 172,587 / 98,642 / 14,789 | 4.44 |
| KECCAK256 | 2,386 | 119,568 | 2.37 | 145,008 | 2.61 | 119,568 | 1.86 |
| CALLDATACOPY (incl. expansion) / CALLDATALOAD | 2,488 / 2,837 | 118,212 / 8,511 | 2.51 | 139,277 / 10,074 | 2.69 | 122,472 / 16,821 | 2.16 |
| STATICCALL beyond callee / RETURNDATACOPY | 3 / 2 | 7,800 / 1,380 | 0.18 | 7,800 / 1,377 | 0.17 | 7,800 / 2,145 | 0.15 |
| other | | 2,549 | 0.05 | 2,813 | 0.05 | 2,898 | |

- Stack shuffling PUSH/DUP/SWAP/POP: **2.44M = 48.3%** (xmss 2.68M, 48.2%) - the share went *up* from 47.5%: what was removed was
  mostly control flow (JUMP* 1.01M -> 0.62M) and compare/branch glue. Real arithmetic (ADD/SUB/MUL/MOD/MULMOD/ADDMOD) is 744k = 14.7%.
- KECCAK256: 2,386 / 2,900 hashes, 184,188 / 221,771 bytes, gas = the 30 + 6*words floor exactly (unchanged since round 0).
- Memory: expansion per frame in 1a; spill (profile.py, 6 gas per access incl. PUSH) 94,860 / 108,750, **up** from 76,182 /
  91,086 (largest: `groupWeightShared` 16,950, WhirRounds file scope 16,316 (stir/fold glue), Constraints file scope 5,953, rangeSum 5,862).
- Calldata: 2,837 CALLDATALOAD; CALLDATACOPY bytes V 226,602 / W 106,138 (2,290 sibling copies) / C 37,536 / E 45,604.
- Calls: 3 STATICCALL x 2,600 cold. Arguments: V->E 101,956 B (the whole calldata), E->C 13,988 B, V->W 99,172 B; returns 13,728 / 32 / 928 B.

## 2b. Compiler checks still executed (bounds.py; leanvm, xmss within 2%)

| kind | executions | approx. gas each (helper.py) | approx. total |
|---|---:|---:|---:|
| array bounds via helper (`Panic 0x32`) | 2,364 (C 1,071, W 482, V 441, E 370) | 58 helper + ~12 call = ~70; unchecked load ~12 | ~165k, removable ~135k |
| array bounds inline | 59 | ~20 | 1k |
| overflow via helper | 1,095 (V 572, C 200, W 168, E 155) | 43 + ~12 | ~60k |
| overflow inline | 1,345 (W 560, C 487, E 161, V 137) | ~15 | ~20k |
| allocation (`Panic 0x41`) | 800 | ~25 | ~20k (mostly needed) |

Hottest sites (executions; full list in `bounds_*.txt`):
- C `LeanVmAir.sol` 551 bounds over 143 sites: constant-index reads `flat[k]`/`shift[k]`/`state[i]` (e.g. Air.sol:215-226 32 each);
  C `LeanVmGroupedLogUp.sol` 521 over 75 sites: `c.betaEq[0]/[1]/[15]` at :258 (150), `values[start + k - 1]` in `helper` :145 (40),
  `point[i]` in integerMle :131 (30), `f[...]` constant indices in `fractions`/`virtualBus`.
- W `LeanVmWhirRounds.sol:10` 560 overflow (40 sites, file-scope mapped: checked arithmetic in inlined stir/round code) and
  `LeanVmWhir.sol` 345 bounds (35 sites: `folding[i][j]` :1451-1452 97, `indices[i]`/`leafOffsets[i]`/`queries.values[i]` :309-331 111).
- V `LeanVmWhir.sol:914` `first + j` 228 overflow (deliberately kept checked by w/bounds: no proof), `LeanVmWhirWeight.sol:49/55` 150,
  `LeanVmWhir.sol:970/870` 70 bounds, `LeanVmGroupedExecution.sol` 153 bounds (buildStatements), V `<file scope>` 137 overflow.
- E: 209 overflow (47 sites), 370 bounds spread over Transcript/TwoCommitmentExecution/GroupedLogUp.layout.
Round 0 after w/bounds: 2,613 bounds, ~2,780 overflow; now 2,423 bounds, 2,440 overflow. The remaining ~1,070 in Constraints are
the largest block w/bounds did not touch (only `_zero`/`_quinticProduct` there).

## 3. Top functions: per call, count, floor, residual

Floor = ALU ops that must execute (+ unavoidable PUSH of shift/constant immediates); residual = what is left.

| function | calls / executions (leanvm) | gas per call now | floor estimate | residual |
|---|---|---:|---:|---|
| `_mulPacked` | 1,530 | 461 (PUSH 105, DUP/SWAP 144, ALU 203, JUMP 9) | ~300 inline (5 MUL, 5 MOD, ~51 bit/add; ~25 immediates) | call/return ~20 at caller + ~70 stack scheduling; no checks |
| `mulAdd` | 867 | 512 (ALU 225, PUSH 128, DUP/SWAP 151) | ~330 | same as above |
| `Packed.eq` | 259 | 613 | ~400 | same |
| cubeE (deduped in partialRounds) | 148 | 779 | ~450 (9 MUL, 10 MOD, ~60 ops) | stack scheduling |
| evaluateBaseEq | 52 calls, 390 pairs (12 x 10, 15 x 14, 25 x 18 variables) | 6.5k/call = ~860 per pair | ~380 per pair (3 MULMOD, 9 MUL, 9 MOD, ~55 ops) | DUP/SWAP 218 + PUSH 109 per pair, the `switch` first-pair test every iteration, 94+75 gas file-scope glue per pair |
| hornerFrom | 26 calls, 544 mulAdd steps | 615 per step (512 + 101 loop/call) | ~400 per step with the kernel inline | call into mulAdd + argument shuffling ~60, loop ~40 |
| _openCanonicalThree | 1 call, 1,467 node hashes (3 trees) | 165 per hash (keccak 48) | ~90 per hash | frontier stack traffic (DUP 46k, JUMP* 22k) |
| _openCanonicalBatch | 3 calls, 722 hashes | 277 per hash | ~100 | 1,183 JUMPs, loop control |
| partialRounds inner loop | 300 iterations | 306 | ~200 (4 MUL, 5 MOD, 2 constant loads, 2 slots) | 0 checks; stack |
| _evaluateFinalRow16 | 37 ext leaves, 555 MACs | 264 per MAC + 1,513 per leaf | ~170 per MAC (3 MULMOD, 3 ADDMOD, ~25 ops) | stack; already below mul+add (~520) |
| _fold (base rows) | 300 x 8-scalar blocks | 392 | ~280 (10 MUL, masks) | stack |
| statementCommon | 183 coordinates (V 141, W 42) | ~1,090 per coord (eq 613 + mul 461) | 2 ext products per coordinate | none algorithmic; 354 `at` loads |
| nextAndEq | 2 calls, 33 coords | 2.95k per coord | ~2.2k (4 mul + 1 mulAdd + 4 add/sub) | call overheads |
| eqPolynomial (C) | 5 calls, 76 coords | 1.28k per coord | ~1.0k | |
| readExtension | 51 calls, 603 ext elements | 223 per element | ~120 | per-call fixed part ~1.1k |
| powBaseMany | 62 indices, 756 MULMOD | 1.34k per index | ~1.0k (12 MULMOD + loop) | |
| hornerBaseAllEqual | 1 call, 640 inner iterations | 131 per iteration (96 body + 35 loop) | ~95 | loop control (unroll) |
| fullRoundPair | 4 calls (8 rounds) | 25.5k per pair excl. cubes | ~18k | MDS is 16 MAC/row as 2 lane-words |

## 4. Algorithmic opportunities (concrete findings)

All counts are per verification and identical for both fixtures unless marked (AIR, LogUp and initial weights do not depend
on the query count). Cost unit: one ext5 product as called = ~490 gas (461 + call), mulAdd ~540, out-of-line Shared add ~45.

**A1. LogUp fingerprints: distribute beta over `address + k`** (`LeanVmGroupedLogUp.sol` 211-216, 243-258).
`fp = betaEq[0] * (f[s] + k) + betaEq[1] * value + betaEq[15]` is computed with a full product for every fraction, although
the address operand is one of a handful of ext values plus a small integer k. Executions: kind 0 line 214 x8
(`betaEq[0] * (busAddress + i<<h)`), kind 1 line 216 x8 (`betaEq[12] * ...`, plus `betaEq[15].mulBase(2)` recomputed 8 times),
kind 3 line 258 x15 (3 distinct f, k = 0..4), kind 4 line 258 x32 (4 distinct f, k = 0..3, 0..3, 0..7, 0..15).
Rewrite: `betaEq[0]*f[s]` once per section, `k*betaEq[0]` as a running sum (one canonical add per step), `(i<<h)*beta` as
`beta.mulBase(1<<h)` once then repeated addition. Saves 7 + 7 + 12 + 28 = **54 products** and 7 mulBase, adds ~55 adds:
**~22-25k** both fixtures. Equivalence: F_p^5 is a ring; beta*(a + k) = beta*a + k*beta, k*beta = beta + ... + beta;
canonical add/sub/mul give the unique representative, so results are bit-identical *provided every operand is canonical*
(betaEq comes from eqTable of sampled values, f from readExtension: both canonical; the proof must cite where).
`EF.fromBase(i << height)` can no longer revert in the rewrite, so the proof must also show it never did (i <= 7, height <= 23
from `layout`'s range requires, 7 << 23 < p). Soundness-critical (LogUp denominators): adversarial audit + differential vs a
byte-identical copy.

**A2. groupWeightShared: carry the running gamma power through rangeSum; share suffix weights per depth** (`LeanVmWhir.sol`
936-948, `LeanVmWhirWeight.sol` 106-127). (i) `rangeSum`'s local `gammaPower` ends at gamma^count (the product of gamma^width
over its blocks, widths summing to count), and `groupWeightShared` then recomputes gamma^count by popcount(count) products and
multiplies the result by `runningGamma` in a mulAdd. Starting `gammaPower` at `runningGamma` instead makes the returned sum
already scaled (the final mulAdd becomes a plain add) and leaves runningGamma * gamma^count in `gammaPower`. For the 11 rangeSum
statements (counts 110, 29, 25, 20, 13, 10, 8, 8, 5, 5, 5): 27 popcount products + 11 = **38 products, ~18k** (16 products if
only the end value is returned). (ii) `suffixWeights[k]` depends only on (point, depth, k, gammaSquares) and is rebuilt per
statement (one mulAdd + one mul + one sub per k): 36 k-steps now, 20 with one table per distinct depth (depths 5, 6, 7, 9, 10 in
`struct_leanvm.txt`), **16 x ~1,000 = ~16k**. Total **~30-34k**, both fixtures. Equivalence: associativity/commutativity of the
field product (canonical results are unique); (ii) is memoisation keyed by (point pointer, depth) on an immutable point. The
`interleavedWeight` path (memory statement) has the same structure (4 factors with gammaSquares) and could join the table.
Soundness-critical (final WHIR equation): audit.

**A3. AIR constraints that share a selector factor** (`LeanVmAir.sol` 139-164, 74-81, 245-249; Horner in `LeanVmGroupedLogUp.section` 313-316).
Runs of consecutive constraints multiplied by the same flag: extension `* flat[3]` x5, `* flat[4]` x5, `* flat[5]` x5,
`* flat[1]` x5, `notStart *` x7; execution `flagDeref *` x2, `jumping *` x3, `(ONE - jumping) *` x2 (also computed twice);
Poseidon `gateLo *` x4, `gateHi *` x8 (interleaved, stride alpha^2). In the alpha-Horner, a run of r values f*d_j costs 2r
products; `f * Horner_alpha(d_j)` then `constraint * alpha^r` costs r + 1. Saves ~22 + 4 + ~9 - 4 (alpha^2, ^4, ^5, ^7) =
**~30 products, ~12-15k**. Equivalence: sum alpha^e_j f d_j = alpha^e_last * f * sum alpha^(e_j - e_last) d_j; the emission
order and every exponent must be preserved exactly. Requires the Evaluator to carry pre-combined groups with their alpha
step, i.e. a restructure of `_zero`/`_finish`/`section`'s Horner. Soundness-critical (constraint polynomial); C is tight.

**A4. `_quinticProduct` (2 calls x 25 products, `LeanVmAir.sol` 330-362)**: a 5-term Karatsuba-like formula (13 products,
Montgomery 2005) instead of schoolbook 25: -24 products (+~70 out-of-line adds) = **~7-9k**. Equivalence: polynomial identity
over the commutative ring F_p^5 before the X^5 = 1 - X^2 reduction (which stays). C size +~0.5 KB.

**A5. Small-constant multiplications done as `mulBase`** (5 MULMOD + repack, ~190 gas): `integerMle` 30 x
`point[i].mulBase(1 << (L-i-1))` (`LeanVmGroupedLogUp.sol` 129-133) is Horner at x = 2: `out = out + out + point[i]`;
`mulBase(2)` (Air.sol:65, :147 x5, LogUp :216 x8 hoistable) = one add; `mulBase(4..64)` in the two domain sums
(Air.sol:112-113, :196-197, LogUp :188-194) = Horner with doubling. ~65 mulBase -> adds: **~5-8k**. Exact identities.

**A6. Horner steps with the mulAdd kernel in the loop** (`LeanVmPolynomial.hornerFrom` 51-76, `coefficients` 242-254,
`evaluateContinuationWeights` 659-666): 544 + 63 + 55 = 662 steps call an out-of-line mulAdd; a per-contract assembly loop with
the kernel body inline removes the call/return and argument shuffling, ~40-60 gas per step: **~25-40k** (+~300 B in each of
V, E, W). Not algebraic (same operations), but `mulAdd`'s canonical-operand precondition carries over.

Checked and found *not* to be waste (so not ranked):
- eq factors (`statementCommon`, `eqPolynomial`, `nextAndEq`, OOD `expand`): 2 products per coordinate is the minimum for
  eq(a, b) * acc with both a and b in the extension. The per-kind claim points are nested (reversed suffixes of one sumcheck point),
  but each is paired with a *different* alignment of the WHIR point / equality vector (index sums differ per height), so no
  factor is shared across kinds; `sharedCommon` already shares by pointer within a kind, and `nextAndEq` already yields the
  equality for the same point. Spark/lift prefixes are enforced 0/1 (`validateTwoCommitmentConfig` 162-167) but
  `padding = 0` in both fixtures (23 variables), so 1-2 coordinates only.
- `statementValuesGammaSum` (262 mulAdd = 135k in T4) and the AIR alpha-Horner: one product per value is the minimum with
  independent gamma / alpha; the values are not reused elsewhere.
- Sumcheck round evaluations (AIR 17 x 11, WHIR 23 x 2 products): Horner is already minimal for the frozen coefficient format.
- ext x base products: the packed ext x ext product is only 5 MUL + 5 MOD; a dedicated base x ext saves ~150 gas per call, and
  the only base operands left are the constants in A5 (query points are already handled by evaluateBaseEq / hornerBaseAllEqual).
- Lazy reduction over sums of products: the packed product's 64-bit convolution lanes already use 4(p-1)^2; summing two products
  overflows them. The Kronecker MULMOD MAC (as in `_evaluateFinalRow16`, ~350 incl. preparing the second operand) breaks even
  with mul+add only for dot products of >= ~11 terms; the only one (kind-2 fingerprint, 13 terms, LogUp:230-233) gains < 1k.
- evaluateBaseEq (continuation weights, 457k / 630k): eq(pow(x), r) needs one ext product per pair of variables with the 64-bit
  lane packing (a pair is a cubic in x with 4 terms = the lane limit). Groups of 4 variables need 80-bit lanes: ~1,400 gas per 4
  variables, the same as two pairs now. The x_j are distinct per round and the point suffixes differ per round: nothing to share.
  Only the micro-level residual (~480 per pair) remains (see B4).
- Poseidon AIR (490k): cubes are needed for every committed S-box; the sparse partial rounds are already in 80-bit lane form; the tail
  cannot skip a reduction (tail * u32 weight would leave 80-bit lanes). A circulant-MDS fast multiply (CRT over x^8 -/+ 1) could
  halve the 4,096 lane-MACs of the 8 full rounds (~15-25k) but needs a division by 2 per lane and ~1 KB in C: speculative.

## 5. What is NOT worth doing (measured or at floor)

- **Keccak**: 2,386 / 2,900 hashes cost exactly the 30 + 6*words floor; the count is set by the multiproof structure.
- **Merkle** (S2 578k / 719k): rewritten in round 1; 165-277 gas per hash incl. 48 keccak; stack-bound Yul that already broke the
  deploy build once (0816e8e). Further gains are small and risky.
- **WHIR fold kernels**: `_evaluateFinalRow16` at 264 gas per ext MAC is below a separate mul+add; r2-fold measured a matrix
  kernel for ext rows at +39k/+30k. Base rows `_fold` at 392 per 8 scalars.
- **ext5 kernels themselves**: ALU ~200 of 461; the rest is solc's stack scheduling of fixed Yul. Inlining all multiplies is
  blocked by EIP-170 (round 1 estimate; round 2 measured add/sub inlining in C/W = -38k, which is part of the separately landed
  compiler/size change, not counted here).
- **Transcript**: `readExtension` 223 per element, `sampleExt5Packed` 775 per sample incl. flushes (round 2).
- **Calldata** (frozen), **compiler flags** (landed separately), **solc versions / runs / per-file runs** (round-1 flags report).
- **evaluateBaseHypercube** (already lane-accumulated), **powBaseMany** windowing (~5k net after table cost),
  **eq sharing across kinds** (see section 4), **AIR/WHIR sumcheck Horner**.

## 6. Ranked top 10 for round 3 (realistic; leanvm / xmss)

| # | item | where | realistic saving | confidence | EIP-170 | audit |
|---:|---|---|---|---|---|---|
| 1 | Remaining solc checks: constant-index and loop-bounded reads in the AIR/LogUp code (1,072 bounds + ~350 index-overflow executions in C), then the hot W/V/E sites (folding[i][j], stir indices, WhirWeight:49/55, buildStatements) | C Air.sol, GroupedLogUp.sol; W Whir.sol; V | **50-90k / 55-95k** | medium-high | helper call -> inline load is byte-neutral or smaller | low (shape fuzz); per-site proof + test; keep the first-failing check and its revert data for direct callers of `Constraints.evaluate` |
| 2 | A1 LogUp fingerprint distributivity (+ hoist `betaEq[15].mulBase(2)`) | C GroupedLogUp 211-258 | **22-25k / same** | medium-high | C: small | **yes** (LogUp) |
| 3 | A2 running gamma through rangeSum + suffix-weight table per depth | V WhirWeight.rangeSum, Whir.groupWeightShared | **25-32k / same** | medium-high | V has 5.3 KB | **yes** (WHIR final weights) |
| 4 | A6 Horner loops with the mulAdd kernel inline (hornerFrom, coefficients, continuation) | V, E, W Polynomial.sol, Whir.sol | **25-40k / 27-42k** | medium-low | +~300 B each; **W tight** | no (same ops), canonical precondition |
| 5 | A3 shared-flag factoring in the AIR alpha-Horner | C Air.sol + LogUp.section | **10-15k / same** | medium-low | **C tight** (+0.5-1 KB) | **yes** (constraint polynomial) |
| 6 | evaluateBaseEq loop: peel the first pair out of the `switch`, keep constants/pointers on the stack, remove the file-scope glue per pair (94 + 75 gas) | W WhirArithmetic 45-148 | **15-30k / 20-40k** | low-medium | **W tight** | low (bit-identical kernel; r2fold harness) |
| 7 | A4 Karatsuba-like quintic product | C Air.sol 330-362 | **6-9k / same** | medium | **C tight** | yes (AIR) |
| 8 | Verifier memory peak: build the WHIR call buffer before/below dead data (buildStatements and gamma sums can follow the call's encoding; the E returndata copy is already reused) | V GroupedExecution.open, Verifier | **8-15k / 10-18k** | low-medium | V ok | low |
| 9 | hornerBaseAllEqual: unroll the 64-coefficient loop x2/x4 | W Polynomial 116-135 | **8-12k / same** | medium | **W tight** (+~150 B) | low |
| 10 | A5 small constants as adds/doubling Horner (integerMle, mulBase(2..64)) | C Air.sol, GroupedLogUp | **5-8k / same** | high | C: neutral or smaller | low |

Realistic total if all ten land: **~175-275k leanvm (2.6-4.2% of tx gas), ~185-295k xmss**; after the usual losses (code size
forcing lower runs, stack-too-deep fallbacks, items that measure as no-ops) expect **~120-200k**. The easy 17-21% is gone:
nearly half of what remains is stack shuffling inside fixed kernels that solc schedules, and the algorithmic slack I could find
in the AIR, LogUp, initial weights, continuation weights and sumchecks is ~75-95k in total (A1-A5). Items 1, 4, 6 are
micro-level; 2, 3, 5, 7 touch soundness-critical algebra and each needs a differential test against a byte-identical copy plus
an adversarial audit. Sizes: C has 2,568 B and W 2,268 B of room at the frozen settings; if the separately landed settings
include round 2's inline add/sub at C runs 900, C drops to ~0.5 KB of room (round-2-size: 24,060 B), which would block 5 and 7
unless they shrink code elsewhere (item 1 and 10 should free bytes in C).
