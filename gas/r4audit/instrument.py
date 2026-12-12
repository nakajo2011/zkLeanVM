"""Instrumented copies of verifier/ for the round-4 WHIR audit (style of gas/audit/r2fold/instrument.py).
usage (gas container): python3 -I instrument.py <verifier_dir> <dst> <flags>   flags (comma list):
  canon   : revert with marker 0xf01d5<<236|tag when a non-canonical value reaches a changed kernel:
            tag 4 evaluateBaseEqFrom: a 64-bit lane of a used cache pair word >= p, x >= p, or the odd
                  coordinate non-canonical; tag 6 hornerBaseAllEqual: a coefficient lane >= p or nonzero
                  low 96 bits; tag 7 sumContinuationWeights: a coordinate of the folded point non-canonical.
  poison  : fill [scratch, freePtr) with 0xff at EVERY free-pointer rewind in WHIR (stirWithCodec,
            foldLeaf, foldOpening) and Merkle (openBatch, openTwoBatches, openThreeBatches).
  live    : tag 5 if the shared eq cache (evaluateBaseEqFrom) or the selector-cache nodes (Weight.selector)
            do not lie entirely below the free pointer when read (released or never allocated).
  release : FAULT - sumContinuationWeights releases eqCache right after preparing it (rewind below a
            live cache); with poison/live the fixtures must break.
  oddshare: FAULT - the shared cache is reused at an odd distance as well."""
import shutil, sys
from pathlib import Path
src, dst, flags = Path(sys.argv[1]), Path(sys.argv[2]), set(sys.argv[3].split(','))
if dst.exists(): shutil.rmtree(dst)
shutil.copytree(src, dst, ignore=shutil.ignore_patterns('out', 'out-deploy', 'cache', 'cache-deploy', 'test'))
(dst / 'test').mkdir()
def patch(path, anchor, new, count=1):
    p = dst / path; s = p.read_text()
    assert s.count(anchor) == count, (path, anchor[:70], s.count(anchor))
    p.write_text(s.replace(anchor, new))
def mark(tag, val):
    return f'mstore(0, or(shl(236, 0xf01d5), {tag})) mstore(32, {val}) revert(0, 64)'
A = 'src/leanvm/LeanVmWhirArithmetic.sol'; W = 'src/leanvm/LeanVmWhir.sol'; P = 'src/leanvm/LeanVmPolynomial.sol'
M = 'src/leanvm/LeanVmMerkle.sol'; WT = 'src/leanvm/LeanVmWhirWeight.sol'
CANON_EXT = lambda v, tag: f'''if and({v}, 0xffffffffffffffffffffffff) {{ {mark(tag, v)} }}
                for {{ let k := 0 }} lt(k, 5) {{ k := add(k, 1) }} {{
                    if iszero(lt(and(shr(sub(224, shl(5, k)), {v}), 0xffffffff), {LIM})) {{ {mark(tag, v)} }}
                }}'''
anchor_eq = '        assembly ("memory-safe") { start := add(add(cache, 32), mul(pairs, 160)) }\n'
LIM = '0x100000' if 'canonlow' in flags else '0x7f000001'  # canonlow: positive control (threshold 2^20)
if 'canon' in flags or 'canonlow' in flags:
    # Out of line (a Yul function with `leave` is never inlined): the inlined check made
    # sumContinuationWeights too deep in the stack.
    patch(A, anchor_eq, anchor_eq + f'''        assembly ("memory-safe") {{
            function chk__(start_, variables_, x_) {{
                if iszero(lt(x_, {LIM})) {{ {mark(4, 'x_')} }}
                for {{ let i := 0 }} lt(i, mul(shr(1, variables_), 5)) {{ i := add(i, 1) }} {{
                    let e := mload(add(start_, shl(5, i)))
                    for {{ let k := 0 }} lt(k, 4) {{ k := add(k, 1) }} {{
                        if iszero(lt(and(shr(shl(6, k), e), 0xffffffffffffffff), {LIM})) {{ {mark(4, 'e')} }}
                    }}
                }}
                if iszero(and(variables_, 1)) {{ leave }}
                let v := mload(add(start_, mul(shr(1, variables_), 160)))
                {CANON_EXT('v', 4)}
            }}
            chk__(start, variables, x)
        }}
''')
    a = '            let n := mload(coefficients)\n'
    patch(P, a, a + f'''            for {{ let i := 0 }} lt(i, n) {{ i := add(i, 1) }} {{
                let v := mload(add(add(coefficients, 32), shl(5, i)))
                {CANON_EXT('v', 6)}
            }}
''')
    a = '        uint256 skipped = folding[0].length;\n        // Every round'
    patch(W, a, '        canonPoint__(point);\n' + a)
    a = '    /// @dev The rows of `rows` one after another'
    patch(W, a, f'''    function canonPoint__(uint256[] memory point) private pure {{
        assembly ("memory-safe") {{
            for {{ let i := 0 }} lt(i, mload(point)) {{ i := add(i, 1) }} {{
                let v := mload(add(add(point, 32), shl(5, i)))
                {CANON_EXT('v', 7)}
            }}
        }}
    }}

''' + a)
POISON = '''        assembly ("memory-safe") {
            let fp__ := mload(0x40)
            for { let a__ := %s } lt(a__, fp__) { a__ := add(a__, 32) } { mstore(a__, not(0)) }
        }
'''
if 'poison' in flags:
    rew = '        assembly ("memory-safe") { mstore(0x40, scratch) }\n'
    patch(W, rew, POISON % 'scratch' + rew, count=3)
    rew = '        assembly ("memory-safe") { mstore(0x40, scratchStart) }\n'
    patch(M, rew, POISON % 'scratchStart' + rew, count=3)
if 'live' in flags:
    patch(A, anchor_eq, anchor_eq + f'''        assembly ("memory-safe") {{
            if gt(add(add(cache, 32), shl(5, mload(cache))), mload(0x40)) {{ {mark(5, 'cache')} }}
        }}
''')
    a = '            assembly ("memory-safe") { node := mload(add(nodesPtr, shl(5, key))) }\n            depth = cached;\n'
    patch(WT, a, f'''            {{
                uint256[] memory nodes__ = cache.nodes;
                assembly ("memory-safe") {{
                    if gt(add(add(nodes__, 32), shl(5, mload(nodes__))), mload(0x40)) {{ {mark(5, 'nodes__')} }}
                    if iszero(lt(key, mload(nodes__))) {{ {mark(8, 'key')} }}
                }}
            }}
''' + a)
if 'release' in flags:
    a = '                eqCache = Arithmetic.prepareBaseEq(roundPoint, 0, roundPoint.length);\n'
    patch(W, a, a + '                assembly ("memory-safe") { mstore(0x40, eqCache) }\n')
if 'oddshare' in flags:
    patch(W, '&& (eqCache.length == 0 || (skipped - cacheSkipped) & 1 != 0)', '&& eqCache.length == 0')
print('instrumented', dst, sorted(flags))
