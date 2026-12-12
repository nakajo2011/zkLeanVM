"""Audit faults for the round-4 WHIR change. usage: faults.py <verifier_dir> <id> | list
Each replacement must match exactly once (the fault is applied to <verifier_dir>/src)."""
import sys
from pathlib import Path
W = 'src/leanvm/LeanVmWhir.sol'; A = 'src/leanvm/LeanVmWhirArithmetic.sol'; P = 'src/leanvm/LeanVmPolynomial.sol'
WT = 'src/leanvm/LeanVmWhirWeight.sol'; M = 'src/leanvm/LeanVmMerkle.sol'
F = {
    'merkleFewer': ('Merkle.openBatch returns `unique` leaf offsets; stir loop still runs to indices.length', M,
        '        nextOffset = _openCanonicalBatch(proof, offset, leafScalars, height, frontier, unique, expectedRoot);\n',
        '        nextOffset = _openCanonicalBatch(proof, offset, leafScalars, height, frontier, unique, expectedRoot);\n'
        '        assembly ("memory-safe") { mstore(leafOffsets, unique) }\n'),
    'depthWrap': ('WEIGHT_DIM no longer bounds statement.point.length: the unchecked depth subtraction wraps', W,
        '''                require(
                    statement.variables == point.length && statement.point.length <= point.length,
                    "WEIGHT_DIM"
                );
                uint256 statementDepth;''',
        '''                require(statement.variables == point.length, "WEIGHT_DIM");
                uint256 statementDepth;'''),
    'selectorDeep': ('Weight.selector walk starts one level too deep (key up to 2^(depth+2))', WT,
        'uint256 cached = count < cache.depth ? count : cache.depth;',
        'uint256 cached = count < cache.depth ? count : (cache.depth == 0 || count == cache.depth ? cache.depth : cache.depth + 1);'),
    'concatWord': ('concatenate copies one word more than the row', W,
        'mcopy(add(add(out, 32), shl(5, copied)), add(row, 32), shl(5, mload(row)))',
        'mcopy(add(add(out, 32), shl(5, copied)), add(row, 32), shl(5, add(mload(row), 1)))'),
    'cacheOdd': ('shared eq cache reused at an odd distance', W,
        '&& (eqCache.length == 0 || (skipped - cacheSkipped) & 1 != 0)', '&& eqCache.length == 0'),
    'cachePast': ('EQ_CACHE length check admits a cache one pair short (read past the prepared length)', A,
        'require(x < MODULUS && cache.length == 5 * (pairs + variables / 2) + 1, "EQ_CACHE");',
        'require(x < MODULUS && cache.length + 5 >= 5 * (pairs + variables / 2) + 1, "EQ_CACHE");'),
    'hornerTail': ('unrolled Horner: zero padding starts one slot late (tail reads 8 where fewer remain)', P,
        '                mstore(end, 0)\n                mstore(add(end, 32), 0)\n',
        '                mstore(add(end, 64), 0)\n                mstore(add(end, 96), 0)\n'),
    'wrapInverted': ('first + j wrap test inverted', W, 'if (next < first) {', 'if (next >= first) {'),
    'commonShort': ('sharedCommon table one entry short (index can reach common.length)', W,
        'context.common = new SharedCommon[](count);',
        'context.common = new SharedCommon[](count == 0 ? 0 : count - 1);'),
}
if sys.argv[1] == 'list':
    for k, v in F.items(): print(k, '-', v[0])
    sys.exit(0)
root, fid = Path(sys.argv[1]), sys.argv[2]
_, path, old, new = F[fid]
t = (root / path).read_text()
if t.count(old) != 1: sys.exit(f'{fid}: pattern matches {t.count(old)} times')
(root / path).write_text(t.replace(old, new))
