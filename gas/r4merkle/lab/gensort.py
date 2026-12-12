"""Replace the sortKeys Yul function. usage: gensort.py <base.sol> <out.sol> <variant>"""
import sys
V = {}
V["lin"] = '''            function sortKeys(base, source, count_, limit) -> inRange_ {
                let value := mload(source)
                inRange_ := lt(value, limit)
                mstore(base, shl(16, value))
                for { let i := 1 } 1 { i := add(i, 1) } {
                    if iszero(lt(i, count_)) { leave }
                    value := mload(add(source, shl(5, i)))
                    inRange_ := and(inRange_, lt(value, limit))
                    let key := or(shl(16, value), i)
                    // Keys are distinct (their low 16 bits are the query number): find the first
                    // slot holding a larger key, then shift the tail up by one word.
                    let end := add(base, shl(5, i))
                    let slot := end
                    for { } gt(slot, base) { slot := sub(slot, 32) } {
                        if lt(mload(sub(slot, 32)), key) { break }
                    }
                    mcopy(add(slot, 32), slot, sub(end, slot))
                    mstore(slot, key)
                }
            }
'''
V["bin"] = '''            function sortKeys(base, source, count_, limit) -> inRange_ {
                let value := mload(source)
                inRange_ := lt(value, limit)
                mstore(base, shl(16, value))
                for { let i := 1 } 1 { i := add(i, 1) } {
                    if iszero(lt(i, count_)) { leave }
                    value := mload(add(source, shl(5, i)))
                    inRange_ := and(inRange_, lt(value, limit))
                    let key := or(shl(16, value), i)
                    // Keys are distinct (their low 16 bits are the query number): binary search
                    // for the first slot holding a larger key, then shift the tail up by one word.
                    let end := add(base, shl(5, i))
                    let lo := base
                    for { let hi := end } lt(lo, hi) { } {
                        let mid := add(lo, shl(5, shr(6, sub(hi, lo))))
                        switch lt(mload(mid), key)
                        case 0 { hi := mid }
                        default { lo := add(mid, 32) }
                    }
                    mcopy(add(lo, 32), lo, sub(end, lo))
                    mstore(lo, key)
                }
            }
'''
s = open(sys.argv[1]).read()
a = s.index("            function sortKeys(")
b = s.index("            function writeUnique(", a)
open(sys.argv[2], "w").write(s[:a] + V[sys.argv[3]] + s[b:])
