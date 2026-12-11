## opcode classes (execution gas 7,119,381)

| class | count | gas | % | static part | dynamic part (mem exp / words) |
|---|---:|---:|---:|---:|---:|
| PUSH | 468,120 | 1,395,371 | 19.60 | 1,404,360 | -8,989 |
| cmp/bitwise | 354,295 | 1,062,885 | 14.93 | None |  |
| DUP | 338,043 | 1,014,129 | 14.24 | 1,014,129 | 0 |
| SWAP | 317,140 | 951,420 | 13.36 | 951,420 | 0 |
| JUMP | 67,253 | 538,024 | 7.56 | 538,024 | 0 |
| ADD | 165,167 | 495,501 | 6.96 | 495,501 | 0 |
| JUMPI | 46,249 | 462,490 | 6.50 | 462,490 | 0 |
| MLOAD | 66,067 | 198,201 | 2.78 | 198,201 | 0 |
| MUL | 36,422 | 182,110 | 2.56 | 182,110 | 0 |
| KECCAK256 | 2,900 | 145,008 | 2.04 | 87,000 | 58,008 |
| CALLDATACOPY | 508 | 143,622 | 2.02 | 1,524 | 142,098 |
| MOD | 25,392 | 126,960 | 1.78 | 126,960 | 0 |
| MSTORE | 22,801 | 104,452 | 1.47 | 68,403 | 36,049 |
| JUMPDEST | 88,688 | 88,688 | 1.25 | 88,688 | 0 |
| SUB | 24,840 | 74,520 | 1.05 | 74,520 | 0 |
| MULMOD | 5,487 | 43,896 | 0.62 | 43,896 | 0 |
| POP | 13,621 | 27,242 | 0.38 | 27,242 | 0 |
| CALLDATALOAD | 6,528 | 19,584 | 0.28 | 19,584 | 0 |
| ADDMOD | 2,091 | 16,728 | 0.23 | 16,728 | 0 |
| MCOPY | 42 | 15,423 | 0.22 | 126 | 15,297 |
| CALL* | 3 | 7,800 | 0.11 | None |  |
| other-arith | 475 | 2,375 | 0.03 | None |  |
| RETURNDATACOPY | 2 | 2,142 | 0.03 | 6 | 2,136 |
| CALLDATASIZE | 380 | 760 | 0.01 | None |  |
| MSTORE8 | 10 | 30 | 0.00 | 30 | 0 |
| other:CALLVALUE | 4 | 8 | 0.00 | None |  |
| other:GAS | 3 | 6 | 0.00 | None |  |
| RETURNDATASIZE | 3 | 6 | 0.00 | None |  |
| other:RETURN | 4 | 0 | 0.00 | None |  |

spill (MLOAD/MSTORE at fixed addr 0x80..0x4000 right after PUSH1/2): 15,181 ops, 45,641 gas (+PUSH ~3 each)

## per contract class gas

