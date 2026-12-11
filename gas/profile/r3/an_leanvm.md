## opcode classes (execution gas 5,052,160)

| class | count | gas | % | static part | dynamic part (mem exp / words) |
|---|---:|---:|---:|---:|---:|
| PUSH | 345,742 | 1,030,905 | 20.41 | 1,037,226 | -6,321 |
| cmp/bitwise | 254,260 | 762,780 | 15.10 | None |  |
| DUP | 246,844 | 740,532 | 14.66 | 740,532 | 0 |
| SWAP | 217,083 | 651,249 | 12.89 | 651,249 | 0 |
| ADD | 126,343 | 379,029 | 7.50 | 379,029 | 0 |
| JUMP | 35,850 | 286,800 | 5.68 | 286,800 | 0 |
| JUMPI | 28,374 | 283,740 | 5.62 | 283,740 | 0 |
| MLOAD | 47,186 | 141,565 | 2.80 | 141,558 | 7 |
| MUL | 27,934 | 139,670 | 2.76 | 139,670 | 0 |
| KECCAK256 | 2,386 | 119,568 | 2.37 | 71,580 | 47,988 |
| CALLDATACOPY | 2,488 | 118,212 | 2.34 | 7,464 | 110,748 |
| MOD | 21,997 | 109,985 | 2.18 | 109,985 | 0 |
| MSTORE | 16,567 | 66,724 | 1.32 | 49,701 | 17,023 |
| SUB | 20,927 | 62,781 | 1.24 | 62,781 | 0 |
| JUMPDEST | 53,405 | 53,405 | 1.06 | 53,405 | 0 |
| MULMOD | 4,687 | 37,496 | 0.74 | 37,496 | 0 |
| POP | 9,616 | 19,232 | 0.38 | 19,232 | 0 |
| ADDMOD | 1,887 | 15,096 | 0.30 | 15,096 | 0 |
| MCOPY | 85 | 13,159 | 0.26 | 255 | 12,904 |
| CALLDATALOAD | 2,837 | 8,511 | 0.17 | 8,511 | 0 |
| CALL* | 3 | 7,800 | 0.15 | None |  |
| other-arith | 361 | 1,805 | 0.04 | None |  |
| RETURNDATACOPY | 2 | 1,380 | 0.03 | 6 | 1,374 |
| CALLDATASIZE | 319 | 638 | 0.01 | None |  |
| MSTORE8 | 6 | 74 | 0.00 | 18 | 56 |
| RETURNDATASIZE | 5 | 10 | 0.00 | None |  |
| other:CALLVALUE | 4 | 8 | 0.00 | None |  |
| other:GAS | 3 | 6 | 0.00 | None |  |
| other:RETURN | 4 | 0 | 0.00 | None |  |

spill (MLOAD/MSTORE at fixed addr 0x80..0x4000 right after PUSH1/2): 15,810 ops, 47,598 gas (+PUSH ~3 each)

## per contract class gas

