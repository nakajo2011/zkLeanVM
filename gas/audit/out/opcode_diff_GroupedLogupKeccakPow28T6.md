gasUsed 7,992,346 -> 7,565,743 (-426,603)
| op | count orig | count cand | d count | d gas |
|---|---:|---:|---:|---:|
| JUMP | 62,547 | 48,397 | -14,150 | -113,200 |
| JUMPI | 43,063 | 34,471 | -8,592 | -85,920 |
| PUSH2 | 128,120 | 107,427 | -20,693 | -62,079 |
| SWAP1 | 82,145 | 74,769 | -7,376 | -22,128 |
| ISZERO | 22,022 | 16,190 | -5,832 | -17,496 |
| DUP1 | 25,311 | 19,876 | -5,435 | -16,305 |
| MLOAD | 57,529 | 52,191 | -5,338 | -16,014 |
| DUP3 | 55,685 | 51,132 | -4,553 | -13,659 |
| JUMPDEST | 82,207 | 68,803 | -13,404 | -13,404 |
| LT | 24,643 | 20,412 | -4,231 | -12,693 |
| SWAP2 | 66,085 | 62,200 | -3,885 | -11,655 |
| PUSH1 | 182,431 | 179,206 | -3,225 | -9,675 |
| DUP2 | 50,768 | 48,468 | -2,300 | -6,900 |
| GT | 8,169 | 6,018 | -2,151 | -6,453 |
| SWAP5 | 27,095 | 25,417 | -1,678 | -5,034 |
| DUP6 | 21,736 | 20,320 | -1,416 | -4,248 |
| NOT | 13,779 | 12,401 | -1,378 | -4,134 |
| EQ | 5,652 | 4,343 | -1,309 | -3,927 |
| ADD | 148,294 | 147,038 | -1,256 | -3,768 |
| DUP8 | 15,868 | 14,629 | -1,239 | -3,717 |
| PUSH0 | 8,444 | 7,216 | -1,228 | -2,456 |
| SWAP8 | 7,118 | 6,461 | -657 | -1,971 |
| SHL | 56,248 | 55,611 | -637 | -1,911 |
| SWAP3 | 33,161 | 32,661 | -500 | -1,500 |
| DUP9 | 13,110 | 12,705 | -405 | -1,215 |
| SUB | 23,333 | 23,059 | -274 | -822 |
| PUSH32 | 6,261 | 5,987 | -274 | -822 |
| AND | 88,005 | 87,731 | -274 | -822 |
| DUP13 | 6,208 | 5,969 | -239 | -717 |
| SWAP7 | 10,565 | 10,408 | -157 | -471 |
| DUP11 | 16,807 | 16,663 | -144 | -432 |
| DUP16 | 229 | 183 | -46 | -138 |
| SWAP9 | 7,416 | 7,372 | -44 | -132 |
| SWAP12 | 500 | 465 | -35 | -105 |
| DIV | 416 | 396 | -20 | -100 |
| CALLDATALOAD | 5,607 | 5,580 | -27 | -81 |
| DUP15 | 561 | 553 | -8 | -24 |
| MCOPY | 42 | 42 | +0 | +9 |
| DUP10 | 14,030 | 14,039 | +9 | +27 |
| SWAP16 | 2,837 | 2,846 | +9 | +27 |
| SWAP15 | 472 | 490 | +18 | +54 |
| CALLDATACOPY | 461 | 461 | +0 | +77 |
| SWAP14 | 43 | 74 | +31 | +93 |
| MUL | 30,929 | 30,976 | +47 | +235 |
| DUP7 | 18,631 | 18,723 | +92 | +276 |
| OR | 37,455 | 37,547 | +92 | +276 |
| PUSH8 | 27,966 | 28,078 | +112 | +336 |
| SWAP13 | 203 | 327 | +124 | +372 |
| SWAP11 | 2,775 | 2,941 | +166 | +498 |
| SWAP4 | 21,060 | 21,234 | +174 | +522 |
| SWAP10 | 5,794 | 5,990 | +196 | +588 |
| POP | 12,857 | 13,183 | +326 | +652 |
| DUP12 | 7,753 | 8,173 | +420 | +1,260 |
| DUP14 | 2,440 | 2,922 | +482 | +1,446 |
| DUP4 | 31,765 | 32,369 | +604 | +1,812 |
| DUP5 | 23,498 | 24,476 | +978 | +2,934 |
| MSTORE | 20,796 | 22,053 | +1,257 | +3,825 |
| SWAP6 | 12,655 | 14,057 | +1,402 | +4,206 |
| total | | | | -426,603 |
KECCAK256 histogram identical: True count 2386 2386 bytes 184188 184188
unchanged counts: {'MULMOD': True, 'ADDMOD': True, 'MUL': False, 'MOD': True, 'KECCAK256': True, 'CALLDATALOAD': False, 'CALLDATACOPY': True, 'STATICCALL': True, 'RETURNDATACOPY': True, 'MCOPY': True, 'DIV': False, 'RETURN': True}
copies identical: True  returns identical: True  call arg/ret sizes identical: True
per-function gas delta (top 25):
    -193,380  LeanVmGroupedTerminalVerifier.sol:<file scope>
     -77,117  LeanVmExecutionClaims.sol:<file scope>
     -48,557  LeanVmGroupedLogUp.sol:<file scope>
     -28,244  LeanVmWhirRounds.sol:<file scope>
     -26,756  LeanVmConstraints.sol:<file scope>
     -12,873  LeanVmGroupedTerminalVerifier.sol:publicNodeInfo
     -12,181  LeanVmTwoCommitmentExecution.sol:<file scope>
     -11,805  LeanVmGroupedLogUp.sol:section
     -10,954  LeanVmGroupedExecution.sol:consecutive
     -10,395  LeanVmWhirWeight.sol:selector
     -10,303  LeanVmWhir.sol:groupWeightShared
     -10,059  -:<generated>
      -9,664  LeanVmWhir.sol:statementCommon
      -9,540  LeanVmTwoCommitmentExecution.sol:matchPublicMemoryExtension
      -9,431  LeanVmPolynomial.sol:sumcheck
      -7,942  LeanVmAir.sol:_quinticProduct
      -7,874  LeanVmWhir.sol:validInitialStatements
      -7,863  LeanVmWhirWeight.sol:rangeSum
      -5,946  LeanVmPolynomial.sol:reverse
      -5,212  LeanVmAir.sol:_zero
      -4,938  LeanVmWhir.sol:sharedCommon
      -4,782  LeanVmPackedPolynomial.sol:eqTable
      -4,366  LeanVmPolynomial.sol:nextAndEq
      -3,390  LeanVmAirLinear.sol:partialRounds
      -3,018  LeanVmTwoCommitmentExecution.sol:prefixedPoint
