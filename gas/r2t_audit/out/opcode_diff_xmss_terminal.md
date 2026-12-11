gasUsed 8,063,137 -> 7,872,024 (-191,113)
| op | count orig | count cand | d count | d gas |
|---|---:|---:|---:|---:|
| PUSH1 | 186,991 | 179,962 | -7,029 | -21,087 |
| JUMP | 46,534 | 44,052 | -2,482 | -19,856 |
| JUMPI | 33,510 | 31,692 | -1,818 | -18,180 |
| PUSH2 | 109,690 | 103,861 | -5,829 | -17,487 |
| AND | 85,843 | 82,033 | -3,810 | -11,430 |
| SWAP1 | 85,571 | 81,953 | -3,618 | -10,854 |
| ADD | 157,032 | 154,118 | -2,914 | -8,742 |
| CALLDATACOPY | 517 | 464 | -53 | -7,816 |
| MLOAD | 61,018 | 58,457 | -2,561 | -7,676 |
| SHL | 57,087 | 54,693 | -2,394 | -7,182 |
| DUP2 | 45,913 | 43,532 | -2,381 | -7,143 |
| LT | 19,419 | 17,052 | -2,367 | -7,101 |
| PUSH4 | 29,231 | 27,264 | -1,967 | -5,901 |
| DUP4 | 34,569 | 32,876 | -1,693 | -5,079 |
| SWAP2 | 62,066 | 60,376 | -1,690 | -5,070 |
| OR | 38,466 | 36,917 | -1,549 | -4,647 |
| JUMPDEST | 66,403 | 62,513 | -3,890 | -3,890 |
| DUP3 | 45,804 | 44,627 | -1,177 | -3,531 |
| SWAP3 | 33,543 | 32,407 | -1,136 | -3,408 |
| PUSH17 | 5,214 | 4,089 | -1,125 | -3,375 |
| SWAP7 | 12,019 | 10,963 | -1,056 | -3,168 |
| ISZERO | 16,114 | 15,180 | -934 | -2,802 |
| DUP6 | 21,139 | 20,211 | -928 | -2,784 |
| SHR | 73,093 | 72,223 | -870 | -2,610 |
| DUP9 | 15,780 | 15,099 | -681 | -2,043 |
| PUSH3 | 687 | 145 | -542 | -1,626 |
| DUP13 | 7,842 | 7,305 | -537 | -1,611 |
| NOT | 10,135 | 9,599 | -536 | -1,608 |
| SWAP8 | 6,574 | 6,082 | -492 | -1,476 |
| SWAP9 | 8,146 | 7,741 | -405 | -1,215 |
| PUSH32 | 5,764 | 5,364 | -400 | -1,200 |
| DUP1 | 22,013 | 21,616 | -397 | -1,191 |
| DUP5 | 25,663 | 25,282 | -381 | -1,143 |
| SWAP6 | 15,158 | 14,809 | -349 | -1,047 |
| DUP11 | 14,242 | 13,925 | -317 | -951 |
| MCOPY | 87 | 85 | -2 | -869 |
| PUSH8 | 27,691 | 27,534 | -157 | -471 |
| SWAP10 | 5,730 | 5,675 | -55 | -165 |
| CALLDATASIZE | 380 | 327 | -53 | -106 |
| EQ | 4,922 | 4,917 | -5 | -15 |
| SWAP15 | 631 | 632 | +1 | +3 |
| SWAP14 | 67 | 68 | +1 | +3 |
| SWAP13 | 291 | 292 | +1 | +3 |
| SWAP12 | 275 | 278 | +3 | +9 |
| CALLDATALOAD | 5,837 | 5,847 | +10 | +30 |
| DUP15 | 666 | 694 | +28 | +84 |
| DUP14 | 3,379 | 3,407 | +28 | +84 |
| PUSH0 | 6,415 | 6,494 | +79 | +158 |
| SWAP16 | 1,692 | 1,755 | +63 | +189 |
| PUSH31 | 2,983 | 3,051 | +68 | +204 |
| PUSH29 | 1,081 | 1,149 | +68 | +204 |
| PUSH28 | 1,869 | 1,954 | +85 | +255 |
| SUB | 23,780 | 23,867 | +87 | +261 |
| PUSH19 | 570 | 673 | +103 | +309 |
| PUSH30 | 605 | 741 | +136 | +408 |
| PUSH24 | 948 | 1,118 | +170 | +510 |
| PUSH20 | 12,917 | 13,156 | +239 | +717 |
| GT | 6,937 | 7,230 | +293 | +879 |
| DUP12 | 10,371 | 10,713 | +342 | +1,026 |
| SWAP4 | 29,544 | 29,960 | +416 | +1,248 |
| DUP8 | 16,281 | 16,783 | +502 | +1,506 |
| MSTORE | 21,798 | 20,632 | -1,166 | +1,723 |
| SWAP5 | 22,913 | 23,514 | +601 | +1,803 |
| DUP7 | 23,482 | 24,255 | +773 | +2,319 |
| DUP10 | 14,164 | 15,000 | +836 | +2,508 |
| total | | | | -191,113 |
KECCAK256 histogram identical: True count 2900 2900 bytes 221771 221771
unchanged counts: {'MULMOD': True, 'ADDMOD': True, 'MUL': True, 'MOD': True, 'KECCAK256': True, 'CALLDATALOAD': False, 'CALLDATACOPY': False, 'STATICCALL': True, 'RETURNDATACOPY': True, 'MCOPY': False, 'DIV': True, 'RETURN': True}
copies identical: False  returns identical: True  call arg/ret sizes identical: True
per-function gas delta (top 25):
     -82,302  LeanVmTranscript.sol:observe
     -39,247  LeanVmTranscript.sol:sample
     -36,366  LeanVmExecutionClaims.sol:<file scope>
     -22,071  KeccakChallenger.sol:_sampleUint32
     -22,060  KeccakChallenger.sol:sampleBase
     -20,564  LeanVmWhirRounds.sol:<file scope>
     -13,694  -:<generated>
     -10,075  KeccakChallenger.sol:_flush
      -7,522  KeccakChallenger.sol:_appendBytesCalldata
      -7,114  KeccakChallenger.sol:_appendBaseLE
      -6,821  KeccakChallenger.sol:_ensureCapacity
      -6,717  LeanVmTranscript.sol:readExtension
      -4,925  KoalaBearExt5.sol:<file scope>
      -4,235  LeanVmGroupedTerminalVerifier.sol:<file scope>
      -3,226  LeanVmTranscript.sol:duplex
      -2,024  KeccakChallenger.sol:sampleBitsUnchecked
      -1,773  LeanVmTranscript.sol:observeDigest
      -1,068  LeanVmTranscript.sol:initialize
        -969  LeanVmTranscript.sol:checkPow
        -927  LeanVmPolynomial.sol:sumcheck
        -843  KeccakChallenger.sol:<file scope>
        -842  LeanVmTranscript.sol:sampleMany
        -829  KeccakChallenger.sol:_appendBytes
        -789  LeanVmUnchecked.sol:put
        -624  KeccakChallenger.sol:observeBase
