"""Variants of walk3's node body. usage: genw3.py <base.sol> <out.sol> <sw:c1|cont> <pair:p0|px>"""
import sys
s = open(sys.argv[1]).read(); sw, pair = sys.argv[3], sys.argv[4]
def hashes(left, right, tail):
    o = []
    for k, (l, r) in enumerate(zip(left, right)):
        o += [f"mstore({l[0]}, {l[1]})" if l[1].startswith("mload") else f"calldatacopy({l[0]}, {l[1]}, 30)",
              f"mstore({r[0]}, {r[1]})" if r[1].startswith("mload") else f"calldatacopy({r[0]}, {r[1]}, 30)",
              f"mstore(add(write, {32*(k+1)}), and(keccak256(hS, 65), not(0xffff)))"]
    return o + tail
C = ["lastCursor", "add(lastCursor, treeBytes)", "add(lastCursor, treeBytes2)"]
ODD = hashes([("hL", c) for c in C], [("hR", f"mload(add(read, {32*k}))") for k in (1, 2, 3)],
             ["lastCursor := add(lastCursor, 30)", "read := add(read, 128)"])
# keep the original statement order within each hash: the memory digest store first
ODD = [ODD[i] for i in range(len(ODD))]
for k in range(3): ODD[3*k], ODD[3*k+1] = ODD[3*k+1], ODD[3*k]
UNP = hashes([("hL", f"mload(add(read, {32*k}))") for k in (1, 2, 3)], [("hR", c) for c in C],
             ["lastCursor := add(lastCursor, 30)", "read := add(read, 128)"])
PAI = hashes([("hL", f"mload(add(read, {32*k}))") for k in (1, 2, 3)], [("hR", f"mload(add(read, {32*k+128}))") for k in (1, 2, 3)],
             ["read := add(read, 256)"])
def ind(lines, n): return [" " * n + l for l in lines]
if pair == "p0": test = ["switch eq(mload(add(read, 128)), add(node, 1))", "case 0 {", *ind(UNP, 4), "}", "default {", *ind(PAI, 4), "}"]
else: test = ["switch sub(mload(add(read, 128)), add(node, 1))", "case 0 {", *ind(PAI, 4), "}", "default {", *ind(UNP, 4), "}"]
body = ["let node := mload(read)", "mstore(write, shr(1, node))"]
if sw == "c1": body += ["switch and(node, 1)", "case 1 {", *ind(ODD, 4), "}", "default {", *ind(test, 4), "}"]
else: body += ["if and(node, 1) {", *ind(ODD, 4), "    continue", "}", *test]
a = s.index("                        let node := mload(read)\n                        mstore(write, shr(1, node))")
b = s.index("                    lastEnd := write\n                }\n            }\n            // Node hashes use 65 bytes of unallocated memory above the free pointer.\n            let buffer := add(mload(0x40), 32)\n            mstore(buffer, 1)\n            mstore(add(buffer, 32), 0)\n            mstore(add(buffer, 64), 0)\n            let end, cursor := walk3(")
s = s[:a] + "".join(" " * 24 + l + "\n" for l in body) + "                    }\n" + s[b:]
open(sys.argv[2], "w").write(s)
