# Round 1: compiler configuration sweep (verifier/foundry.toml only)

No change under `verifier/src`. The baseline was reproduced first: 7,992,346 (GroupedLogupKeccakPow28T6) and
8,953,053 (xmss_terminal) tx gas.

Method: `FOUNDRY_PROFILE=deploy` build into its own out/cache directory, settings given as `FOUNDRY_*` variables
or as an alternate config (`FOUNDRY_CONFIG`), then `tools/verifier-gas/txgas.py` on both fixtures. That script
deploys all four contracts on anvil with the EIP-170 limit, checks that the proof is accepted, and checks that a
corrupted proof is rejected. Every row marked "fits" passed that check (`rejects_corrupted: true`). "over" means
at least one contract is larger than 24,576 bytes and fails to deploy. For those rows the gas column is the
value from a copy of txgas.py run with `--disable-code-size-limit`, shown for information only.
Sizes are runtime bytes: V = LeanVmGroupedTerminalVerifier, C = LeanVmConstraints, E = LeanVmExecutionClaims,
W = LeanVmWhirRounds. Settings not listed are the baseline: solc 0.8.28, via_ir, runs 2000,
evm_version prague (the forge 1.10 default), anvil cancun.

## Adopted configuration

Settings: `constantOptimizer = false`, plus a custom `optimizerSteps` sequence (row w1). Everything else is unchanged.

| fixture | tx gas before | tx gas after | delta | exec before | exec after |
|---|---|---|---|---|---|
| GroupedLogupKeccakPow28T6 | 7,992,346 | 7,828,585 | -163,761 (-2.05%) | 6,439,350 | 6,275,589 |
| xmss_terminal | 8,953,053 | 8,770,312 | -182,741 (-2.04%) | 7,119,381 | 6,936,640 |

Sizes: V 20,002, C 23,218 (1,358 bytes of headroom), E 15,331, W 21,940.
Gates: `forge test --offline` passes 46/46. The differential (`diff.py`, 4000 mutations, seed 1, both fixtures)
reports `ok: true` with 0 divergences.

Mechanism, from static opcode counts over the four runtimes:
- `constantOptimizer = false`: the legacy EVM-assembly constant optimizer stops replacing 32-byte constants with
  cheaper-to-store computed sequences. PUSH32 goes from 203 to 485, and gas falls by 95k to 103k.
- The step sequence adds a second SSA, simplify and reverse-SSA pass (`xa[r]EscLMcCTUtTOntnfDIulLculVcul`) and
  iterates it in a `[...]` loop to a fixed point, in place of the default's straight-line structural-simplification
  and full-inliner tail (`scCTUtgvifMx[scCTUt] TOntnfDIulgvifM`). Static counts: JUMP 2230 to 2204, JUMPI 1155 to
  1190, SWAP1 1482 to 1451. This saves a further 69k to 80k on top of the constant-optimizer change.

## Measurements (tx gas; delta against the baseline)

