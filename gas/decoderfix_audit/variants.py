"""Source variants of LeanVmConstraints.sol for the decoder-fix audit (run inside the gas container).

usage: python3 -I variants.py <name> <constraints.sol in> <out>
  ref    upstream wrapper (solc's ABI decoder copies everything) on the CURRENT Grouped library:
         isolates the decoder, as both sides then share every line after decoding
  f2     the Challenges table written back into the calldata copy (h := source)
  f3     wrong Claims table stride (mul(k, 4): the points table overlaps values[4])
  f4     the copy of h word 0x60 (alpha) dropped
  f5     array bound off by one byte (an array may end 1 byte past the calldata)
  f6     head bound off by one byte
"""
import sys

name, src, out = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src).read()
REF = '''// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import { LeanVmGroupedLogUp as Grouped } from "./LeanVmGroupedLogUp.sol";
import { ILeanVmConstraints } from "./ILeanVmCallees.sol";

contract LeanVmConstraints is ILeanVmConstraints {
    function evaluate(
        Grouped.Layout calldata layout,
        Grouped.Claims calldata claims,
        Grouped.Challenges calldata challenges,
        uint256[] calldata point
    ) external pure returns (uint256) {
        return Grouped.evaluate(layout, claims, challenges, point);
    }
}
'''


def sub(a, b):
    global s
    assert s.count(a) == 1, (name, a)
    s = s.replace(a, b)


if name == "ref":
    s = REF
elif name == "f2":
    sub("h := add(c, 0x180)", "h := source")
elif name == "f3":
    sub("mul(k, 5)", "mul(k, 4)")
elif name == "f4":
    sub("mstore(add(h, 0x60), mload(add(source, 0x60)))", "")
elif name == "f5":
    sub("if gt(add(add(pointer, 0x20), shl(5, length)), end)", "if gt(add(add(pointer, 0x20), shl(5, length)), add(end, 1))")
elif name == "f6":
    sub("if gt(add(pointer, shl(5, words)), end)", "if gt(add(pointer, shl(5, words)), add(end, 1))")
else:
    raise SystemExit("unknown variant " + name)
open(out, "w").write(s)
