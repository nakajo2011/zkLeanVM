## opcode classes (execution gas 5,559,452)

| class | count | gas | % | static part | dynamic part (mem exp / words) |
|---|---:|---:|---:|---:|---:|
| PUSH | 374,541 | 1,116,774 | 20.09 | 1,123,623 | -6,849 |
| cmp/bitwise | 277,092 | 831,276 | 14.95 | None |  |
| DUP | 273,953 | 821,859 | 14.78 | 821,859 | 0 |
| SWAP | 240,156 | 720,468 | 12.96 | 720,468 | 0 |
| ADD | 138,925 | 416,775 | 7.50 | 416,775 | 0 |
| JUMPI | 30,980 | 309,800 | 5.57 | 309,800 | 0 |
| JUMP | 38,063 | 304,504 | 5.48 | 304,504 | 0 |
| MLOAD | 54,175 | 162,532 | 2.92 | 162,525 | 7 |
| MUL | 31,637 | 158,185 | 2.85 | 158,185 | 0 |
| KECCAK256 | 2,900 | 145,008 | 2.61 | 87,000 | 58,008 |
| CALLDATACOPY | 2,936 | 139,277 | 2.51 | 8,808 | 130,469 |
| MOD | 24,212 | 121,060 | 2.18 | 121,060 | 0 |
| MSTORE | 18,133 | 71,962 | 1.29 | 54,399 | 17,563 |
| SUB | 21,878 | 65,634 | 1.18 | 65,634 | 0 |
| JUMPDEST | 57,389 | 57,389 | 1.03 | 57,389 | 0 |
| MULMOD | 5,487 | 43,896 | 0.79 | 43,896 | 0 |
| POP | 10,557 | 21,114 | 0.38 | 21,114 | 0 |
| ADDMOD | 2,091 | 16,728 | 0.30 | 16,728 | 0 |
| MCOPY | 85 | 13,147 | 0.24 | 255 | 12,892 |
| CALLDATALOAD | 3,358 | 10,074 | 0.18 | 10,074 | 0 |
| CALL* | 3 | 7,800 | 0.14 | None |  |
| other-arith | 416 | 2,080 | 0.04 | None |  |
| RETURNDATACOPY | 2 | 1,377 | 0.02 | 6 | 1,371 |
| CALLDATASIZE | 315 | 630 | 0.01 | None |  |
| MSTORE8 | 6 | 79 | 0.00 | 18 | 61 |
| RETURNDATASIZE | 5 | 10 | 0.00 | None |  |
| other:CALLVALUE | 4 | 8 | 0.00 | None |  |
| other:GAS | 3 | 6 | 0.00 | None |  |
| other:RETURN | 4 | 0 | 0.00 | None |  |

spill (MLOAD/MSTORE at fixed addr 0x80..0x4000 right after PUSH1/2): 18,125 ops, 54,543 gas (+PUSH ~3 each)

## per contract class gas