| class | LeanVmConstraints | LeanVmExecutionClaims | LeanVmGroupedTerminalVerifier | LeanVmWhirRounds |
|---|---:|---:|---:|---:|
| PUSH | 311,418 (104,346) | 190,777 (63,940) | 315,936 (106,175) | 577,240 (193,659) |
| cmp/bitwise | 234,723 (78,241) | 142,677 (47,559) | 228,483 (76,161) | 457,002 (152,334) |
| DUP | 186,003 (62,001) | 127,431 (42,477) | 199,131 (66,377) | 501,564 (167,188) |
| SWAP | 156,441 (52,147) | 121,071 (40,357) | 176,346 (58,782) | 497,562 (165,854) |
| JUMP | 102,056 (12,757) | 85,984 (10,748) | 153,032 (19,129) | 196,952 (24,619) |
| ADD | 106,797 (35,599) | 55,815 (18,605) | 99,714 (33,238) | 233,175 (77,725) |
| JUMPI | 75,600 (7,560) | 91,570 (9,157) | 121,710 (12,171) | 173,610 (17,361) |
| MLOAD | 31,497 (10,499) | 22,206 (7,402) | 38,361 (12,787) | 106,137 (35,379) |
| MUL | 46,795 (9,359) | 11,440 (2,288) | 30,645 (6,129) | 93,230 (18,646) |
| KECCAK256 | 0 (0) | 3,654 (40) | 810 (6) | 140,544 (2,854) |
| CALLDATACOPY | 6,009 (47) | 14,336 (98) | 109,233 (70) | 14,044 (293) |
| MOD | 40,235 (8,047) | 6,900 (1,380) | 28,850 (5,770) | 50,975 (10,195) |
| MSTORE | 11,388 (2,507) | 26,094 (3,893) | 23,881 (3,439) | 43,089 (12,962) |
| JUMPDEST | 15,576 (15,576) | 15,461 (15,461) | 23,103 (23,103) | 34,548 (34,548) |
| SUB | 19,125 (6,375) | 9,093 (3,031) | 20,391 (6,797) | 25,911 (8,637) |
| MULMOD | 2,760 (345) | 0 (0) | 0 (0) | 41,136 (5,142) |
| POP | 3,398 (1,699) | 4,828 (2,414) | 6,680 (3,340) | 12,336 (6,168) |
| CALLDATALOAD | 1,311 (437) | 2,961 (987) | 747 (249) | 14,565 (4,855) |
| ADDMOD | 0 (0) | 0 (0) | 0 (0) | 16,728 (2,091) |
| MCOPY | 780 (11) | 3,124 (14) | 11,189 (13) | 330 (4) |
| CALL* | 0 (0) | 2,600 (1) | 5,200 (2) | 0 (0) |
| other-arith | 435 (87) | 400 (80) | 60 (12) | 1,480 (296) |
| RETURNDATACOPY | 0 (0) | 0 (0) | 2,142 (2) | 0 (0) |
| CALLDATASIZE | 132 (66) | 200 (100) | 214 (107) | 214 (107) |
| MSTORE8 | 0 (0) | 0 (0) | 0 (0) | 30 (10) |
| other:CALLVALUE | 2 (1) | 2 (1) | 2 (1) | 2 (1) |
| other:GAS | 0 (0) | 2 (1) | 4 (2) | 0 (0) |
| RETURNDATASIZE | 0 (0) | 2 (1) | 4 (2) | 0 (0) |
| other:RETURN | 0 (1) | 0 (1) | 0 (1) | 0 (1) |
| total | 1,352,481 | 938,628 | 1,595,868 | 3,232,404 |

## KECCAK256

total 2,900 hashes, 221,771 bytes, opcode floor (30+6*words) 145,008 gas, measured KECCAK256 op gas 145,008

| size bytes | count |
|---:|---:|
| 65 | 2,645 |
| 129 | 126 |
| 321 | 41 |
| 32 | 28 |
| 92 | 23 |
| 272 | 17 |
| 64 | 10 |
| 56 | 3 |
| 2271 | 1 |
| 96 | 1 |
| 5152 | 1 |
| 156 | 1 |
| 84 | 1 |
| 1316 | 1 |
| 2912 | 1 |

| contract:function | hashes | bytes | floor gas |
|---|---:|---:|---:|
| LeanVmWhirRounds:LeanVmMerkle.sol:_openCanonicalThree | 1,968 | 127,920 | 94,464 |
| LeanVmWhirRounds:LeanVmMerkle.sol:_openCanonicalBatch | 677 | 44,005 | 32,496 |
| LeanVmWhirRounds:LeanVmMerkle.sol:_hashRows | 167 | 29,415 | 11,496 |
| LeanVmExecutionClaims:KeccakChallenger.sol:_flush | 40 | 12,815 | 3,654 |
| LeanVmWhirRounds:KeccakChallenger.sol:_flush | 42 | 4,272 | 2,088 |
| LeanVmGroupedTerminalVerifier:LeanVmGroupedTerminalVerifier.sol:verify | 1 | 2,912 | 576 |
| LeanVmGroupedTerminalVerifier:KeccakChallenger.sol:_flush | 5 | 432 | 234 |

## frames / memory

| contract frame | frame gas (incl. children) | peak memory bytes | expansion gas 3w+w^2/512 |
|---|---:|---:|---:|
| LeanVmConstraints | 1,352,481 | 43,104 | 7,584 |
| LeanVmExecutionClaims | 2,291,109 | 93,760 | 25,557 |
| LeanVmWhirRounds | 3,232,404 | 52,800 | 10,267 |
| LeanVmGroupedTerminalVerifier | 7,119,381 | 222,496 | 115,281 |

