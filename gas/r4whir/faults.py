"""Fault injection for the round-4 WHIR-side change. usage: faults.py <verifier_dir> <id> | list
Applies fault <id> to <verifier_dir>/src (the replacement must match exactly once)."""
import sys
from pathlib import Path

W = 'src/leanvm/LeanVmWhir.sol'
A = 'src/leanvm/LeanVmWhirArithmetic.sol'
P = 'src/leanvm/LeanVmPolynomial.sol'
WT = 'src/leanvm/LeanVmWhirWeight.sol'
E = 'src/leanvm/LeanVmExecutionClaims.sol'
F = {
    'eqStart': ('evaluateBaseEqFrom starts one pair late', A,
                'start := add(add(cache, 32), mul(pairs, 160))', 'start := add(add(cache, 64), mul(pairs, 160))'),
    'eqOdd': ('odd coordinate read one word early', A, 'r := mload(end)', 'r := mload(sub(end, 32))'),
    'eqPeel': ('peeled first pair uses x^2 for its x^3 term', A,
               '                    let x3 := mulmod(x2, current, M)\n', '                    let x3 := x2\n'),
    'parity': ('cache reused across an odd distance', W,
               '&& (eqCache.length == 0 || (skipped - cacheSkipped) & 1 != 0)', '&& eqCache.length == 0'),
    'pairOff': ('pair offset = distance / 4', W, '(skipped - cacheSkipped) >> 1', '(skipped - cacheSkipped) >> 2'),
    'concatEq': ('hoisted copy check rejects an exact fit', W,
                 'U.inBounds(written + row.length <= length);', 'U.inBounds(written + row.length < length);'),
    'concatOver': ('hoisted copy check lets one element past the end', W,
                   'U.inBounds(written + row.length <= length);', 'U.inBounds(written + row.length <= length + 1);'),
    'padZero': ('unrolled Horner: padding not zeroed', P, '                mstore(end, 0)\n', ''),
    'padMask': ('unrolled Horner: pads to a multiple of 4 only', P,
                'and(shl(6, 7), sub(end, spread))', 'and(shl(6, 3), sub(end, spread))'),
    'wrap': ('consecutive-selector wrap check dropped', W, 'if (next < first) {', 'if (false) {'),
    'bias': ('evaluateBaseEqFrom mulForms bias M<<56 instead of M<<40 (equal on canonical operands)', A,
             'let bias := shl(40, M)', 'let bias := shl(56, M)'),
    'common': ('sharedCommon reads the next entry', W,
               'assembly ("memory-safe") { entry := mload(add(add(common, 32), shl(5, index))) }',
               'assembly ("memory-safe") { entry := mload(add(add(common, 64), shl(5, index))) }'),
    'sumcheckPut': ('sumcheck stores every challenge at index 0', P,
                    'U.put(point, i, challenge);', 'U.put(point, 0, challenge);'),
    'flatten': ('flattenClaim reads point[0] for every coordinate', E,
                'element := calldataload(add(point.offset, shl(5, i)))', 'element := calldataload(point.offset)'),
    'stirRow': ('stirThreeCommitments uses row 0 for every query', W,
                'uint256 offset = U.at(rowNumbers, i) * width * 4;', 'uint256 offset = U.at(rowNumbers, 0) * width * 4;'),
    'squares': ('gammaSquares: stores the square before the last multiply twice', W,
                'if (k != 7) square = Packed.mul(square, square);', 'if (k != 7 && k != 3) square = Packed.mul(square, square);'),
}
if sys.argv[1] == 'list':
    for k, v in F.items(): print(k, '-', v[0])
    sys.exit(0)
root, fid = Path(sys.argv[1]), sys.argv[2]
_, path, old, new = F[fid]
t = (root / path).read_text()
if t.count(old) != 1: sys.exit(f'{fid}: pattern matches {t.count(old)} times')
(root / path).write_text(t.replace(old, new))
