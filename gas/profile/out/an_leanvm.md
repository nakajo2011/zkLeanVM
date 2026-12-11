## opcode classes (execution gas 6,439,350)

| class | count | gas | % | static part | dynamic part (mem exp / words) |
|---|---:|---:|---:|---:|---:|
| PUSH | 429,792 | 1,280,932 | 19.89 | 1,289,376 | -8,444 |
| cmp/bitwise | 324,448 | 973,344 | 15.12 | None |  |
| DUP | 304,400 | 913,200 | 14.18 | 913,200 | 0 |
| SWAP | 279,924 | 839,772 | 13.04 | 839,772 | 0 |
| JUMP | 62,547 | 500,376 | 7.77 | 500,376 | 0 |
| ADD | 148,294 | 444,882 | 6.91 | 444,882 | 0 |
| JUMPI | 43,063 | 430,630 | 6.69 | 430,630 | 0 |
| MLOAD | 57,529 | 172,587 | 2.68 | 172,587 | 0 |
| MUL | 30,929 | 154,645 | 2.40 | 154,645 | 0 |
| CALLDATACOPY | 461 | 122,472 | 1.90 | 1,383 | 121,089 |
| KECCAK256 | 2,386 | 119,568 | 1.86 | 71,580 | 47,988 |
| MOD | 22,667 | 113,335 | 1.76 | 113,335 | 0 |
| MSTORE | 20,796 | 98,642 | 1.53 | 62,388 | 36,254 |
| JUMPDEST | 82,207 | 82,207 | 1.28 | 82,207 | 0 |
| SUB | 23,333 | 69,999 | 1.09 | 69,999 | 0 |
| MULMOD | 4,687 | 37,496 | 0.58 | 37,496 | 0 |
| POP | 12,857 | 25,714 | 0.40 | 25,714 | 0 |
| CALLDATALOAD | 5,607 | 16,821 | 0.26 | 16,821 | 0 |
| ADDMOD | 1,887 | 15,096 | 0.23 | 15,096 | 0 |
| MCOPY | 42 | 14,789 | 0.23 | 126 | 14,663 |
| CALL* | 3 | 7,800 | 0.12 | None |  |
| RETURNDATACOPY | 2 | 2,145 | 0.03 | 6 | 2,139 |
| other-arith | 416 | 2,080 | 0.03 | None |  |
| CALLDATASIZE | 384 | 768 | 0.01 | None |  |
| MSTORE8 | 10 | 30 | 0.00 | 30 | 0 |
| other:CALLVALUE | 4 | 8 | 0.00 | None |  |
| other:GAS | 3 | 6 | 0.00 | None |  |
| RETURNDATASIZE | 3 | 6 | 0.00 | None |  |
| other:RETURN | 4 | 0 | 0.00 | None |  |

spill (MLOAD/MSTORE at fixed addr 0x80..0x4000 right after PUSH1/2): 12,697 ops, 38,189 gas (+PUSH ~3 each)

## per contract class gas