| class | LeanVmConstraints | LeanVmExecutionClaims | LeanVmGroupedTerminalVerifier | LeanVmWhirRounds |
|---|---:|---:|---:|---:|
| PUSH | 268,847 (89,947) | 131,479 (44,130) | 245,408 (82,186) | 385,171 (129,479) |
| cmp/bitwise | 200,577 (66,859) | 98,670 (32,890) | 173,808 (57,936) | 289,725 (96,575) |
| DUP | 167,130 (55,710) | 92,985 (30,995) | 144,582 (48,194) | 335,835 (111,945) |
| SWAP | 137,568 (45,856) | 80,721 (26,907) | 138,744 (46,248) | 294,216 (98,072) |
| ADD | 100,743 (33,581) | 48,051 (16,017) | 84,999 (28,333) | 145,236 (48,412) |
| JUMP | 70,680 (8,835) | 44,592 (5,574) | 69,304 (8,663) | 102,224 (12,778) |
| JUMPI | 54,870 (5,487) | 48,600 (4,860) | 58,650 (5,865) | 121,620 (12,162) |
| MLOAD | 32,898 (10,966) | 15,019 (5,004) | 26,361 (8,787) | 67,287 (22,429) |
| MUL | 46,730 (9,346) | 10,845 (2,169) | 30,700 (6,140) | 51,395 (10,279) |
| KECCAK256 | 0 (0) | 3,654 (40) | 810 (6) | 115,104 (2,340) |
| CALLDATACOPY | 9,415 (52) | 12,216 (77) | 77,253 (69) | 19,328 (2,290) |
| MOD | 40,285 (8,057) | 6,900 (1,380) | 29,425 (5,885) | 33,375 (6,675) |
| MSTORE | 9,034 (2,246) | 16,483 (2,543) | 11,238 (3,192) | 29,969 (8,586) |
| SUB | 19,179 (6,393) | 8,235 (2,745) | 19,926 (6,642) | 15,441 (5,147) |
| JUMPDEST | 11,255 (11,255) | 8,577 (8,577) | 11,835 (11,835) | 21,738 (21,738) |
| MULMOD | 2,760 (345) | 0 (0) | 0 (0) | 34,736 (4,342) |
| POP | 1,464 (732) | 4,164 (2,082) | 4,058 (2,029) | 9,546 (4,773) |
| ADDMOD | 0 (0) | 0 (0) | 0 (0) | 15,096 (1,887) |
| MCOPY | 783 (11) | 11,072 (54) | 968 (15) | 336 (5) |
| CALLDATALOAD | 15 (5) | 2,424 (808) | 504 (168) | 5,568 (1,856) |
| CALL* | 0 (0) | 2,600 (1) | 5,200 (2) | 0 (0) |
| other-arith | 335 (67) | 410 (82) | 50 (10) | 1,010 (202) |
| RETURNDATACOPY | 0 (0) | 0 (0) | 1,380 (2) | 0 (0) |
| CALLDATASIZE | 116 (58) | 186 (93) | 192 (96) | 144 (72) |
| MSTORE8 | 0 (0) | 0 (0) | 0 (0) | 74 (6) |
| RETURNDATASIZE | 0 (0) | 2 (1) | 8 (4) | 0 (0) |
| other:CALLVALUE | 2 (1) | 2 (1) | 2 (1) | 2 (1) |
| other:GAS | 0 (0) | 2 (1) | 4 (2) | 0 (0) |
| other:RETURN | 0 (1) | 0 (1) | 0 (1) | 0 (1) |
| total | 1,174,686 | 647,889 | 1,135,409 | 2,094,176 |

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
| LeanVmExecutionClaims:KeccakChallenger.sol:sampleExt5Packed | 40 | 12,815 | 3,654 |
| LeanVmWhirRounds:KeccakChallenger.sol:sampleExt5Packed | 25 | 2,132 | 1,164 |
| LeanVmWhirRounds:KeccakChallenger.sol:_flush | 14 | 2,060 | 816 |
| LeanVmGroupedTerminalVerifier:LeanVmGroupedTerminalVerifier.sol:verify | 1 | 2,912 | 576 |
| LeanVmGroupedTerminalVerifier:KeccakChallenger.sol:sampleExt5Packed | 4 | 276 | 174 |
| LeanVmGroupedTerminalVerifier:KeccakChallenger.sol:_flush | 1 | 156 | 60 |

## frames / memory

| contract frame | frame gas (incl. children) | peak memory bytes | expansion gas 3w+w^2/512 |
|---|---:|---:|---:|
| LeanVmConstraints | 1,174,686 | 44,832 | 8,036 |
| LeanVmExecutionClaims | 1,822,575 | 91,168 | 24,400 |
| LeanVmWhirRounds | 2,094,176 | 38,144 | 6,351 |
| LeanVmGroupedTerminalVerifier | 5,052,160 | 150,976 | 57,629 |

