"""Copy verifier/ to <dst> and make the round-3 constraint code revert with marker 0xa0d18 when any
input reaching it is not a canonical packed quintic element (a lane >= p or a nonzero low 96 bits).
Marker revert data: word0 = 0xa0d18 << 236 | tag, word1 = operand.
usage: instrument.py <verifier_dir> <dst> [always]   ('always' makes tag 99 fire unconditionally: liveness check)
Tags: section values 1, point 2, betaEq 3, gamma 4, alpha 5, alphaPower 6; evaluate equality 7, point 8,
height > 26 9, balance 10; execution AIR flat 11 shift 12 betaEq 13; extension 14 15 16; Poseidon flat 17 betaEq 18."""
import shutil, sys
from pathlib import Path
root = Path(sys.argv[1]); dst = Path(sys.argv[2]); always = len(sys.argv) > 3 and sys.argv[3] == 'always'
if dst.exists(): shutil.rmtree(dst)
shutil.copytree(root, dst, ignore=shutil.ignore_patterns('out', 'out-deploy', 'cache', 'cache-deploy'))
(dst / 'src/leanvm/R3Mark.sol').write_text('''// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
library R3Mark {
    function bad(uint256 v) private pure returns (bool b) {
        assembly ("memory-safe") {
            let H := 0x8000000080000000800000008000000080000000000000000000000000000000
            let L := 0x7fffffff7fffffff7fffffff7fffffff7fffffff000000000000000000000000
            let B := 0x00ffffff00ffffff00ffffff00ffffff00ffffff000000000000000000000000
            b := or(or(and(v, H), and(add(and(v, L), B), H)), iszero(iszero(and(v, 0xffffffffffffffffffffffff))))
        }
    }
    function fire(uint256 tag, uint256 v) private pure {
        assembly ("memory-safe") { mstore(0, or(shl(236, 0xa0d18), tag)) mstore(32, v) revert(0, 64) }
    }
    function one(uint256 v, uint256 tag) internal pure {
        if (bad(v)) fire(tag, v);
    }
    function all(uint256[] memory a, uint256 tag) internal pure {
        for (uint256 i; i < a.length; ++i) if (bad(a[i])) fire(tag, a[i]);
    }
    function live() internal pure { ''' + ('fire(99, 0);' if always else '') + ''' }
}
''')
def patch(path, anchor, code, imp):
    p = dst / path; s = p.read_text()
    assert s.count(anchor) == 1, (path, anchor, s.count(anchor))
    s = s.replace(anchor, anchor + '\n' + code + '\n')
    if 'R3Mark.sol' not in s:
        s = s.replace(imp, imp + '\nimport { R3Mark } from "./R3Mark.sol";', 1)
    p.write_text(s)
G = 'src/leanvm/LeanVmGroupedLogUp.sol'; GI = 'import { LeanVmUnchecked as U } from "./LeanVmUnchecked.sol";'
patch(G, ') internal pure returns (uint256 constraint, uint256 balance, uint256 nextAlpha) {',
      'R3Mark.all(values, 1); R3Mark.all(point, 2); R3Mark.all(c.betaEq, 3); R3Mark.one(c.gamma, 4); '
      'R3Mark.one(c.alpha, 5); R3Mark.one(alphaPower, 6);', GI)
patch(G, ') internal pure returns (uint256 total) {',
      'R3Mark.live(); R3Mark.all(c.equality, 7); R3Mark.all(point, 8); R3Mark.one(c.balance, 10); '
      'for (uint256 r3i; r3i < 5; ++r3i) if (l.heights[r3i] > 26) { R3Mark.one(type(uint256).max, 9); }', GI)
A = 'src/leanvm/LeanVmAir.sol'
patch(A, 'U.inBounds(flat.length > 19 && shift.length > 1 && betaEq.length > 15);',
      'R3Mark.all(flat, 11); R3Mark.all(shift, 12); R3Mark.all(betaEq, 13);', GI)
patch(A, 'U.inBounds(flat.length > 28 && shift.length > 12 && betaEq.length > 15);',
      'R3Mark.all(flat, 14); R3Mark.all(shift, 15); R3Mark.all(betaEq, 16);', GI)
patch(A, 'U.inBounds(betaEq.length > 15 && (flat.length > 109 || flat.length - 58 < 20));',
      '} R3Mark.all(flat, 17); R3Mark.all(betaEq, 18); unchecked {', GI)
print('instrumented', dst, 'always' if always else '')
