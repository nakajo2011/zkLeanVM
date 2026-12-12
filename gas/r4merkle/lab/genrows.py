"""Replace the bulk canonical-check block loop in hashRows. usage: genrows.py <base.sol> <out.sol> <variant>"""
import sys
M = "0x7fffffff7fffffff7fffffff7fffffff7fffffff7fffffff7fffffff7fffffff"
B = "0x00ffffff00ffffff00ffffff00ffffff00ffffff00ffffff00ffffff00ffffff"
def chk(e): return f"or({e}, add(and({e}, {M}), {B}))"
s = open(sys.argv[1]).read()
a = s.index("                for { let blockEnd := add(at, shl(7, shr(5, total))) }")
b = s.index("                for { let wordsEnd := add(at, shl(5, and(shr(3, total), 3))) }", a)
v = sys.argv[3]
if v == "seq4":
    body = "".join(f"                    {{\n                        let w := calldataload({'at' if k == 0 else f'add(at, {32*k})'})\n                        acc := or(acc, {chk('w')})\n                    }}\n" for k in range(4))
    new = "                for { let blockEnd := add(at, shl(7, shr(5, total))) } lt(at, blockEnd) { at := add(at, 128) } {\n" + body + "                }\n"
elif v == "pair4":
    body = ("                    let w0 := calldataload(at)\n                    let w1 := calldataload(add(at, 32))\n"
            f"                    acc := or(acc, or({chk('w0')}, {chk('w1')}))\n"
            "                    w0 := calldataload(add(at, 64))\n                    w1 := calldataload(add(at, 96))\n"
            f"                    acc := or(acc, or({chk('w0')}, {chk('w1')}))\n")
    new = "                for { let blockEnd := add(at, shl(7, shr(5, total))) } lt(at, blockEnd) { at := add(at, 128) } {\n" + body + "                }\n"
elif v == "nest4":
    e = chk("calldataload(at)")
    for k in (1, 2, 3): e = f"or({e}, {chk(f'calldataload(add(at, {32*k}))')})"
    new = "                for { let blockEnd := add(at, shl(7, shr(5, total))) } lt(at, blockEnd) { at := add(at, 128) } {\n" + f"                    acc := or(acc, {e})\n" + "                }\n"
s = s[:a] + new + s[b:]
open(sys.argv[2], "w").write(s)
