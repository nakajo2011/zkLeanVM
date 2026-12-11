"""Build an instrumented copy of verifier/ for the r2-fold audit.
usage (gas container): python3 -I instrument.py <verifier_dir> <dst> <flags>   flags: comma list of
  canon  : revert with marker 0xf01d5<<236|tag if a non-canonical value reaches a changed kernel:
           tag 1 row scalar >= p in tableFold16/32 (whole checked row), tag 2 fold-point lane >= p or
           nonzero low 96 bits in prepareTable16/32, tag 3 weight lane >= p in _prepareTable,
           tag 4 evaluateBaseEq cache pair lane >= p (64-bit lanes); word1 = offending value/offset
  poison : fill [scratch, freePtr) with 0xff right before stirWithCodec's free-pointer rewind
  live   : tag 5 if queries/points/values/cursor/state(+challenger input buffer)/foldPoint/commitment/params
           end above the region stirWithCodec releases
  trace  : EQ-vs-calldatasize markers (operand 0xA1<<40|scratch at capture, 0xA2<<40|freePtr
           before the rewind) for gas/audit/r2fold/stale.py
  early  : FAULT - capture scratch before queries.values is allocated (rewind below live data)"""
import shutil, sys
from pathlib import Path
src, dst, flags = Path(sys.argv[1]), Path(sys.argv[2]), set(sys.argv[3].split(','))
if dst.exists(): shutil.rmtree(dst)
shutil.copytree(src, dst, ignore=shutil.ignore_patterns('out', 'out-deploy', 'cache', 'cache-deploy'))
def patch(path, anchor, new, count=1):
    p = dst / path; s = p.read_text()
    assert s.count(anchor) == count, (path, anchor[:60], s.count(anchor))
    p.write_text(s.replace(anchor, new))
def mark(tag, val):
    return f'mstore(0, or(shl(236, 0xf01d5), {tag})) mstore(32, {val}) revert(0, 64)'
F = 'src/leanvm/LeanVmWhirFolding.sol'; A = 'src/leanvm/LeanVmWhirArithmetic.sol'; W = 'src/leanvm/LeanVmWhir.sol'
if 'canon' in flags:
    for size in ('64 : 320', '128 : 640'):
        a = f'_checkRow(row, offset, baseLeaf ? {size});'
        patch(F, a, a + f'''
        {{
            uint256 sz = baseLeaf ? {size};
            assembly ("memory-safe") {{
                for {{ let k := 0 }} lt(k, sz) {{ k := add(k, 4) }} {{
                    if iszero(lt(shr(224, calldataload(add(add(row.offset, offset), k))), 0x7f000001)) {{ {mark(1, 'offset')} }}
                }}
            }}
        }}''')
    for sig in ('function prepareTable16(uint256[] memory point, bool baseLeaf)',
                'function prepareTable32(uint256[] memory point, bool baseLeaf)'):
        a = sig + '\n        internal\n        pure\n        returns (uint256 ptr)\n    {'
        patch(F, a, a + f'''
        for (uint256 i; i < point.length; ++i) {{
            uint256 e = point[i];
            assembly ("memory-safe") {{
                if and(e, 0xffffffffffffffffffffffff) {{ {mark(2, 'e')} }}
                for {{ let k := 0 }} lt(k, 5) {{ k := add(k, 1) }} {{
                    if iszero(lt(and(shr(sub(224, shl(5, k)), e), 0xffffffff), 0x7f000001)) {{ {mark(2, 'e')} }}
                }}
            }}
        }}''')
    a = 'function _prepareTable(uint256 weights, uint256 count) private pure returns (uint256 table) {'
    patch(F, a, a + f'''
        assembly ("memory-safe") {{
            for {{ let i := 0 }} lt(i, count) {{ i := add(i, 1) }} {{
                let e := mload(add(weights, shl(5, i)))
                for {{ let k := 0 }} lt(k, 5) {{ k := add(k, 1) }} {{
                    if iszero(lt(and(shr(sub(224, shl(5, k)), e), 0xffffffff), 0x7f000001)) {{ {mark(3, 'e')} }}
                }}
            }}
        }}''')
    a = '        uint256 current = x;\n'
    patch(A, a, a + f'''        assembly ("memory-safe") {{
            for {{ let i := 0 }} lt(i, mul(shr(1, variables), 5)) {{ i := add(i, 1) }} {{
                let e := mload(add(add(cache, 32), shl(5, i)))
                for {{ let k := 0 }} lt(k, 4) {{ k := add(k, 1) }} {{
                    if iszero(lt(and(shr(shl(6, k), e), 0xffffffffffffffff), 0x7f000001)) {{ {mark(4, 'e')} }}
                }}
            }}
        }}
''')
rew = '        assembly ("memory-safe") { mstore(0x40, scratch) }\n    }\n\n    /// @dev The first C1 STIR query set'
if 'poison' in flags:
    patch(W, rew, '''        assembly ("memory-safe") {
            let fp := mload(0x40)
            for { let a := scratch } lt(a, fp) { a := add(a, 32) } { mstore(a, not(0)) }
        }
''' + rew)
if 'live' in flags:
    # tag 5: an object that stirWithCodec's caller still uses ends above the released region.
    patch(W, rew, f'''        {{
            uint256[] memory livePoints = queries.points;
            uint256[] memory liveValues = queries.values;
            assembly ("memory-safe") {{
                function arrEnd(a) -> e {{ e := add(add(a, 32), shl(5, mload(a))) }}
                let bad := gt(add(queries, 64), scratch)
                bad := or(bad, gt(arrEnd(livePoints), scratch))
                bad := or(bad, gt(arrEnd(liveValues), scratch))
                bad := or(bad, gt(add(cursor, 64), scratch))
                bad := or(bad, gt(add(state, 64), scratch))
                let ch := mload(state)
                bad := or(bad, gt(add(ch, 128), scratch))
                let ib := mload(ch)
                bad := or(bad, gt(add(add(ib, 32), mload(ib)), scratch))
                bad := or(bad, gt(arrEnd(foldPoint), scratch))
                bad := or(bad, gt(add(commitment, 96), scratch))
                bad := or(bad, gt(add(params, 32), scratch))
                if bad {{ {mark(5, 'scratch')} }}
            }}
        }}
''' + rew)
if 'trace' in flags:
    patch(W, rew, '''        assembly ("memory-safe") { if eq(or(shl(40, 0xA2), mload(0x40)), calldatasize()) { invalid() } }
''' + rew)
    patch(W, '        uint256 scratch = weightsPtr;\n', '''        uint256 scratch = weightsPtr;
        assembly ("memory-safe") { if eq(or(shl(40, 0xA1), scratch), calldatasize()) { invalid() } }
''')
if 'early' in flags:
    # queries.values (32 + 32 * queries bytes) sits directly below scratch; release it too.
    patch(W, '        uint256 scratch = weightsPtr;\n',
          '        uint256 scratch = weightsPtr - 32 * (queries.values.length + 1);\n')
print('instrumented', dst, sorted(flags))