calls:
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmExecutionClaims: args 25,828 B, ret 0 B, overhead beyond callee 2,600, callee 2,291,109
- STATICCALL LeanVmExecutionClaims -> LeanVmConstraints: args 13,956 B, ret 32 B, overhead beyond callee 2,600, callee 1,352,481
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmWhirRounds: args 126,820 B, ret 0 B, overhead beyond callee 2,600, callee 3,232,404
copies (count, bytes): {'LeanVmGroupedTerminalVerifier:CALLDATACOPY': [70, 172744], 'LeanVmExecutionClaims:CALLDATACOPY': [98, 46756], 'LeanVmExecutionClaims:MCOPY': [14, 16555], 'LeanVmConstraints:CALLDATACOPY': [47, 22944], 'LeanVmConstraints:MCOPY': [11, 7968], 'LeanVmGroupedTerminalVerifier:RETURNDATACOPY': [2, 22784], 'LeanVmGroupedTerminalVerifier:MCOPY': [13, 24064], 'LeanVmWhirRounds:CALLDATACOPY': [293, 75504], 'LeanVmWhirRounds:MCOPY': [4, 3392]}
returns: [{'a': 'LeanVmConstraints', 'op': 'RETURN', 'len': 32, 'depth': 3}, {'a': 'LeanVmExecutionClaims', 'op': 'RETURN', 'len': 21856, 'depth': 2}, {'a': 'LeanVmWhirRounds', 'op': 'RETURN', 'len': 928, 'depth': 2}, {'a': 'LeanVmGroupedTerminalVerifier', 'op': 'RETURN', 'len': 32, 'depth': 1}]

## self gas by pc-attributed function x class (top 40)

