# Round 2: code-size headroom turned into gas

Adopted: the round-1 flag settings (constantOptimizer off + step sequence w1), per-contract optimizer
runs through foundry `compilation_restrictions`, and KoalaBearExt5.add/sub at every former
KoalaBearExt5Shared call site. Tx gas (anvil cancun, `tools/verifier-gas/txgas.py`):

| | V / C / E / W bytes | Pow28T6 | xmss_terminal |
|---|---|---|---|
| gasopt (start of round 2) | 18251 / 22008 / 15161 / 20352 | 7,119,261 | 8,063,137 |
| + interfaces between the contracts | identical bytecode | 7,119,261 | 8,063,137 |
| + deploy job without tests/scripts | 18251 / 22008 / 14150 / 20352 | 7,116,944 | 8,060,821 |
| + w1 flags, all runs 2000 | 20086 / 23486 / 15802 / 23159 | 6,978,274 | 7,906,625 |
| **adopted: + inline add/sub, runs V 2000, C 900, E 5000, W 900** | **20086 / 24060 / 16021 / 22336** | **6,940,303** | **7,864,747** |

Adopted vs gasopt: -178,958 / -198,390. Vs the w1 flags alone: -37,971 / -41,878. Spare bytes after
the pending Merkle rewrite (+0.8 KB on W): V 4,490, C 516, E 8,555, W ~1,440.

## Why per-contract runs needed source changes
A restriction on a file applies to every file importing it. Before: V imported E and W, E imported C
and V, LeanVmGroupedExecution imported C and W. Now the callers use `ILeanVmConstraints`,
`ILeanVmWhirRounds` (ILeanVmCallees.sol) and `ILeanVmExecutionClaims` (ILeanVmTerminal.sol); the
contracts inherit them, so the frozen tests' `new X(...)` and `abi.encodeCall(X.f, ...)` still compile.
`Proof`/`Program` stay in V (tests name them `Terminal.Proof`; an inherited struct is not reachable
as `Derived.S`), so E imports V's file and V keeps the unrestricted base runs. The deploy profile
skips test/ and script/, since the tests import all four contracts and no single runs value
satisfies all restrictions. Leaving the tests out of the solc job alone changes E by -1,011 bytes
and -2.3k gas: the code solc emits depends on the job's composition (seen again: the same E source
at 5000 runs is 16,021 or 16,721 bytes depending on the job), so every size here is from the exact
build, and uniform-build curves are a guide only.

## Runs vs gas vs size (one contract varied, others from the uniform runs-2000 build; tx gas Pow28T6 / xmss)
w1 flags, KoalaBearExt5Shared kept (Shared) or inlined (inl):

| contract | runs | bytes | Pow28T6 | xmss |
|---|---|---|---|---|
| ref (all 2000) | | | 6,978,274 | 7,906,625 |
| V | 200 / 1000 / 2000=2500 / >=5000 | 16906 / 18154 / 20086 / 30172 | +12,114 / +6,054 / 0 / -13,784 | +11,892 / +5,964 / 0 / -13,506 |
| C Shared | 200 / 1000 / 2000=2500 / >=5000 | 22257 / 22863 / 23486 / 34438 | +8,787 / +4,437 / 0 / -10,942 | +8,781 / +4,437 / 0 / -10,930 |
| C inl | 200 / 500 / 600 / 700 / 800 / 900 / 1000 / 2000 / 1M | 22284 / 22281 / 22336 / 23409 / 23705 / 24060 / 25819 / 27519 / 38869 | -13,325 / -17,501 / -18,575 / -28,445 / -28,418 / -30,332 / -34,172 / -36,986 / -48,216 | same within 6 gas |
| E | 200 / 1000 / 2000 / >=5000 | 14423 / 14801 / 15802 / 16021 | +26,188 / +6,937 / 0 / -337 | +26,185 / +6,934 / 0 / -332 |
| W Shared | 200 / 1000 / 2000 / >=5000 | 21022 / 22185 / 23159 / 34144 | +66,580 / +7,495 / 0 / -6,521 | +72,523 / +4,543 / 0 / -8,258 |
| W inl | 1000=1100 / 1200 / 1500 / 2000 / 1M | 23338 / 23860 / 23956 / 25019 / 36004 | -10,254 / -10,554 / -11,427 / -16,156 / -22,677 | -14,778 / -15,078 / -16,050 / -17,422 / -25,680 |

Restricted builds (exact; V 2000, C inl 900, E 5000): W inl 700 22,085 (6,944,686 / 7,869,703),
800 22,154 (6,940,846 / 7,865,479), **900 22,336 (6,940,303 / 7,864,747)**, 1000 23,630
(6,937,351 / 7,861,183; only 146 bytes spare after Merkle). Partial inlining of W (WhirArithmetic only
at 1000/1500/2000: 23,290 / 23,303 / 24,366; WhirFolding only: 23,138 / 23,037 / 24,100) is worse at
every fitting size. E at 2000 instead of 5000: +337 / +332. C inl at 700 instead of 900: +1,887 /
+1,881 for 651 more bytes of room (the fallback if C ever needs it).

Base flags (no w1), from the uniform builds: V 2500 -1.4k; C 2500 -1.4k; E >=100000 -10.4k (16,143
bytes); W 2500 -4.5k; inlined C is worse below 1M runs (+4.3k at 2000, 24,282 bytes). w1 plus the
per-contract runs above beats every base-flag assignment that fits.

## Dead code (step 1)
`gas/r2size/sizemap.py` charges each runtime byte to its source function and traces all 8 calldata
(`sizemap_before.txt`). Executed: V 16,995 / 18,198, C 21,717 / 21,955, E 14,556 / 15,108, W
17,511 / 20,299 code bytes. Not compiled into any deployed contract already: `LeanVmWhir.verify`,
`stir` (the `codec != 1` path), `verifyTwoCommitments`, `stirTwoCommitments`,
`LeanVmTwoCommitmentExecution.verifyTwoCommitmentsWithPublicMemory` (no deployed contract calls them;
no bytes map to them). The unexecuted rest is revert paths and the generic `foldLeaf` path
(`evaluate_hypercube`, ~0.7 KB in W), which a program with `fold` other than 4/5 reaches: nothing
checks `fold`, and `program` is attacker-controlled, so it stays. Nothing was removed.
Duplicated across contracts: transcript reading (readBase/readExtension/sample/duplex in V, E, W),
ext5 arithmetic, `LeanVmUnchecked`. Each contract reads its own part of the transcript, so moving
it would add calls on the hot path; not attempted.