calls:
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmExecutionClaims: args 101,956 B, ret 0 B, overhead beyond callee 2,600, callee 1,822,575
- STATICCALL LeanVmExecutionClaims -> LeanVmConstraints: args 13,988 B, ret 32 B, overhead beyond callee 2,600, callee 1,174,686
- STATICCALL LeanVmGroupedTerminalVerifier -> LeanVmWhirRounds: args 99,172 B, ret 0 B, overhead beyond callee 2,600, callee 2,094,176
copies (count, bytes): {'LeanVmGroupedTerminalVerifier:CALLDATACOPY': [69, 226602], 'LeanVmExecutionClaims:CALLDATACOPY': [77, 45604], 'LeanVmExecutionClaims:MCOPY': [54, 32403], 'LeanVmConstraints:CALLDATACOPY': [52, 37536], 'LeanVmConstraints:MCOPY': [11, 8000], 'LeanVmGroupedTerminalVerifier:RETURNDATACOPY': [2, 14656], 'LeanVmGroupedTerminalVerifier:MCOPY': [15, 8032], 'LeanVmWhirRounds:CALLDATACOPY': [2290, 106138], 'LeanVmWhirRounds:MCOPY': [5, 3424]}
returns: [{'a': 'LeanVmConstraints', 'op': 'RETURN', 'len': 32, 'depth': 3}, {'a': 'LeanVmExecutionClaims', 'op': 'RETURN', 'len': 13728, 'depth': 2}, {'a': 'LeanVmWhirRounds', 'op': 'RETURN', 'len': 928, 'depth': 2}, {'a': 'LeanVmGroupedTerminalVerifier', 'op': 'RETURN', 'len': 32, 'depth': 1}]

## self gas by pc-attributed function x class (top 40)