| class | LeanVmConstraints | LeanVmExecutionClaims | LeanVmGroupedTerminalVerifier | LeanVmWhirRounds |
|---|---:|---:|---:|---:|
| PUSH | 268,536 (89,843) | 131,294 (44,067) | 241,678 (80,936) | 475,266 (159,695) |
| cmp/bitwise | 200,322 (66,774) | 98,556 (32,852) | 170,793 (56,931) | 361,605 (120,535) |
| DUP | 166,950 (55,650) | 92,871 (30,957) | 142,191 (47,397) | 419,847 (139,949) |
| SWAP | 137,373 (45,791) | 80,649 (26,883) | 136,152 (45,384) | 366,294 (122,098) |
| ADD | 100,635 (33,545) | 48,024 (16,008) | 83,781 (27,927) | 184,335 (61,445) |
| JUMPI | 54,850 (5,485) | 48,440 (4,844) | 58,020 (5,802) | 148,490 (14,849) |
| JUMP | 70,648 (8,831) | 44,528 (5,566) | 68,488 (8,561) | 120,840 (15,105) |
| MLOAD | 32,877 (10,959) | 15,004 (4,999) | 26,121 (8,707) | 88,530 (29,510) |
| MUL | 46,680 (9,336) | 10,845 (2,169) | 30,090 (6,018) | 70,570 (14,114) |
| KECCAK256 | 0 (0) | 3,654 (40) | 810 (6) | 140,544 (2,854) |
| CALLDATACOPY | 9,396 (52) | 12,187 (77) | 94,730 (69) | 22,964 (2,738) |
| MOD | 40,235 (8,047) | 6,900 (1,380) | 28,850 (5,770) | 45,075 (9,015) |
| MSTORE | 9,030 (2,246) | 16,479 (2,542) | 11,293 (3,171) | 35,160 (10,174) |
| SUB | 19,134 (6,378) | 8,208 (2,736) | 19,557 (6,519) | 18,735 (6,245) |
| JUMPDEST | 11,249 (11,249) | 8,556 (8,556) | 11,683 (11,683) | 25,901 (25,901) |
| MULMOD | 2,760 (345) | 0 (0) | 0 (0) | 41,136 (5,142) |
| POP | 1,464 (732) | 4,144 (2,072) | 3,966 (1,983) | 11,540 (5,770) |
| ADDMOD | 0 (0) | 0 (0) | 0 (0) | 16,728 (2,091) |
| MCOPY | 780 (11) | 11,044 (54) | 987 (15) | 336 (5) |
| CALLDATALOAD | 15 (5) | 2,424 (808) | 504 (168) | 7,131 (2,377) |
| CALL* | 0 (0) | 2,600 (1) | 5,200 (2) | 0 (0) |
| other-arith | 335 (67) | 410 (82) | 50 (10) | 1,285 (257) |
| RETURNDATACOPY | 0 (0) | 0 (0) | 1,377 (2) | 0 (0) |
| CALLDATASIZE | 116 (58) | 186 (93) | 192 (96) | 136 (68) |
| MSTORE8 | 0 (0) | 0 (0) | 0 (0) | 79 (6) |
| RETURNDATASIZE | 0 (0) | 2 (1) | 8 (4) | 0 (0) |
| other:CALLVALUE | 2 (1) | 2 (1) | 2 (1) | 2 (1) |
| other:GAS | 0 (0) | 2 (1) | 4 (2) | 0 (0) |
| other:RETURN | 0 (1) | 0 (1) | 0 (1) | 0 (1) |
| total | 1,173,387 | 647,009 | 1,136,527 | 2,602,529 |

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
| LeanVmExecutionClaims:KeccakChallenger.sol:sampleExt5Packed | 40 | 12,815 | 3,654 |
| LeanVmWhirRounds:KeccakChallenger.sol:sampleExt5Packed | 29 | 2,500 | 1,356 |
| LeanVmWhirRounds:KeccakChallenger.sol:_flush | 13 | 1,772 | 732 |
| LeanVmGroupedTerminalVerifier:LeanVmGroupedTerminalVerifier.sol:verify | 1 | 2,912 | 576 |
| LeanVmGroupedTerminalVerifier:KeccakChallenger.sol:sampleExt5Packed | 4 | 276 | 174 |
| LeanVmGroupedTerminalVerifier:KeccakChallenger.sol:_flush | 1 | 156 | 60 |

## frames / memory

| contract frame | frame gas (incl. children) | peak memory bytes | expansion gas 3w+w^2/512 |
|---|---:|---:|---:|
| LeanVmConstraints | 1,173,387 | 44,768 | 8,019 |
| LeanVmExecutionClaims | 1,820,396 | 91,072 | 24,357 |
| LeanVmWhirRounds | 2,602,529 | 40,448 | 6,912 |
| LeanVmGroupedTerminalVerifier | 5,559,452 | 170,656 | 71,547 |

