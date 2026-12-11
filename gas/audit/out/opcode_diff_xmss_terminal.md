gasUsed 8,953,053 -> 8,523,090 (-429,963)
| op | count orig | count cand | d count | d gas |
|---|---:|---:|---:|---:|
| JUMP | 67,253 | 52,895 | -14,358 | -114,864 |
| JUMPI | 46,249 | 37,532 | -8,717 | -87,170 |
| PUSH2 | 141,437 | 120,390 | -21,047 | -63,141 |
| SWAP1 | 93,778 | 86,062 | -7,716 | -23,148 |
| ISZERO | 23,649 | 17,796 | -5,853 | -17,559 |
| DUP1 | 27,446 | 21,990 | -5,456 | -16,368 |
| MLOAD | 66,067 | 60,681 | -5,386 | -16,158 |
| DUP3 | 60,214 | 55,450 | -4,764 | -14,292 |
| JUMPDEST | 88,688 | 75,177 | -13,511 | -13,511 |
| LT | 25,848 | 21,616 | -4,232 | -12,696 |
| SWAP2 | 72,417 | 68,701 | -3,716 | -11,148 |
| PUSH1 | 197,621 | 194,423 | -3,198 | -9,594 |
| DUP2 | 54,245 | 51,912 | -2,333 | -6,999 |
| GT | 9,331 | 7,076 | -2,255 | -6,765 |
| SWAP5 | 29,894 | 28,040 | -1,854 | -5,562 |
| DUP6 | 23,731 | 22,205 | -1,526 | -4,578 |
| NOT | 15,204 | 13,806 | -1,398 | -4,194 |
| EQ | 6,231 | 4,923 | -1,308 | -3,924 |
| ADD | 165,167 | 163,874 | -1,293 | -3,879 |
| DUP8 | 18,258 | 16,992 | -1,266 | -3,798 |
| PUSH0 | 8,989 | 7,741 | -1,248 | -2,496 |
| SWAP8 | 7,601 | 6,943 | -658 | -1,974 |
| SHL | 61,170 | 60,539 | -631 | -1,893 |
| DUP9 | 15,511 | 14,952 | -559 | -1,677 |
| AND | 96,512 | 96,238 | -274 | -822 |
| SUB | 24,840 | 24,566 | -274 | -822 |
| PUSH32 | 6,913 | 6,639 | -274 | -822 |
| DUP13 | 7,219 | 6,984 | -235 | -705 |
| SWAP7 | 11,907 | 11,704 | -203 | -609 |
| SWAP3 | 38,051 | 37,864 | -187 | -561 |
| DUP11 | 18,504 | 18,361 | -143 | -429 |
| SWAP9 | 8,107 | 8,022 | -85 | -255 |
| DUP16 | 237 | 191 | -46 | -138 |
| SWAP12 | 601 | 566 | -35 | -105 |
| DIV | 475 | 455 | -20 | -100 |
| CALLDATALOAD | 6,528 | 6,501 | -27 | -81 |
| DUP15 | 728 | 720 | -8 | -24 |
| MCOPY | 42 | 42 | +0 | +9 |
| SWAP16 | 2,940 | 2,949 | +9 | +27 |
| SWAP15 | 622 | 640 | +18 | +54 |
| CALLDATACOPY | 508 | 508 | +0 | +88 |
| SWAP14 | 43 | 74 | +31 | +93 |
| MUL | 36,422 | 36,469 | +47 | +235 |
| OR | 41,912 | 42,004 | +92 | +276 |
| DUP7 | 21,725 | 21,823 | +98 | +294 |
| PUSH8 | 30,265 | 30,377 | +112 | +336 |
| SWAP13 | 305 | 429 | +124 | +372 |
| SWAP11 | 3,148 | 3,319 | +171 | +513 |
| DUP10 | 16,294 | 16,493 | +199 | +597 |
| SWAP4 | 26,745 | 26,969 | +224 | +672 |
| SWAP10 | 6,610 | 6,889 | +279 | +837 |
| POP | 13,621 | 14,126 | +505 | +1,010 |
| DUP14 | 3,194 | 3,666 | +472 | +1,416 |
| DUP12 | 9,311 | 9,906 | +595 | +1,785 |
| DUP4 | 35,292 | 35,897 | +605 | +1,815 |
| DUP5 | 26,134 | 27,234 | +1,100 | +3,300 |
| MSTORE | 22,801 | 24,058 | +1,257 | +3,823 |
| SWAP6 | 14,371 | 16,153 | +1,782 | +5,346 |
| total | | | | -429,963 |
KECCAK256 histogram identical: True count 2900 2900 bytes 221771 221771
unchanged counts: {'MULMOD': True, 'ADDMOD': True, 'MUL': False, 'MOD': True, 'KECCAK256': True, 'CALLDATALOAD': False, 'CALLDATACOPY': True, 'STATICCALL': True, 'RETURNDATACOPY': True, 'MCOPY': True, 'DIV': False, 'RETURN': True}
copies identical: True  returns identical: True  call arg/ret sizes identical: True
per-function gas delta (top 25):
    -191,453  LeanVmGroupedTerminalVerifier.sol:<file scope>
     -76,944  LeanVmExecutionClaims.sol:<file scope>
     -48,557  LeanVmGroupedLogUp.sol:<file scope>
     -34,881  LeanVmWhirRounds.sol:<file scope>
     -26,756  LeanVmConstraints.sol:<file scope>
     -12,873  LeanVmGroupedTerminalVerifier.sol:publicNodeInfo
     -12,181  LeanVmTwoCommitmentExecution.sol:<file scope>
     -11,805  LeanVmGroupedLogUp.sol:section
     -10,954  LeanVmGroupedExecution.sol:consecutive
     -10,306  LeanVmWhir.sol:groupWeightShared
     -10,159  -:<generated>
      -9,966  LeanVmWhirWeight.sol:selector
      -9,664  LeanVmWhir.sol:statementCommon
      -9,540  LeanVmTwoCommitmentExecution.sol:matchPublicMemoryExtension
      -9,431  LeanVmPolynomial.sol:sumcheck
      -7,942  LeanVmAir.sol:_quinticProduct
      -7,874  LeanVmWhir.sol:validInitialStatements
      -7,656  LeanVmWhirWeight.sol:rangeSum
      -5,874  LeanVmPolynomial.sol:reverse
      -5,212  LeanVmAir.sol:_zero
      -4,938  LeanVmWhir.sol:sharedCommon
      -4,782  LeanVmPackedPolynomial.sol:eqTable
      -4,238  LeanVmPolynomial.sol:nextAndEq
      -3,651  LeanVmWhirFolding.sol:fold16
      -3,390  LeanVmAirLinear.sol:partialRounds