| contract/function | self gas | % | MULMOD | ADDMOD | KECCAK256 | MLOAD | MSTORE | PUSH | DUP | SWAP | POP | JUMP* | CALLDATA* | cmp/bitwise | ADD/SUB/MUL/MOD | mulmod# |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Constraints/KoalaBearExt5.sol:_mulPacked | 335,147 | 6.6 | 0 | 0 | 0 | 0 | 0 | 76,335 | 54,525 | 50,163 | 0 | 6,543 | 0 | 74,154 | 73,427 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:_mulPacked | 275,217 | 5.4 | 0 | 0 | 0 | 0 | 0 | 62,685 | 44,775 | 41,193 | 0 | 5,373 | 0 | 60,894 | 60,297 | 0 |
| WhirRounds/LeanVmWhirArithmetic.sol:evaluateBaseEq | 274,950 | 5.4 | 9,360 | 0 | 0 | 5,850 | 0 | 42,458 | 44,148 | 40,716 | 780 | 10,790 | 0 | 62,634 | 58,214 | 1,170 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalThree | 241,690 | 4.8 | 0 | 0 | 70,416 | 6,978 | 10,494 | 28,971 | 45,855 | 17,385 | 586 | 21,739 | 8,370 | 13,731 | 17,165 | 0 |
| Constraints/LeanVmAirLinear.sol:partialRounds | 230,034 | 4.6 | 0 | 0 | 0 | 4,221 | 2,160 | 44,446 | 43,686 | 28,329 | 212 | 9,223 | 0 | 42,822 | 54,935 | 0 |
| GroupedTerminalVerifier/KoalaBearExt5.sol:mulAdd | 212,280 | 4.2 | 0 | 0 | 0 | 0 | 0 | 53,304 | 28,464 | 34,344 | 0 | 3,704 | 0 | 46,944 | 45,520 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_evaluateFinalRow16 | 205,609 | 4.1 | 14,208 | 15,096 | 0 | 5,328 | 0 | 36,075 | 35,409 | 38,517 | 0 | 10,323 | 1,776 | 36,408 | 12,469 | 1,776 |
| WhirRounds/LeanVmMerkle.sol:_openCanonicalBatch | 200,213 | 4.0 | 0 | 0 | 34,656 | 5,583 | 6,627 | 29,285 | 34,812 | 23,175 | 1,756 | 32,252 | 4,128 | 15,597 | 12,342 | 0 |
| GroupedTerminalVerifier/LeanVmGroupedTerminalVerifier.sol:<file scope> | 192,383 | 3.8 | 0 | 0 | 0 | 7,539 | 6,653 | 29,059 | 25,221 | 15,900 | 932 | 40,204 | 36,114 | 13,833 | 16,487 | 0 |
| WhirRounds/LeanVmWhirRounds.sol:<file scope> | 185,905 | 3.7 | 0 | 0 | 0 | 21,384 | 3,528 | 42,620 | 32,124 | 21,525 | 1,512 | 34,283 | 3,985 | 13,980 | 9,808 | 0 |
| WhirRounds/LeanVmWhirFolding.sol:_fold | 137,850 | 2.7 | 0 | 0 | 0 | 9,000 | 0 | 23,250 | 24,075 | 22,275 | 450 | 6,825 | 900 | 14,850 | 36,225 | 0 |
| WhirRounds/KoalaBearExt5.sol:mulAdd | 125,660 | 2.5 | 0 | 0 | 0 | 0 | 0 | 31,476 | 16,836 | 20,496 | 0 | 2,196 | 0 | 27,816 | 26,840 | 0 |
| ExecutionClaims/LeanVmExecutionClaims.sol:<file scope> | 106,657 | 2.1 | 0 | 0 | 0 | 4,023 | 5,353 | 18,209 | 13,320 | 8,073 | 848 | 24,803 | 11,159 | 10,263 | 10,008 | 0 |
| ExecutionClaims/KoalaBearExt5.sol:mulAdd | 105,837 | 2.1 | 0 | 0 | 0 | 0 | 0 | 26,703 | 14,283 | 16,827 | 0 | 1,656 | 0 | 23,598 | 22,770 | 0 |
| Constraints/LeanVmAirLinear.sol:fullRoundPair | 101,815 | 2.0 | 0 | 0 | 0 | 6,954 | 1,793 | 23,431 | 16,230 | 5,055 | 36 | 6,786 | 0 | 16,254 | 25,276 | 0 |
| WhirRounds/LeanVmPolynomial.sol:hornerBaseAllEqual | 97,509 | 1.9 | 5,120 | 0 | 0 | 4,104 | 470 | 12,729 | 18,012 | 18,111 | 64 | 14,651 | 0 | 7,014 | 17,234 | 640 |
| GroupedTerminalVerifier/KoalaBearPackedField.sol:eq | 88,125 | 1.7 | 0 | 0 | 0 | 0 | 0 | 24,111 | 11,421 | 12,690 | 0 | 1,128 | 0 | 19,881 | 18,894 | 0 |
| ExecutionClaims/LeanVmTranscript.sol:readExtension | 85,196 | 1.7 | 0 | 0 | 0 | 132 | 6,164 | 19,380 | 11,904 | 12,042 | 632 | 10,738 | 1,446 | 17,970 | 4,788 | 0 |
| WhirRounds/LeanVmWhir.sol:powBaseMany | 81,321 | 1.6 | 6,048 | 0 | 0 | 1,326 | 2,863 | 14,016 | 12,192 | 15,942 | 276 | 18,566 | 0 | 6,192 | 3,900 | 756 |
| WhirRounds/KoalaBearExt5.sol:_mulPacked | 72,377 | 1.4 | 0 | 0 | 0 | 0 | 0 | 16,485 | 11,775 | 10,833 | 0 | 1,413 | 0 | 16,014 | 15,857 | 0 |
| Constraints/LeanVmConstraints.sol:<file scope> | 71,441 | 1.4 | 0 | 0 | 0 | 6,084 | 2,117 | 18,752 | 8,598 | 6,792 | 90 | 11,513 | 6,314 | 6,222 | 4,506 | 0 |
| Constraints/LeanVmGroupedLogUp.sol:<file scope> | 60,882 | 1.2 | 0 | 0 | 0 | 6,501 | 30 | 9,225 | 6,585 | 5,208 | 38 | 19,573 | 0 | 7,167 | 6,555 | 0 |
| Constraints/KoalaBearExt5Shared.sol:add | 60,813 | 1.2 | 0 | 0 | 0 | 45 | 0 | 10,827 | 4,038 | 9,003 | 350 | 19,113 | 0 | 9,183 | 8,254 | 0 |
| WhirRounds/LeanVmMerkle.sol:_hashRows | 57,201 | 1.1 | 0 | 0 | 8,052 | 27 | 336 | 8,376 | 8,427 | 8,853 | 108 | 5,986 | 4,581 | 7,533 | 4,848 | 0 |
| WhirRounds/-:<generated> | 50,967 | 1.0 | 0 | 0 | 0 | 0 | 0 | 29,776 | 0 | 0 | 944 | 0 | 0 | 20,247 | 0 | 0 |
| WhirRounds/LeanVmMerkle.sol:_sortedUnique | 49,781 | 1.0 | 0 | 0 | 0 | 1,290 | 2,429 | 6,205 | 9,645 | 9,042 | 222 | 12,836 | 0 | 4,782 | 3,330 | 0 |
| GroupedTerminalVerifier/LeanVmWhir.sol:groupWeightShared | 48,319 | 1.0 | 0 | 0 | 0 | 6,723 | 2,406 | 16,439 | 1,266 | 636 | 594 | 16,937 | 0 | 2,901 | 417 | 0 |
| GroupedTerminalVerifier/LeanVmGroupedTerminalVerifier.sol:claimProof | 47,555 | 0.9 | 0 | 0 | 0 | 153 | 118 | 427 | 411 | 75 | 8 | 486 | 41,583 | 87 | 309 | 0 |
| Constraints/LeanVmAirLinear.sol:_transform | 44,665 | 0.9 | 0 | 0 | 0 | 3,123 | 278 | 9,868 | 6,297 | 4,323 | 38 | 5,961 | 0 | 5,382 | 9,395 | 0 |
| ExecutionClaims/LeanVmPackedPolynomial.sol:evaluateBaseHypercube | 44,480 | 0.9 | 0 | 0 | 0 | 2,448 | 168 | 6,652 | 7,038 | 8,862 | 92 | 6,900 | 0 | 4,956 | 7,364 | 0 |
| Constraints/KoalaBearPackedField.sol:eq | 44,384 | 0.9 | 0 | 0 | 0 | 0 | 0 | 11,856 | 5,472 | 6,156 | 0 | 0 | 0 | 10,716 | 10,184 | 0 |
| ExecutionClaims/KeccakChallenger.sol:sampleExt5Packed | 42,821 | 0.8 | 0 | 0 | 3,654 | 672 | 516 | 7,978 | 6,351 | 5,439 | 1,098 | 9,571 | 0 | 5,613 | 1,929 | 0 |
| GroupedTerminalVerifier/LeanVmWhirWeight.sol:selector | 33,485 | 0.7 | 0 | 0 | 0 | 450 | 168 | 4,749 | 4,665 | 7,125 | 998 | 10,644 | 0 | 3,591 | 1,095 | 0 |
| GroupedTerminalVerifier/LeanVmUnchecked.sol:at | 33,282 | 0.7 | 0 | 0 | 0 | 4,734 | 0 | 9,246 | 5,220 | 4,542 | 0 | 0 | 0 | 3,159 | 6,381 | 0 |
| WhirRounds/LeanVmTranscript.sol:readExtension | 30,476 | 0.6 | 0 | 0 | 0 | 162 | 651 | 6,589 | 4,806 | 4,554 | 326 | 5,006 | 486 | 5,943 | 1,953 | 0 |
| ExecutionClaims/KeccakChallenger.sol:observeBaseArray | 30,245 | 0.6 | 0 | 0 | 0 | 1,546 | 631 | 5,299 | 6,048 | 4,557 | 20 | 2,076 | 0 | 8,301 | 1,767 | 0 |
| Constraints/KoalaBearExt5Shared.sol:sub | 29,611 | 0.6 | 0 | 0 | 0 | 0 | 0 | 4,764 | 2,028 | 3,987 | 0 | 8,852 | 0 | 4,722 | 5,258 | 0 |
| Constraints/-:<generated> | 27,697 | 0.5 | 0 | 0 | 0 | 0 | 0 | 17,234 | 0 | 0 | 38 | 0 | 0 | 10,425 | 0 | 0 |
| GroupedTerminalVerifier/LeanVmPolynomial.sol:hornerFrom | 26,319 | 0.5 | 0 | 0 | 0 | 786 | 0 | 3,465 | 3,459 | 8,187 | 152 | 8,317 | 0 | 171 | 1,782 | 0 |
| WhirRounds/KoalaBearPackedField.sol:eq | 26,250 | 0.5 | 0 | 0 | 0 | 0 | 0 | 7,182 | 3,402 | 3,780 | 0 | 336 | 0 | 5,922 | 5,628 | 0 |
