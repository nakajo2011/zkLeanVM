"""Copy verifier/ to instr/verifier and make every changed ext5 kernel revert with a marker
when an operand lane is >= p.  Marker revert data: word0 = 0xa0d17 << 236 | tag, word1 = operand."""
import shutil, sys, re
from pathlib import Path
root = Path(sys.argv[1]); dst = Path(sys.argv[2])
if dst.exists(): shutil.rmtree(dst)
shutil.copytree(root, dst, ignore=shutil.ignore_patterns('out', 'out-deploy', 'cache', 'cache-deploy'))
H = '0x8000000080000000800000008000000080000000000000000000000000000000'
L = '0x7fffffff7fffffff7fffffff7fffffff7fffffff000000000000000000000000'
B = '0x00ffffff00ffffff00ffffff00ffffff00ffffff000000000000000000000000'
def chk(var, tag):
    return (f'if or(and({var}, {H}), and(add(and({var}, {L}), {B}), {H})) '
            f'{{ mstore(0, or(shl(236, 0xa0d17), {tag})) mstore(32, {var}) revert(0, 64) }}\n')
def patch(path, anchor, checks, count=1):
    p = dst / path; s = p.read_text()
    assert s.count(anchor) == count, (path, anchor, s.count(anchor))
    s = s.replace(anchor, anchor + '\n' + ''.join(chk(v, t) for v, t in checks))
    p.write_text(s)
E = 'src/field/KoalaBearExt5.sol'
patch(E, '''function mulAdd(uint256 a, uint256 b, uint256 c) internal pure returns (uint256 out) {
        assembly ("memory-safe") {''', [('a', 1), ('b', 2), ('c', 3)])
patch(E, '''function _mulPacked(uint256 a, uint256 b) private pure returns (uint256 out) {
        assembly ("memory-safe") {''', [('a', 4), ('b', 5)])
patch(E, '''function _squarePacked(uint256 a) private pure returns (uint256 out) {
        assembly ("memory-safe") {''', [('a', 6)])
patch('src/field/KoalaBearPackedField.sol', '''function eq(uint256 a, uint256 pointValue) internal pure returns (uint256 out) {
        assembly ("memory-safe") {''', [('a', 7), ('pointValue', 8)])
patch('src/leanvm/LeanVmAirLinear.sol', 'function cubeE(a) -> out {', [('a', 9)], count=2)
# round 3 (w/r3-mul): the copy of mulAdd inlined into LeanVmPolynomial.hornerFrom
patch('src/leanvm/LeanVmPolynomial.sol', 'function mulAdd(a, b, c) -> out {', [('a', 10), ('b', 11), ('c', 12)])
print('instrumented', dst)