| id | setting | Pow28T6 | delta | xmss | delta | V / C / E / W | EIP-170 |
|---|---|---|---|---|---|---|---|
| base | baseline | 7,992,346 | 0 | 8,953,053 | 0 | 18068/21922/13308/19438 | fits |
| runs200 | runs 200 | 8,653,690 | +661,344 | 9,649,826 | +696,773 | 17281/20645/12229/18460 | fits |
| runs1000 | runs 1000 | 8,032,932 | +40,586 | 8,990,855 | +37,802 | 17816/21381/12615/19109 | fits |
| runs1500 | runs 1500 | 8,008,485 | +16,139 | 8,964,995 | +11,942 | 18002/21583/12619/19250 | fits |
| runs2200 | runs 2200 | 7,986,514 | -5,832 | 8,946,279 | -6,774 | 18068/21985/13308/19501 | fits |
| runs2400 | runs 2400 | 7,982,674 | -9,672 | 8,942,055 | -10,998 | 18068/21985/13308/19570 | fits |
| runs2500-2700 | runs 2500, 2600, 2700 (identical) | 7,979,122 | -13,224 | 8,938,503 | -14,550 | 18068/23439/13308/19570 | fits |
| runs2800 | runs 2800 | (8,366,109) | +373,763 | (9,366,558) | +413,505 | 26137/23439/13392/28560 | over: V, W |
| runs3000 | runs 3000 | (8,608,306) | +615,960 | (9,608,459) | +655,406 | 26137/30730/13392/28560 | over: V, C, W |
| runs5000 | runs 5000 | (8,282,554) | +290,208 | (9,255,110) | +302,057 | 26792/31411/13766/29030 | over: V, C, W |
| runs20000 | runs 20000 | (7,883,464) | -108,882 | (8,838,438) | -114,615 | 28486/33409/14232/31126 | over: V, C, W |
| runs1M | runs 1,000,000 | (7,866,772) | -125,574 | (8,818,395) | -134,658 | 30057/33781/15452/32558 | over: V, C, W |
| solc .29-.36 | solc 0.8.29 to 0.8.36 (evm osaka) | 7,992,346 | 0 | 8,953,053 | 0 | same as base | fits |
| solc .37 | solc 0.8.37 | 7,992,056 | -290 | 8,952,169 | -884 | 18069/21922/13308/19443 | fits |
| solc .38/.39 | solc 0.8.38, 0.8.39 | 7,992,044 | -302 | 8,952,157 | -896 | 18068/21921/13307/19442 | fits |
| solc 0.9.0 | solc 0.9.0 | build fails: `pragma ^0.8.28` excludes it | | | | | |
| s39r2700 | 0.8.39, runs 2700 | 7,978,820 | -13,526 | 8,937,607 | -15,446 | 18068/23438/13307/19574 | fits |
| s39 evm | 0.8.39, evm cancun, prague or osaka | 7,992,044 | -302 | 8,952,157 | -896 | same | fits |
| hardfork | base or 0.8.39 run on anvil cancun, prague, osaka | identical to cancun | 0 | | 0 | | fits |
| nohash | bytecode_hash none | 7,992,346 | 0 | 8,953,053 | 0 | each contract -41 B | fits |
| nocbor | cbor_metadata false (needs hash none) | 7,978,820 at 0.8.39/2700 | same as s39r2700 | | | each contract -54 B | fits |
| d1 | constantOptimizer false | 7,897,347 | -94,999 | 8,850,293 | -102,760 | 20658/23689/15324/22059 | fits |
| d1 r1000 | + runs 1000 | 7,921,997 | -70,349 | 8,872,027 | -81,026 | 19696/23261/14195/21447 | fits |
| d1 r1500 | + runs 1500 | 7,908,821 | -83,525 | 8,858,365 | -94,688 | 19842/23478/14275/21438 | fits |
| d1 r2400 | + runs 2400 (identical to 2000) | 7,897,347 | -94,999 | 8,850,293 | -102,760 | same as d1 | fits |
| d1 r2700 | + runs 2700 | reverted | | | | 20658/25068/15324/22059 | over: C |
| d1 s39 | + solc 0.8.39 | 7,897,045 | -95,301 | 8,849,397 | -103,656 | 20658/23688/15323/22063 | fits |
| d2 | inliner false | 8,035,222 | +42,876 | 9,017,768 | +64,715 | 18057/21838/12647/19138 | fits |
| d3 | cse false | 8,039,593 | +47,247 | 9,003,667 | +50,614 | 18596/22192/13710/19627 | fits |
| d4 | deduplicate false | (7,999,142) | +6,796 | (8,959,849) | +6,796 | 19929/26365/14481/21444 | over: C |
| d5 | peephole false | (8,102,976) | +110,630 | (9,075,465) | +122,412 | 20328/26501/14741/21606 | over: C |
| d6 | orderLiterals false | 7,992,346 | 0 | 8,953,053 | 0 | same as base | fits |
| d7 | stackAllocation false | build fails: stack too deep | | | | | |
| via_ir off | via_ir false | build fails: stack too deep (LeanVmGroupedLogUp.sol:328) | | | | | |
| y4 | steps `u` (minimal; negative control) | 12,079,449 | +4,087,103 | 13,232,095 | +4,279,042 | 21681/22634/16645/22282 | fits |
| y0/y1/y3/y7 | wrong "default" strings (old 0.8.13-0.8.20 one and variants, no trailing SSA pass) | (~9.27M-9.40M) | +1.27M to +1.41M | | | V about 25.5k, C about 29k, W about 28-30k | over: V, C, W |
| y6 | constOpt on + w1-like loop | 7,927,416 | -64,930 | 8,876,928 | -76,125 | 17803/21369/13611/19447 | fits |
| z0 | constOpt off + the true 0.8.28 default string (sanity) | 7,897,347 | -94,999 | 8,850,293 | -102,760 | identical to d1 | fits |
| z1 | z0 with the main body in a `[...]` loop | 7,843,067 | -149,279 | 8,784,989 | -168,064 | 20365/23458/15513/22719 | fits |
| z2 | z0 with the main body run twice | 7,845,976 | -146,370 | 8,787,898 | -165,155 | 20365/23464/15453/22742 | fits |
| z3 | z0 without full inliner (`gvifM`) | 8,606,260 | +613,914 | 9,598,453 | +645,400 | 20637/21057/16690/22330 | fits |
| z4 | z0 + trailing SSA pass, no loop | 7,876,713 | -115,633 | 8,823,421 | -129,632 | 20532/22781/14943/22051 | fits |
| z7/z9 | loop including the default's structural tail B | 7,843,038 | -149,308 | 8,784,960 | -168,093 | 20363/23455/15513/22723 | fits |
| **w1** | **loop [A + SSA pass], no B (adopted)** | **7,828,585** | **-163,761** | **8,770,312** | **-182,741** | **20002/23218/15331/21940** | **fits** |
| z6/z8/z10/z12/z14/w4 | w1 + `xa[rul]`, doubled pass, two loops, no `jmul[jul]`, other cleanup | 7,828,585 | -163,761 | 8,770,312 | -182,741 | identical to w1 (fixed point) | fits |
| w2 | w1 + extra `gvifM` in the loop | 7,831,199 | -161,147 | 8,772,910 | -180,143 | 20096/23452/15331/21940 | fits |
| w3 | w1 with the SSA pass before A | reverted | | | | 29332/26130/16328/31833 | over: V, C, W |
| z11 | w1 at runs 2500 | reverted | | | | 20002/24597/15331/21940 | over: C (+21 B) |
| z13 | w1 on solc 0.8.39 (steps without `h`/`g`) | 7,828,915 | -163,431 | 8,770,153 | -182,900 | 20002/23217/15339/21939 | fits |
| ec1m | per-file runs 1M for LeanVmExecutionClaims.sol (`compilation_restrictions`) | reverted | | | | V compiled at 1M too (30057) | over: V |
| inv | runs 1M default, V/W/C pinned to 2700 | 7,979,122 | -13,224 | 8,938,503 | -14,550 | identical to runs 2700 | fits |

