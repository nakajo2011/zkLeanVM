gasUsed 7,119,261 -> 6,928,338 (-190,923)
| op | count orig | count cand | d count | d gas |
|---|---:|---:|---:|---:|
| PUSH1 | 171,896 | 164,873 | -7,023 | -21,069 |
| JUMP | 42,250 | 39,785 | -2,465 | -19,720 |
| JUMPI | 30,560 | 28,741 | -1,819 | -18,190 |
| PUSH2 | 97,188 | 91,374 | -5,814 | -17,442 |
| AND | 77,703 | 73,908 | -3,795 | -11,385 |
| SWAP1 | 74,124 | 70,560 | -3,564 | -10,692 |
| ADD | 140,102 | 137,186 | -2,916 | -8,748 |
| CALLDATACOPY | 470 | 417 | -53 | -7,852 |
| MLOAD | 52,632 | 50,067 | -2,565 | -7,688 |
| DUP2 | 42,623 | 40,207 | -2,416 | -7,248 |
| SHL | 52,383 | 49,989 | -2,394 | -7,182 |
| LT | 18,211 | 15,843 | -2,368 | -7,104 |
| PUSH4 | 25,893 | 23,941 | -1,952 | -5,856 |
| SWAP2 | 55,764 | 54,057 | -1,707 | -5,121 |
| DUP4 | 31,177 | 29,548 | -1,629 | -4,887 |
| OR | 33,996 | 32,447 | -1,549 | -4,647 |
| JUMPDEST | 60,229 | 56,356 | -3,873 | -3,873 |
| DUP3 | 41,853 | 40,689 | -1,164 | -3,492 |
| PUSH17 | 5,020 | 3,895 | -1,125 | -3,375 |
| SWAP3 | 28,480 | 27,356 | -1,124 | -3,372 |
| SWAP7 | 10,725 | 9,651 | -1,074 | -3,222 |
| ISZERO | 14,623 | 13,685 | -938 | -2,814 |
| DUP6 | 19,235 | 18,305 | -930 | -2,790 |
| SHR | 67,048 | 66,177 | -871 | -2,613 |
| DUP9 | 13,516 | 12,823 | -693 | -2,079 |
| PUSH3 | 670 | 128 | -542 | -1,626 |
| NOT | 8,984 | 8,446 | -538 | -1,614 |
| DUP13 | 6,738 | 6,201 | -537 | -1,611 |
| SWAP8 | 6,091 | 5,600 | -491 | -1,473 |
| DUP5 | 22,622 | 22,196 | -426 | -1,278 |
| SWAP9 | 7,548 | 7,140 | -408 | -1,224 |
| PUSH32 | 5,128 | 4,728 | -400 | -1,200 |
| DUP1 | 19,893 | 19,495 | -398 | -1,194 |
| SWAP6 | 13,178 | 12,832 | -346 | -1,038 |
| DUP11 | 12,858 | 12,541 | -317 | -951 |
| MCOPY | 87 | 85 | -2 | -868 |
| PUSH8 | 25,496 | 25,339 | -157 | -471 |
| SWAP10 | 4,936 | 4,881 | -55 | -165 |
| CALLDATASIZE | 384 | 331 | -53 | -106 |
| POP | 9,609 | 9,586 | -23 | -46 |
| EQ | 4,342 | 4,337 | -5 | -15 |
| SWAP15 | 481 | 482 | +1 | +3 |
| SWAP13 | 189 | 190 | +1 | +3 |
| SWAP14 | 67 | 68 | +1 | +3 |
| SWAP12 | 173 | 176 | +3 | +9 |
| CALLDATALOAD | 4,915 | 4,925 | +10 | +30 |
| DUP14 | 2,635 | 2,663 | +28 | +84 |
| DUP15 | 499 | 527 | +28 | +84 |
| PUSH0 | 5,886 | 5,964 | +78 | +156 |
| SWAP16 | 1,694 | 1,757 | +63 | +189 |
| PUSH31 | 2,735 | 2,803 | +68 | +204 |
| PUSH29 | 1,081 | 1,149 | +68 | +204 |
| PUSH28 | 1,700 | 1,785 | +85 | +255 |
| SUB | 22,388 | 22,476 | +88 | +264 |
| PUSH19 | 554 | 657 | +103 | +309 |
| PUSH30 | 605 | 741 | +136 | +408 |
| PUSH24 | 842 | 1,012 | +170 | +510 |
| PUSH20 | 12,410 | 12,649 | +239 | +717 |
| GT | 5,879 | 6,172 | +293 | +879 |
| DUP12 | 8,532 | 8,874 | +342 | +1,026 |
| SWAP4 | 23,298 | 23,707 | +409 | +1,227 |
| DUP8 | 13,944 | 14,459 | +515 | +1,545 |
| SWAP5 | 20,574 | 21,163 | +589 | +1,767 |
| MSTORE | 19,823 | 18,661 | -1,162 | +1,769 |
| DUP7 | 20,259 | 21,019 | +760 | +2,280 |
| DUP10 | 11,851 | 12,682 | +831 | +2,493 |
| total | | | | -190,923 |
KECCAK256 histogram identical: True count 2386 2386 bytes 184188 184188
unchanged counts: {'MULMOD': True, 'ADDMOD': True, 'MUL': True, 'MOD': True, 'KECCAK256': True, 'CALLDATALOAD': False, 'CALLDATACOPY': False, 'STATICCALL': True, 'RETURNDATACOPY': True, 'MCOPY': False, 'DIV': True, 'RETURN': True}
copies identical: False  returns identical: True  call arg/ret sizes identical: True
per-function gas delta (top 25):
     -82,302  LeanVmTranscript.sol:observe
     -39,247  LeanVmTranscript.sol:sample
     -36,401  LeanVmExecutionClaims.sol:<file scope>
     -22,040  KeccakChallenger.sol:sampleBase
     -21,788  KeccakChallenger.sol:_sampleUint32
     -20,492  LeanVmWhirRounds.sol:<file scope>
     -13,597  -:<generated>
      -9,615  KeccakChallenger.sol:_flush
      -7,846  KeccakChallenger.sol:_appendBytesCalldata
      -7,114  KeccakChallenger.sol:_appendBaseLE
      -6,949  KeccakChallenger.sol:_ensureCapacity
      -6,665  LeanVmTranscript.sol:readExtension
      -4,943  KoalaBearExt5.sol:<file scope>
      -4,235  LeanVmGroupedTerminalVerifier.sol:<file scope>
      -3,226  LeanVmTranscript.sol:duplex
      -1,773  LeanVmTranscript.sol:observeDigest
      -1,633  KeccakChallenger.sol:sampleBitsUnchecked
      -1,068  LeanVmTranscript.sol:initialize
      -1,037  LeanVmTranscript.sol:checkPow
        -927  LeanVmPolynomial.sol:sumcheck
        -846  KeccakChallenger.sol:<file scope>
        -842  LeanVmTranscript.sol:sampleMany
        -829  KeccakChallenger.sol:_appendBytes
        -789  LeanVmUnchecked.sol:put
        -696  LeanVmTranscript.sol:readBase
