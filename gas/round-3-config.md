# Round 3: round-2 compiler configuration on the grown sources

Merged `w/r2-size` (2f18008) into gasopt b6237e9. Conflict: `LeanVmWhirArithmetic.evaluateEqCache` kept gasopt's
fused assembly loop; the remaining `Shared.add/sub` sites that the fold change had added (WhirFolding
`prepareTable32` and `tableFold32`, WhirArithmetic odd-variable tail) now call `KoalaBearExt5.add/sub`
(bit-identical for every input). No other source change. foundry.toml = w/r2-size's, comment updated.

## Result (deploy profile; tx gas, anvil cancun)
Sizes V/C/E/W 21,303 / 24,060 / 17,844 / 23,821 (spare 3,273 / 516 / 6,732 / 755).

| fixture | frozen settings (gasopt) | this config | delta |
|---|---|---|---|
| GroupedLogupKeccakPow28T6 | 6,605,156 | 6,425,668 | -179,488 |
| xmss_terminal | 7,393,124 | 7,188,387 | -204,737 |
| step_upstream100zk | 6,622,621 | 6,441,731 | -180,890 |
| xmss_n12_demo90n3g24 | 7,674,125 | 7,461,931 | -212,194 |
| xmss_n1_demo90n3 | 7,368,706 | 7,164,039 | -204,667 |
| xmss_n3_upstream100zk | 6,573,921 | 6,394,016 | -179,905 |
| xmss_n5_upstream100 | 6,572,818 | 6,392,989 | -179,829 |
| xmss_n6_demo90n2 | 8,525,555 | 8,284,442 | -241,113 |

## Re-tune (exact restricted builds; all rows in gas/r3config/results.txt, tool gas/r3config/cand.sh)
Name = flags_variant_V_C_E_W runs. Variant letters move one library back to KoalaBearExt5Shared:
A Air, G GroupedLogUp (C), F WhirFolding, R WhirArithmetic (W); inl = none. w1 = constOpt off + steps;
d1 = constOpt off, default steps; base = frozen flags. FITS = every contract >= 250 bytes spare.

| candidate | V/C/E/W bytes | Pow28T6 | xmss | |
|---|---|---|---|---|
| **w1 inl 2000/900/5000/900 (adopted = merge as is)** | 21303/24060/17844/23821 | **6,425,668** | **7,188,387** | FITS |
| W: inl 800 / 700 / 500 | W 23639 / 23570 / 22175 | +543 / +4,383 / +20,406 | +732 / +4,956 / +24,966 | FITS |
| W: inl 910-1000 / 1500 | W 25115-25860 / 26478 | -2,244 .. -3,876 | -2,244 .. -3,876 | OVER |
| W: F 700 / R 800 / FR 800 / FR 1500 | 24073 / 23540 / 23426 / 24332 | +6,725 / +11,794 / +14,184 / +9,522 | +7,229 / +11,845 / +14,166 / +9,216 | F700 FITS, FR1500 <250 |
| C: inl 800 / 910 / 925-1000 | C 23705 / 24060 / 25581-25819 | +1,914 / 0 / -3,648 .. -3,840 | same | FITS / FITS / OVER |
| C: A 500 / G 800 / AG 900 / AG 2000 | 23294 / 23608 / 22625 / 23486 | +20,574 / +26,628 / +34,720 / +30,091 | similar | (AG2000: W 24412 <250) |
| V: 1000 / 1500 / 2500 / 2700-3000 | V 19367 / 20075 / 21303 / 27010 | +5,982 / +4,029 / 0 / -7,164 | same | 3000 OVER |
| E: 2000 / 10000-1M | E 17564 / 17844 | +342 / 0 | +337 / 0 | FITS |
| d1 inl 2000/500/5000/500 | 22008/22895/17751/22585 | 6,538,301 | 7,319,339 | FITS |
| d1 AGFR 2400/2400/1M/1500 | 22008/23574/18981/23970 | 6,546,150 | 7,322,292 | FITS |
| base AGFR 2500/2500/1M/2500 | 19320/22146/18981/22377 | 6,596,910 | 7,384,538 | FITS |
| base inl 2000/900/5000/900 | 19248/22294/16203/21153 | 6,714,315 | 7,514,523 | FITS |
| frozen flags + skip, AGFR all 2000 | 19248/22008/16798/22308 | 6,607,470 | 7,395,438 | FITS |

The W jump between 900 and 910 runs (+1,294 bytes) is a step, as is C's between 910 and 925. Any `Shared`
variant changes E (17,844 -> 18,544) and sometimes W, though neither uses it: the emitted code depends on the
job's composition. Sizes therefore come from the exact build only.

## Which bytecode is tested
`forge test` (default profile): w1 flags, runs 2000 for all four, revert strings kept, tests in the job.
Deployed (deploy profile): w1 flags, V 2000 / C 900 / E 5000 / W 900, strings stripped, test/ and script/
skipped. They differ, so every end-to-end harness was run on the deploy build (gas/r3config/audit.sh,
logs in gas/r3config/audit/): shape_fuzz 53,503 cases, abi_fuzz 11,481, openings_fuzz 15,213 vs baseline and
15,213 vs the frozen-settings gasopt build, tx_fuzz 40,000 vs frozen, keccak_seq 8/8 identical (vs baseline
and vs frozen), state_compare vs frozen ok on 8/8 (Keccak sequence, field-op counts, transcript/openings
calldata reads, all cross-contract payloads). vs baseline it reports ok=false only on
alg_calldataload_equal (4,370 vs 2,293 reads for the 2 bundled fixtures): the adopted Merkle/transcript changes
read calldata in bulk, and the frozen gasopt build has the same 2,293; everything else equal.
r2fold/e2e.sh: 23,954 instrumented mutations + 11,213 openings cases, 0 divergences, 0 markers; the early
rewind fault breaks all 8 fixtures (expected). diff.py 4000/seed 1: 0 divergences on 8 fixtures.