calls:
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmExecutionClaims: args 121,668 B, ret 0 B, overhead beyond callee 2,600, callee 1,820,396
- STATICCALL LeanVmExecutionClaims -> LeanVmConstraints: args 13,956 B, ret 32 B, overhead beyond callee 2,600, callee 1,173,387
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmWhirRounds: args 118,884 B, ret 0 B, overhead beyond callee 2,600, callee 2,602,529
copies (count, bytes): {'LeanVmGroupedTerminalVerifier:CALLDATACOPY': [69, 266024], 'LeanVmExecutionClaims:CALLDATACOPY': [77, 45540], 'LeanVmExecutionClaims:MCOPY': [54, 32307], 'LeanVmConstraints:CALLDATACOPY': [52, 37472], 'LeanVmConstraints:MCOPY': [11, 7968], 'LeanVmGroupedTerminalVerifier:RETURNDATACOPY': [2, 14624], 'LeanVmGroupedTerminalVerifier:MCOPY': [15, 8032], 'LeanVmWhirRounds:CALLDATACOPY': [2738, 128520], 'LeanVmWhirRounds:MCOPY': [5, 3424]}
returns: [{'a': 'LeanVmConstraints', 'op': 'RETURN', 'len': 32, 'depth': 3}, {'a': 'LeanVmExecutionClaims', 'op': 'RETURN', 'len': 13696, 'depth': 2}, {'a': 'LeanVmWhirRounds', 'op': 'RETURN', 'len': 928, 'depth': 2}, {'a': 'LeanVmGroupedTerminalVerifier', 'op': 'RETURN', 'len': 32, 'depth': 1}]

## self gas by pc-attributed function x class (top 40)