| class | LeanVmConstraints | LeanVmExecutionClaims | LeanVmGroupedTerminalVerifier | LeanVmWhirRounds |
|---|---:|---:|---:|---:|
| PUSH | 311,824 (104,483) | 190,950 (63,998) | 320,184 (107,598) | 457,974 (153,713) |
| cmp/bitwise | 235,089 (78,363) | 142,791 (47,597) | 231,798 (77,266) | 363,666 (121,222) |
| DUP | 186,237 (62,079) | 127,521 (42,507) | 201,843 (67,281) | 397,599 (132,533) |
| SWAP | 156,651 (52,217) | 121,176 (40,392) | 179,145 (59,715) | 382,800 (127,600) |
| JUMP | 102,096 (12,762) | 86,072 (10,759) | 154,632 (19,329) | 157,576 (19,697) |
| ADD | 106,932 (35,644) | 55,860 (18,620) | 100,935 (33,645) | 181,155 (60,385) |
| JUMPI | 75,630 (7,563) | 91,660 (9,166) | 122,870 (12,287) | 140,470 (14,047) |
| MLOAD | 31,503 (10,501) | 22,242 (7,414) | 38,643 (12,881) | 80,199 (26,733) |
| MUL | 46,840 (9,368) | 11,460 (2,292) | 31,240 (6,248) | 65,105 (13,021) |
| CALLDATACOPY | 6,023 (47) | 14,364 (98) | 90,351 (70) | 11,734 (246) |
| KECCAK256 | 0 (0) | 3,654 (40) | 810 (6) | 115,104 (2,340) |
| MOD | 40,285 (8,057) | 6,900 (1,380) | 29,425 (5,885) | 36,725 (7,345) |
| MSTORE | 11,397 (2,508) | 26,126 (3,897) | 23,852 (3,461) | 37,267 (10,930) |
| JUMPDEST | 15,584 (15,584) | 15,470 (15,470) | 23,361 (23,361) | 27,792 (27,792) |
| SUB | 19,170 (6,390) | 9,111 (3,037) | 20,751 (6,917) | 20,967 (6,989) |
| MULMOD | 2,760 (345) | 0 (0) | 0 (0) | 34,736 (4,342) |
| POP | 3,400 (1,700) | 4,824 (2,412) | 6,812 (3,406) | 10,678 (5,339) |
| CALLDATALOAD | 1,314 (438) | 2,961 (987) | 747 (249) | 11,799 (3,933) |
| ADDMOD | 0 (0) | 0 (0) | 0 (0) | 15,096 (1,887) |
| MCOPY | 783 (11) | 3,128 (14) | 10,548 (13) | 330 (4) |
| CALL* | 0 (0) | 2,600 (1) | 5,200 (2) | 0 (0) |
| RETURNDATACOPY | 0 (0) | 0 (0) | 2,145 (2) | 0 (0) |
| other-arith | 435 (87) | 400 (80) | 60 (12) | 1,185 (237) |
| CALLDATASIZE | 132 (66) | 200 (100) | 214 (107) | 222 (111) |
| MSTORE8 | 0 (0) | 0 (0) | 0 (0) | 30 (10) |
| other:CALLVALUE | 2 (1) | 2 (1) | 2 (1) | 2 (1) |
| other:GAS | 0 (0) | 2 (1) | 4 (2) | 0 (0) |
| RETURNDATASIZE | 0 (0) | 2 (1) | 4 (2) | 0 (0) |
| other:RETURN | 0 (1) | 0 (1) | 0 (1) | 0 (1) |
| total | 1,354,087 | 939,476 | 1,595,576 | 2,550,211 |

## KECCAK256

total 2,386 hashes, 184,188 bytes, opcode floor (30+6*words) 119,568 gas, measured KECCAK256 op gas 119,568

| size bytes | count |
|---:|---:|
| 65 | 2,189 |
| 129 | 75 |
| 321 | 37 |
| 32 | 25 |
| 92 | 19 |
| 272 | 17 |
| 64 | 10 |
| 96 | 5 |
| 56 | 3 |
| 2271 | 1 |
| 5152 | 1 |
| 156 | 1 |
| 84 | 1 |
| 1316 | 1 |
| 2912 | 1 |

| contract:function | hashes | bytes | floor gas |
|---|---:|---:|---:|
| LeanVmWhirRounds:LeanVmMerkle.sol:_openCanonicalThree | 1,467 | 95,355 | 70,416 |
| LeanVmWhirRounds:LeanVmMerkle.sol:_openCanonicalBatch | 722 | 46,930 | 34,656 |
| LeanVmWhirRounds:LeanVmMerkle.sol:_hashRows | 112 | 21,552 | 8,052 |
| LeanVmExecutionClaims:KeccakChallenger.sol:_flush | 40 | 12,815 | 3,654 |
| LeanVmWhirRounds:KeccakChallenger.sol:_flush | 39 | 4,192 | 1,980 |
| LeanVmGroupedTerminalVerifier:LeanVmGroupedTerminalVerifier.sol:verify | 1 | 2,912 | 576 |
| LeanVmGroupedTerminalVerifier:KeccakChallenger.sol:_flush | 5 | 432 | 234 |

## frames / memory

| contract frame | frame gas (incl. children) | peak memory bytes | expansion gas 3w+w^2/512 |
|---|---:|---:|---:|
| LeanVmConstraints | 1,354,087 | 43,168 | 7,601 |
| LeanVmExecutionClaims | 2,293,563 | 93,856 | 25,600 |
| LeanVmWhirRounds | 2,550,211 | 50,368 | 9,560 |
| LeanVmGroupedTerminalVerifier | 6,439,350 | 202,848 | 97,499 |