## Findings

- Under the baseline settings, runs gives at most -13k/-15k (2500-2700). At 2800 runs V and W are the first
  contracts past EIP-170 (26,137 and 28,560 bytes); C follows at 3000. Even with no size limit, 2800-5000 runs
  cost more gas than 2000. Only from 20,000 runs is the gas lower, and those builds do not deploy.
- Per-contract runs do not work without source changes. A `compilation_restrictions` entry on a file also
  applies to every file that imports it, and V imports both E and W (through ExecutionClaims, also C). So V is
  always built at the highest runs of any of them. Importing interfaces instead would allow E at 1M runs
  (15,452 bytes, fits), but that is a source change.
- Newer solc: 0.8.29 to 0.8.36 produce the same code apart from the metadata hash. 0.8.37 and later save
  300 to 900 gas, with mixed sign on top of w1 (+330 / -159). Not adopted: the offline container has only
  0.8.28. 0.9.0 does not compile (the pragmas in src, test and script are ^0.8.28).
- evm_version and hardfork make no difference. No solc version emits CLZ, even for osaka with 0.8.31 or later
  (verified by an opcode scan). The verifier calls no precompile, so neither EIP-7883 (MODEXP) nor any other
  osaka change applies. The EIP-7623 floor (3.85M and 4.55M) does not bind. The result is therefore not
  hardfork-dependent.
- bytecode_hash none and cbor_metadata false save 41 to 54 bytes per contract. That is far too little to move
  the size jump at 2800 runs (about +8 KB), so they bring no gas.

## Not adopted / ruled out

runs other than 2000-2400 with w1 (2500 puts C 21 bytes over); solc 0.8.37+ (sub-1k gain, mixed sign);
solc 0.9.0; via_ir false; stackAllocation false; inliner, cse, deduplicate or peephole off; orderLiterals;
metadata stripping; per-file runs; repeating or reordering the loop body.
