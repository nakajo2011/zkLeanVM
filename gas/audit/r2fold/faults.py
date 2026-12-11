"""Fault injection for the r2-fold audit: copy verifier/ to <dst>, apply fault <n>, print what was changed.
usage (gas container): python3 -I faults.py <verifier_dir> <dst> <n>"""
import shutil, sys
from pathlib import Path
src, dst, n = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])
F = 'src/leanvm/LeanVmWhirFolding.sol'; A = 'src/leanvm/LeanVmWhirArithmetic.sol'
FAULTS = {
 1: (F, 'add(shr(192, mul(e, mload(table))), shr(192, mul(o, mload(add(table, 32)))))',
        'add(shr(192, mul(o, mload(table))), shr(192, mul(e, mload(add(table, 32)))))', 'kernel: odd/even table words swapped in lane 0'),
 2: (F, 'size <= row.length - offset', 'size < row.length - offset', 'FOLD_ROW off by one'),
 3: (F, 'mstore(add(wide, shl(5, i)), left)\n                mstore(add(wide, add(0x200, shl(5, i))), right)',
        'mstore(add(wide, shl(5, i)), right)\n                mstore(add(wide, add(0x200, shl(5, i))), left)', 'fold32: halves swapped'),
 4: (A, 'sub(bias, c5)),', 'sub(bias, c6)),', 'evaluateBaseEq: o2 uses c6'),
 5: (F, 'let src := add(weights, shl(5, add(shl(3, m), sub(1, q))))', 'let src := add(weights, shl(5, add(shl(3, m), q)))', 'table: parity swapped'),
 6: (F, 'shl(96, mod(a4, M))', 'shl(96, mod(a3, M))', 'kernel: lane 4 output from lane 3'),
 7: (A, 'let end := add(ptr, mul(shr(1, variables), 160))', 'let end := add(ptr, mul(shr(1, add(variables, 1)), 160))', 'evaluateBaseEq: loop bound ceil'),
 8: (F, '_checkRow(row, offset, baseLeaf ? 128 : 640);', '_checkRow(row, offset, baseLeaf ? 128 : 320);', 'fold32 ext: check covers one half only'),
}
if dst.exists(): shutil.rmtree(dst)
shutil.copytree(src, dst, ignore=shutil.ignore_patterns('out', 'out-deploy', 'cache', 'cache-deploy'))
f, old, new, what = FAULTS[n]
p = dst / f; s = p.read_text(); assert s.count(old) == 1, (n, s.count(old)); p.write_text(s.replace(old, new))
print(f'fault {n}: {what}')