| contract/function | self gas | % | MULMOD | ADDMOD | KECCAK256 | MLOAD | MSTORE | PUSH | DUP | SWAP | POP | JUMP* | CALLDATA* | cmp/bitwise | ADD/SUB/MUL/MOD | mulmod# |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| WhirRounds/LeanVmWhirArithmetic.sol:evaluateBaseEq | 401,446 | 7.2 | 13,656 | 0 | 0 | 8,535 | 0 | 61,991 | 64,428 | 59,481 | 1,138 | 15,599 | 0 | 91,476 | 85,142 | 1,707 |
| Constraints/KoalaBearExt5.sol:_mulPacked | 334,686 | 6.0 | 0 | 0 | 0 | 0 | 0 | 76,230 | 54,450 | 50,094 | 0 | 6,534 | 0 | 74,052 | 73,326 | 0 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalThree | 321,783 | 5.8 | 0 | 0 | 94,464 | 9,381 | 14,154 | 38,595 | 61,128 | 22,590 | 778 | 28,446 | 11,070 | 18,213 | 22,964 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:_mulPacked | 266,919 | 4.8 | 0 | 0 | 0 | 0 | 0 | 60,795 | 43,425 | 39,951 | 0 | 5,211 | 0 | 59,058 | 58,479 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_fold | 231,588 | 4.2 | 0 | 0 | 0 | 15,120 | 0 | 39,060 | 40,446 | 37,422 | 756 | 11,466 | 1,512 | 24,948 | 60,858 | 0 |
| Constraints/LeanVmAirLinear.sol:partialRounds | 230,033 | 4.1 | 0 | 0 | 0 | 4,221 | 2,159 | 44,446 | 43,686 | 28,329 | 212 | 9,223 | 0 | 42,822 | 54,935 | 0 |
| WhirRounds/LeanVmWhirRounds.sol:<file scope> | 229,748 | 4.1 | 0 | 0 | 0 | 27,975 | 3,619 | 54,188 | 41,289 | 27,405 | 2,052 | 39,860 | 4,455 | 16,428 | 11,054 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_evaluateFinalRow16 | 227,837 | 4.1 | 15,744 | 16,728 | 0 | 5,904 | 0 | 39,975 | 39,237 | 42,681 | 0 | 11,439 | 1,968 | 40,344 | 13,817 | 1,968 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:mulAdd | 209,705 | 3.8 | 0 | 0 | 0 | 0 | 0 | 52,659 | 28,119 | 33,924 | 0 | 3,659 | 0 | 46,374 | 44,970 | 0 |
| GroupedTerminalVerifier/LeanVmGroupedTerminalVerifier.sol:<file scope> | 196,399 | 3.5 | 0 | 0 | 0 | 7,503 | 6,771 | 28,919 | 25,068 | 15,726 | 924 | 39,917 | 40,977 | 13,710 | 16,424 | 0 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalBatch | 188,149 | 3.4 | 0 | 0 | 32,496 | 5,289 | 6,234 | 27,608 | 32,667 | 21,690 | 1,630 | 30,334 | 3,834 | 14,751 | 11,616 | 0 |
| WhirRounds/KoalaBearExt5.sol:mulAdd | 156,045 | 2.8 | 0 | 0 | 0 | 0 | 0 | 39,087 | 20,907 | 25,452 | 0 | 2,727 | 0 | 34,542 | 33,330 | 0 |
| ExecutionClaims/LeanVmExecutionClaims.sol:<file scope> | 106,604 | 1.9 | 0 | 0 | 0 | 4,020 | 5,354 | 18,201 | 13,317 | 8,067 | 848 | 24,803 | 11,131 | 10,260 | 10,005 | 0 |
| ExecutionClaims/KoalaBearExt5.sol:mulAdd | 105,837 | 1.9 | 0 | 0 | 0 | 0 | 0 | 26,703 | 14,283 | 16,827 | 0 | 1,656 | 0 | 23,598 | 22,770 | 0 |
| Constraints/LeanVmAirLinear.sol:fullRoundPair | 101,815 | 1.8 | 0 | 0 | 0 | 6,954 | 1,793 | 23,431 | 16,230 | 5,055 | 36 | 6,786 | 0 | 16,254 | 25,276 | 0 |
| WhirRounds/LeanVmPolynomial.sol:hornerBaseAllEqual | 97,513 | 1.8 | 5,120 | 0 | 0 | 4,104 | 474 | 12,729 | 18,012 | 18,111 | 64 | 14,651 | 0 | 7,014 | 17,234 | 640 |
| WhirRounds/LeanVmMerkle.sol:_sortedUnique | 90,941 | 1.6 | 0 | 0 | 0 | 2,508 | 4,334 | 10,486 | 17,637 | 16,791 | 252 | 25,076 | 0 | 7,821 | 6,036 | 0 |
| WhirRounds/LeanVmWhir.sol:powBaseMany | 90,828 | 1.6 | 6,616 | 0 | 0 | 1,698 | 2,595 | 16,143 | 13,422 | 17,271 | 310 | 20,785 | 0 | 7,446 | 4,542 | 827 |
| GroupedTerminalVerifier/KoalaBearPackedField.sol:eq | 88,125 | 1.6 | 0 | 0 | 0 | 0 | 0 | 24,111 | 11,421 | 12,690 | 0 | 1,128 | 0 | 19,881 | 18,894 | 0 |
| ExecutionClaims/LeanVmTranscript.sol:readExtension | 85,195 | 1.5 | 0 | 0 | 0 | 132 | 6,163 | 19,380 | 11,904 | 12,042 | 632 | 10,738 | 1,446 | 17,970 | 4,788 | 0 |
| WhirRounds/KoalaBearExt5.sol:_mulPacked | 80,214 | 1.4 | 0 | 0 | 0 | 0 | 0 | 18,270 | 13,050 | 12,006 | 0 | 1,566 | 0 | 17,748 | 17,574 | 0 |
| WhirRounds/LeanVmMerkle.sol:_hashRows | 78,888 | 1.4 | 0 | 0 | 11,496 | 27 | 501 | 11,433 | 11,742 | 12,093 | 108 | 8,306 | 6,219 | 10,242 | 6,642 | 0 |
| Constraints/LeanVmConstraints.sol:<file scope> | 71,361 | 1.3 | 0 | 0 | 0 | 6,069 | 2,114 | 18,732 | 8,589 | 6,783 | 90 | 11,503 | 6,303 | 6,219 | 4,506 | 0 |
| WhirRounds/-:<generated> | 61,726 | 1.1 | 0 | 0 | 0 | 0 | 0 | 35,380 | 0 | 0 | 1,248 | 0 | 0 | 25,098 | 0 | 0 |
| Constraints/KoalaBearExt5Shared.sol:add | 60,887 | 1.1 | 0 | 0 | 0 | 45 | 0 | 10,845 | 4,038 | 9,015 | 350 | 19,129 | 0 | 9,195 | 8,270 | 0 |
| Constraints/LeanVmGroupedLogUp.sol:<file scope> | 60,882 | 1.1 | 0 | 0 | 0 | 6,501 | 30 | 9,225 | 6,585 | 5,208 | 38 | 19,573 | 0 | 7,167 | 6,555 | 0 |
| GroupedTerminalVerifier/LeanVmGroupedTerminalVerifier.sol:claimProof | 60,166 | 1.1 | 0 | 0 | 0 | 153 | 118 | 427 | 411 | 75 | 8 | 486 | 54,197 | 87 | 309 | 0 |
| GroupedTerminalVerifier/LeanVmWhir.sol:groupWeightShared | 48,313 | 0.9 | 0 | 0 | 0 | 6,723 | 2,406 | 16,439 | 1,266 | 636 | 594 | 16,931 | 0 | 2,901 | 417 | 0 |
| Constraints/LeanVmAirLinear.sol:_transform | 44,665 | 0.8 | 0 | 0 | 0 | 3,123 | 278 | 9,868 | 6,297 | 4,323 | 38 | 5,961 | 0 | 5,382 | 9,395 | 0 |
| ExecutionClaims/LeanVmPackedPolynomial.sol:evaluateBaseHypercube | 44,480 | 0.8 | 0 | 0 | 0 | 2,448 | 168 | 6,652 | 7,038 | 8,862 | 92 | 6,900 | 0 | 4,956 | 7,364 | 0 |
| Constraints/KoalaBearPackedField.sol:eq | 43,800 | 0.8 | 0 | 0 | 0 | 0 | 0 | 11,700 | 5,400 | 6,075 | 0 | 0 | 0 | 10,575 | 10,050 | 0 |
| ExecutionClaims/KeccakChallenger.sol:sampleExt5Packed | 42,155 | 0.8 | 0 | 0 | 3,654 | 672 | 516 | 7,831 | 6,255 | 5,376 | 1,082 | 9,353 | 0 | 5,520 | 1,896 | 0 |
| GroupedTerminalVerifier/LeanVmUnchecked.sol:at | 33,027 | 0.6 | 0 | 0 | 0 | 4,710 | 0 | 9,192 | 5,160 | 4,497 | 0 | 0 | 0 | 3,135 | 6,333 | 0 |
| GroupedTerminalVerifier/LeanVmWhirWeight.sol:selector | 30,987 | 0.6 | 0 | 0 | 0 | 411 | 153 | 4,395 | 4,302 | 6,606 | 914 | 9,868 | 0 | 3,339 | 999 | 0 |
| WhirRounds/LeanVmTranscript.sol:readExtension | 30,476 | 0.5 | 0 | 0 | 0 | 162 | 651 | 6,589 | 4,806 | 4,554 | 326 | 5,006 | 486 | 5,943 | 1,953 | 0 |
| ExecutionClaims/KeccakChallenger.sol:observeBaseArray | 30,245 | 0.5 | 0 | 0 | 0 | 1,546 | 631 | 5,299 | 6,048 | 4,557 | 20 | 2,076 | 0 | 8,301 | 1,767 | 0 |
| Constraints/KoalaBearExt5Shared.sol:sub | 29,537 | 0.5 | 0 | 0 | 0 | 0 | 0 | 4,746 | 2,028 | 3,975 | 0 | 8,836 | 0 | 4,710 | 5,242 | 0 |
| Constraints/-:<generated> | 27,688 | 0.5 | 0 | 0 | 0 | 0 | 0 | 17,228 | 0 | 0 | 38 | 0 | 0 | 10,422 | 0 | 0 |
| GroupedTerminalVerifier/LeanVmPolynomial.sol:hornerFrom | 26,319 | 0.5 | 0 | 0 | 0 | 786 | 0 | 3,465 | 3,459 | 8,187 | 152 | 8,317 | 0 | 171 | 1,782 | 0 |
| WhirRounds/KoalaBearPackedField.sol:eq | 26,250 | 0.5 | 0 | 0 | 0 | 0 | 0 | 7,182 | 3,402 | 3,780 | 0 | 336 | 0 | 5,922 | 5,628 | 0 |