| contract/function | self gas | % | MULMOD | ADDMOD | KECCAK256 | MLOAD | MSTORE | PUSH | DUP | SWAP | POP | JUMP* | CALLDATA* | cmp/bitwise | ADD/SUB/MUL/MOD | mulmod# |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Constraints/LeanVmAirLinear.sol:partialRounds | 600,231 | 8.4 | 0 | 0 | 0 | 4,221 | 2,155 | 135,650 | 98,802 | 84,678 | 232 | 17,089 | 0 | 127,959 | 129,445 | 0 |
| GroupedTerminalVerifier/LeanVmGroupedTerminalVerifier.sol:<file scope> | 551,630 | 7.7 | 0 | 0 | 0 | 24,330 | 21,481 | 63,950 | 56,403 | 47,673 | 764 | 134,674 | 109,920 | 42,582 | 39,141 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:_mulPacked | 462,330 | 6.5 | 0 | 0 | 0 | 0 | 0 | 106,920 | 74,250 | 68,310 | 0 | 8,910 | 0 | 103,950 | 99,990 | 0 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalThree | 388,581 | 5.5 | 0 | 0 | 94,464 | 10,251 | 19,680 | 37,025 | 79,041 | 49,965 | 1,708 | 26,194 | 5,535 | 33,258 | 31,457 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_dotBaseRadix80 | 381,528 | 5.4 | 0 | 0 | 0 | 24,192 | 0 | 46,872 | 59,724 | 91,476 | 0 | 34,020 | 0 | 32,508 | 92,736 | 0 |
| WhirRounds/LeanVmWhirRounds.sol:<file scope> | 305,853 | 4.3 | 0 | 0 | 0 | 33,585 | 5,267 | 60,482 | 46,200 | 40,431 | 1,882 | 61,273 | 10,720 | 26,664 | 17,653 | 0 |
| ExecutionClaims/LeanVmExecutionClaims.sol:<file scope> | 288,232 | 4.0 | 0 | 0 | 0 | 14,148 | 21,704 | 41,524 | 38,298 | 32,049 | 1,290 | 73,778 | 13,873 | 25,338 | 25,257 | 0 |
| WhirRounds/KoalaBearExt5.sol:_mulPacked | 274,129 | 3.9 | 0 | 0 | 0 | 0 | 0 | 63,396 | 44,025 | 40,503 | 0 | 5,283 | 0 | 61,635 | 59,287 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_evaluateFinalRow16 | 227,345 | 3.2 | 15,744 | 16,728 | 0 | 5,904 | 0 | 39,975 | 39,237 | 42,558 | 0 | 11,070 | 1,968 | 40,344 | 13,817 | 1,968 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalBatch | 220,873 | 3.1 | 0 | 0 | 32,496 | 6,216 | 8,124 | 28,393 | 44,235 | 23,490 | 270 | 28,326 | 1,917 | 26,721 | 20,676 | 0 |
| WhirRounds/LeanVmWhirArithmetic.sol:mulForms | 183,024 | 2.6 | 0 | 0 | 0 | 0 | 0 | 38,688 | 20,832 | 35,712 | 0 | 0 | 0 | 44,640 | 43,152 | 0 |
| WhirRounds/LeanVmWhirArithmetic.sol:evaluatePair | 165,579 | 2.3 | 13,656 | 0 | 0 | 8,535 | 0 | 23,898 | 25,605 | 17,070 | 0 | 0 | 0 | 39,261 | 37,554 | 1,707 |
| WhirRounds/LeanVmMerkle.sol:_hashRows | 143,505 | 2.0 | 0 | 0 | 11,496 | 27 | 501 | 25,594 | 23,550 | 12,744 | 424 | 25,528 | 5,985 | 24,531 | 13,107 | 0 |
| ExecutionClaims/KoalaBearExt5.sol:_mulPacked | 119,296 | 1.7 | 0 | 0 | 0 | 0 | 0 | 27,648 | 19,200 | 17,664 | 0 | 2,048 | 0 | 26,880 | 25,856 | 0 |
| Constraints/LeanVmConstraints.sol:<file scope> | 117,538 | 1.7 | 0 | 0 | 0 | 2,442 | 6,902 | 21,231 | 14,613 | 11,118 | 140 | 34,823 | 7,320 | 10,002 | 8,378 | 0 |
| GroupedTerminalVerifier/KoalaBearPackedField.sol:eq | 117,171 | 1.6 | 0 | 0 | 0 | 0 | 0 | 30,597 | 16,920 | 15,228 | 0 | 1,128 | 0 | 32,571 | 20,727 | 0 |
| Constraints/LeanVmGroupedLogUp.sol:<file scope> | 109,278 | 1.5 | 0 | 0 | 0 | 10,524 | 30 | 16,074 | 11,835 | 10,476 | 8 | 35,491 | 0 | 14,430 | 10,410 | 0 |
| Constraints/LeanVmAirLinear.sol:fullRoundPair | 106,647 | 1.5 | 0 | 0 | 0 | 6,954 | 1,777 | 25,795 | 17,382 | 5,055 | 36 | 8,118 | 0 | 16,254 | 25,276 | 0 |
| WhirRounds/LeanVmPolynomial.sol:hornerBaseAllEqual | 98,229 | 1.4 | 5,120 | 0 | 0 | 4,104 | 1,190 | 12,729 | 18,012 | 18,111 | 64 | 14,651 | 0 | 7,014 | 17,234 | 640 |
| WhirRounds/LeanVmWhir.sol:powBaseMany | 91,375 | 1.3 | 6,616 | 0 | 0 | 1,698 | 3,142 | 16,143 | 13,422 | 17,271 | 310 | 20,785 | 0 | 7,446 | 4,542 | 827 |
| ExecutionClaims/LeanVmTranscript.sol:readExtension | 89,666 | 1.3 | 0 | 0 | 0 | 66 | 1,380 | 20,640 | 14,004 | 11,964 | 176 | 11,334 | 1,446 | 23,988 | 4,668 | 0 |
| WhirRounds/LeanVmMerkle.sol:_sortedUnique | 88,635 | 1.2 | 0 | 0 | 0 | 2,481 | 2,526 | 11,074 | 17,607 | 14,925 | 168 | 25,286 | 0 | 7,059 | 7,509 | 0 |
| WhirRounds/-:<generated> | 86,970 | 1.2 | 0 | 0 | 0 | 0 | 0 | 49,708 | 0 | 12 | 3,044 | 0 | 0 | 34,206 | 0 | 0 |
| WhirRounds/LeanVmWhirArithmetic.sol:evaluateBaseEq | 82,378 | 1.2 | 0 | 0 | 0 | 0 | 0 | 15,889 | 11,337 | 17,508 | 292 | 25,096 | 0 | 5,997 | 6,259 | 0 |
| ExecutionClaims/LeanVmTranscript.sol:observe | 82,372 | 1.2 | 0 | 0 | 0 | 1,542 | 1,536 | 19,930 | 12,282 | 10,746 | 12 | 10,278 | 0 | 22,968 | 3,078 | 0 |
| WhirRounds/KoalaBearExt5.sol:add | 77,365 | 1.1 | 0 | 0 | 0 | 9 | 0 | 9,597 | 7,371 | 14,676 | 1,942 | 21,466 | 0 | 12,591 | 9,713 | 0 |
| Constraints/KoalaBearExt5.sol:add | 66,487 | 0.9 | 0 | 0 | 0 | 45 | 0 | 7,635 | 6,033 | 12,816 | 1,770 | 19,118 | 0 | 10,800 | 8,270 | 0 |
| Constraints/KoalaBearPackedField.sol:eq | 61,725 | 0.9 | 0 | 0 | 0 | 0 | 0 | 16,275 | 9,000 | 8,100 | 0 | 0 | 0 | 17,325 | 11,025 | 0 |
| GroupedTerminalVerifier/LeanVmWhir.sol:groupWeightShared | 58,358 | 0.8 | 0 | 0 | 0 | 5,550 | 753 | 17,201 | 3,702 | 2,016 | 1,012 | 23,762 | 0 | 2,739 | 1,623 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:fold16 | 58,115 | 0.8 | 0 | 0 | 0 | 0 | 0 | 17,446 | 5,907 | 10,056 | 0 | 17,287 | 1,512 | 4,395 | 1,512 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:add | 46,664 | 0.7 | 0 | 0 | 0 | 183 | 0 | 5,475 | 4,014 | 8,997 | 1,546 | 13,622 | 0 | 7,263 | 5,564 | 0 |
| ExecutionClaims/LeanVmPackedPolynomial.sol:evaluateBaseHypercube | 45,342 | 0.6 | 0 | 0 | 0 | 2,448 | 168 | 7,076 | 7,212 | 8,742 | 88 | 7,222 | 0 | 5,022 | 7,364 | 0 |
| Constraints/LeanVmAirLinear.sol:_transform | 45,094 | 0.6 | 0 | 0 | 0 | 3,123 | 275 | 9,916 | 6,345 | 4,659 | 38 | 5,961 | 0 | 5,382 | 9,395 | 0 |
| ExecutionClaims/KoalaBearExt5.sol:add | 41,938 | 0.6 | 0 | 0 | 0 | 0 | 0 | 4,839 | 3,699 | 8,352 | 884 | 11,539 | 0 | 7,119 | 5,506 | 0 |
| Constraints/-:<generated> | 41,424 | 0.6 | 0 | 0 | 0 | 0 | 0 | 25,419 | 0 | 0 | 582 | 0 | 0 | 15,423 | 0 | 0 |
| GroupedTerminalVerifier/LeanVmWhirWeight.sol:selector | 40,431 | 0.6 | 0 | 0 | 0 | 411 | 153 | 6,843 | 6,291 | 8,706 | 914 | 12,775 | 0 | 3,339 | 999 | 0 |
| GroupedTerminalVerifier/-:<generated> | 37,021 | 0.5 | 0 | 0 | 0 | 0 | 0 | 21,957 | 0 | 0 | 472 | 0 | 0 | 14,592 | 0 | 0 |
| WhirRounds/KoalaBearPackedField.sol:eq | 34,650 | 0.5 | 0 | 0 | 0 | 0 | 0 | 8,862 | 5,040 | 4,536 | 0 | 336 | 0 | 9,702 | 6,174 | 0 |
| WhirRounds/LeanVmTranscript.sol:readExtension | 33,375 | 0.5 | 0 | 0 | 0 | 81 | 408 | 7,402 | 5,613 | 4,395 | 216 | 5,330 | 486 | 7,575 | 1,869 | 0 |
| Constraints/KoalaBearExt5.sol:sub | 32,152 | 0.5 | 0 | 0 | 0 | 0 | 0 | 6,428 | 3,024 | 2,160 | 0 | 8,836 | 0 | 5,571 | 6,133 | 0 |