calls:
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmExecutionClaims: args 25,956 B, ret 0 B, overhead beyond callee 2,600, callee 2,293,563
- STATICCALL LeanVmExecutionClaims -> LeanVmConstraints: args 13,988 B, ret 32 B, overhead beyond callee 2,600, callee 1,354,087
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmWhirRounds: args 107,108 B, ret 0 B, overhead beyond callee 2,600, callee 2,550,211
copies (count, bytes): {'LeanVmGroupedTerminalVerifier:CALLDATACOPY': [70, 153162], 'LeanVmExecutionClaims:CALLDATACOPY': [98, 46820], 'LeanVmExecutionClaims:MCOPY': [14, 16587], 'LeanVmConstraints:CALLDATACOPY': [47, 22976], 'LeanVmConstraints:MCOPY': [11, 8000], 'LeanVmGroupedTerminalVerifier:RETURNDATACOPY': [2, 22816], 'LeanVmGroupedTerminalVerifier:MCOPY': [13, 24064], 'LeanVmWhirRounds:CALLDATACOPY': [246, 62720], 'LeanVmWhirRounds:MCOPY': [4, 3392]}
returns: [{'a': 'LeanVmConstraints', 'op': 'RETURN', 'len': 32, 'depth': 3}, {'a': 'LeanVmExecutionClaims', 'op': 'RETURN', 'len': 21888, 'depth': 2}, {'a': 'LeanVmWhirRounds', 'op': 'RETURN', 'len': 928, 'depth': 2}, {'a': 'LeanVmGroupedTerminalVerifier', 'op': 'RETURN', 'len': 32, 'depth': 1}]

## self gas by pc-attributed function x class (top 40)

| contract/function | self gas | % | MULMOD | ADDMOD | KECCAK256 | MLOAD | MSTORE | PUSH | DUP | SWAP | POP | JUMP* | CALLDATA* | cmp/bitwise | ADD/SUB/MUL/MOD | mulmod# |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Constraints/LeanVmAirLinear.sol:partialRounds | 600,699 | 9.3 | 0 | 0 | 0 | 4,221 | 2,156 | 135,758 | 98,877 | 84,747 | 232 | 17,098 | 0 | 128,064 | 129,546 | 0 |
| GroupedTerminalVerifier/LeanVmGroupedTerminalVerifier.sol:<file scope> | 534,954 | 8.3 | 0 | 0 | 0 | 24,456 | 21,389 | 64,346 | 56,772 | 48,093 | 782 | 135,732 | 91,038 | 42,933 | 39,342 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:_mulPacked | 473,071 | 7.3 | 0 | 0 | 0 | 0 | 0 | 109,404 | 75,975 | 69,897 | 0 | 9,117 | 0 | 106,365 | 102,313 | 0 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalThree | 291,416 | 4.5 | 0 | 0 | 70,416 | 7,593 | 14,670 | 27,751 | 59,175 | 37,944 | 1,336 | 19,930 | 4,185 | 24,912 | 23,501 | 0 |
| ExecutionClaims/LeanVmExecutionClaims.sol:<file scope> | 288,671 | 4.5 | 0 | 0 | 0 | 14,175 | 21,735 | 41,575 | 38,358 | 32,106 | 1,290 | 73,885 | 13,901 | 25,377 | 25,296 | 0 |
| WhirRounds/LeanVmWhirRounds.sol:<file scope> | 252,296 | 3.9 | 0 | 0 | 0 | 26,418 | 5,170 | 49,014 | 37,125 | 31,959 | 1,460 | 52,207 | 9,232 | 23,019 | 15,283 | 0 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalBatch | 236,164 | 3.7 | 0 | 0 | 34,656 | 6,609 | 8,664 | 30,331 | 47,196 | 25,401 | 246 | 30,405 | 2,064 | 28,542 | 22,041 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_dotBaseRadix80 | 227,100 | 3.5 | 0 | 0 | 0 | 14,400 | 0 | 27,900 | 35,550 | 54,450 | 0 | 20,250 | 0 | 19,350 | 55,200 | 0 |
| WhirRounds/KoalaBearExt5.sol:_mulPacked | 214,820 | 3.3 | 0 | 0 | 0 | 0 | 0 | 49,680 | 34,500 | 31,740 | 0 | 4,140 | 0 | 48,300 | 46,460 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_evaluateFinalRow16 | 205,165 | 3.2 | 14,208 | 15,096 | 0 | 5,328 | 0 | 36,075 | 35,409 | 38,406 | 0 | 9,990 | 1,776 | 36,408 | 12,469 | 1,776 |
| WhirRounds/LeanVmWhirArithmetic.sol:mulForms | 124,722 | 1.9 | 0 | 0 | 0 | 0 | 0 | 26,364 | 14,196 | 24,336 | 0 | 0 | 0 | 30,420 | 29,406 | 0 |
| ExecutionClaims/KoalaBearExt5.sol:_mulPacked | 119,296 | 1.9 | 0 | 0 | 0 | 0 | 0 | 27,648 | 19,200 | 17,664 | 0 | 2,048 | 0 | 26,880 | 25,856 | 0 |
| Constraints/LeanVmConstraints.sol:<file scope> | 117,649 | 1.8 | 0 | 0 | 0 | 2,442 | 6,910 | 21,248 | 14,628 | 11,130 | 140 | 34,853 | 7,337 | 10,008 | 8,384 | 0 |
| GroupedTerminalVerifier/KoalaBearPackedField.sol:eq | 117,171 | 1.8 | 0 | 0 | 0 | 0 | 0 | 30,597 | 16,920 | 15,228 | 0 | 1,128 | 0 | 32,571 | 20,727 | 0 |
| WhirRounds/LeanVmWhirArithmetic.sol:evaluatePair | 113,490 | 1.8 | 9,360 | 0 | 0 | 5,850 | 0 | 16,380 | 17,550 | 11,700 | 0 | 0 | 0 | 26,910 | 25,740 | 1,170 |
| Constraints/LeanVmGroupedLogUp.sol:<file scope> | 109,278 | 1.7 | 0 | 0 | 0 | 10,524 | 30 | 16,074 | 11,835 | 10,476 | 8 | 35,491 | 0 | 14,430 | 10,410 | 0 |
| Constraints/LeanVmAirLinear.sol:fullRoundPair | 106,647 | 1.7 | 0 | 0 | 0 | 6,954 | 1,777 | 25,795 | 17,382 | 5,055 | 36 | 8,118 | 0 | 16,254 | 25,276 | 0 |
| WhirRounds/LeanVmMerkle.sol:_hashRows | 103,617 | 1.6 | 0 | 0 | 8,052 | 27 | 336 | 18,626 | 16,860 | 9,321 | 314 | 18,338 | 4,356 | 17,850 | 9,519 | 0 |
| WhirRounds/LeanVmPolynomial.sol:hornerBaseAllEqual | 98,201 | 1.5 | 5,120 | 0 | 0 | 4,104 | 1,162 | 12,729 | 18,012 | 18,111 | 64 | 14,651 | 0 | 7,014 | 17,234 | 640 |
| ExecutionClaims/LeanVmTranscript.sol:readExtension | 89,666 | 1.4 | 0 | 0 | 0 | 66 | 1,380 | 20,640 | 14,004 | 11,964 | 176 | 11,334 | 1,446 | 23,988 | 4,668 | 0 |
| ExecutionClaims/LeanVmTranscript.sol:observe | 82,372 | 1.3 | 0 | 0 | 0 | 1,542 | 1,536 | 19,930 | 12,282 | 10,746 | 12 | 10,278 | 0 | 22,968 | 3,078 | 0 |
| WhirRounds/LeanVmWhir.sol:powBaseMany | 81,877 | 1.3 | 6,048 | 0 | 0 | 1,326 | 3,419 | 14,016 | 12,192 | 15,942 | 276 | 18,566 | 0 | 6,192 | 3,900 | 756 |
| WhirRounds/-:<generated> | 72,038 | 1.1 | 0 | 0 | 0 | 0 | 0 | 41,196 | 0 | 12 | 2,846 | 0 | 0 | 27,984 | 0 | 0 |
| Constraints/KoalaBearExt5.sol:add | 66,397 | 1.0 | 0 | 0 | 0 | 45 | 0 | 7,629 | 6,033 | 12,786 | 1,766 | 19,102 | 0 | 10,782 | 8,254 | 0 |
| WhirRounds/KoalaBearExt5.sol:add | 63,665 | 1.0 | 0 | 0 | 0 | 9 | 0 | 8,064 | 6,228 | 11,901 | 1,598 | 17,676 | 0 | 10,278 | 7,911 | 0 |
| Constraints/KoalaBearPackedField.sol:eq | 62,548 | 1.0 | 0 | 0 | 0 | 0 | 0 | 16,492 | 9,120 | 8,208 | 0 | 0 | 0 | 17,556 | 11,172 | 0 |
| GroupedTerminalVerifier/LeanVmWhir.sol:groupWeightShared | 58,361 | 0.9 | 0 | 0 | 0 | 5,550 | 753 | 17,201 | 3,702 | 2,016 | 1,012 | 23,765 | 0 | 2,739 | 1,623 | 0 |
| WhirRounds/LeanVmWhirArithmetic.sol:evaluateBaseEq | 56,628 | 0.9 | 0 | 0 | 0 | 0 | 0 | 10,920 | 7,800 | 12,012 | 208 | 17,264 | 0 | 4,134 | 4,290 | 0 |
| WhirRounds/LeanVmMerkle.sol:_sortedUnique | 47,964 | 0.7 | 0 | 0 | 0 | 1,263 | 1,290 | 6,520 | 9,615 | 7,608 | 138 | 13,004 | 0 | 4,101 | 4,425 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:add | 47,236 | 0.7 | 0 | 0 | 0 | 195 | 0 | 5,550 | 4,068 | 9,087 | 1,580 | 13,822 | 0 | 7,326 | 5,608 | 0 |
| ExecutionClaims/LeanVmPackedPolynomial.sol:evaluateBaseHypercube | 45,342 | 0.7 | 0 | 0 | 0 | 2,448 | 168 | 7,076 | 7,212 | 8,742 | 88 | 7,222 | 0 | 5,022 | 7,364 | 0 |
| Constraints/LeanVmAirLinear.sol:_transform | 45,094 | 0.7 | 0 | 0 | 0 | 3,123 | 275 | 9,916 | 6,345 | 4,659 | 38 | 5,961 | 0 | 5,382 | 9,395 | 0 |
| GroupedTerminalVerifier/LeanVmWhirWeight.sol:selector | 43,340 | 0.7 | 0 | 0 | 0 | 450 | 168 | 7,305 | 6,717 | 9,312 | 998 | 13,704 | 0 | 3,591 | 1,095 | 0 |
| ExecutionClaims/KoalaBearExt5.sol:add | 42,042 | 0.7 | 0 | 0 | 0 | 0 | 0 | 4,851 | 3,699 | 8,388 | 876 | 11,535 | 0 | 7,155 | 5,538 | 0 |
| Constraints/-:<generated> | 41,470 | 0.6 | 0 | 0 | 0 | 0 | 0 | 25,443 | 0 | 0 | 586 | 0 | 0 | 15,441 | 0 | 0 |
| GroupedTerminalVerifier/-:<generated> | 37,454 | 0.6 | 0 | 0 | 0 | 0 | 0 | 22,220 | 0 | 0 | 468 | 0 | 0 | 14,766 | 0 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:fold16 | 36,343 | 0.6 | 0 | 0 | 0 | 0 | 0 | 10,712 | 3,705 | 6,288 | 0 | 11,033 | 900 | 2,805 | 900 | 0 |
| WhirRounds/KoalaBearPackedField.sol:eq | 34,650 | 0.5 | 0 | 0 | 0 | 0 | 0 | 8,862 | 5,040 | 4,536 | 0 | 336 | 0 | 9,702 | 6,174 | 0 |
| WhirRounds/LeanVmTranscript.sol:readExtension | 33,375 | 0.5 | 0 | 0 | 0 | 81 | 408 | 7,402 | 5,613 | 4,395 | 216 | 5,330 | 486 | 7,575 | 1,869 | 0 |
| Constraints/KoalaBearExt5.sol:sub | 32,242 | 0.5 | 0 | 0 | 0 | 0 | 0 | 6,450 | 3,024 | 2,175 | 0 | 8,852 | 0 | 5,589 | 6,152 | 0 |
