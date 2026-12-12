"""Generate LeanVmMerkle.sol variants of the batch `walk` (and later walk3) from a base file.
usage: python3 gen.py <base.sol> <outdir> <name>=<k1:v1,k2:v2,...> ...   (missing keys take defaults)"""
import itertools, sys
D = dict(cond="lt", store="pre", sw="c1", odd="0", even="adv", pair="p0", hash="inline", hv="vars")
ODD = ["O1", "O2", "O3", "O4"]
ODD_ORDERS = [p for p in itertools.permutations(ODD) if p.index("O3") > p.index("O2") and p.index("O4") > p.index("O1")]
def walk(c):
    I = " " * 28
    hL, hR = ("hL", "hR") if c["hv"] == "vars" else ("add(hS, 1)", "add(hS, 33)")
    H = (f"mstore(add(write, 32), and(keccak256(hS, 65), not(0xffff)))" if c["hash"] == "inline"
         else "let h := keccak256(hS, 65)\n" + I + "mstore(add(write, 32), and(h, not(0xffff)))")
    st = "mstore(write, shr(1, node_))"
    odd = {"O1": f"mstore({hR}, mload(add(read, 32)))", "O2": f"calldatacopy({hL}, lastCursor, 30)",
           "O3": "lastCursor := add(lastCursor, 30)", "O4": "read := add(read, 64)"}
    oddb = [odd[k] for k in ODD_ORDERS[int(c["odd"])]]
    U = [f"calldatacopy({hR}, lastCursor, 30)", "lastCursor := add(lastCursor, 30)"]
    if c["even"] == "adv":
        E = [f"mstore({hL}, mload(add(read, 32)))", "read := add(read, 64)"]; P = [f"mstore({hR}, mload(add(read, 32)))", "read := add(read, 64)"]
        test = "mload(read)"
    else:
        E = [f"mstore({hL}, mload(add(read, 32)))"]; P = [f"mstore({hR}, mload(add(read, 96)))", "read := add(read, 128)"]
        U = U + ["read := add(read, 64)"]; test = "mload(add(read, 64))"
    def blk(lines, ind): return "".join(" " * ind + l.replace("\n" + I, "\n" + " " * ind) + "\n" for l in lines)
    if c["pair"] == "p0": pair = [f"switch eq({test}, add(node_, 1))", "case 0 {", *["    " + l for l in U], "}", "default {", *["    " + l for l in P], "}"]
    elif c["pair"] == "p1": pair = [f"switch eq({test}, add(node_, 1))", "case 1 {", *["    " + l for l in P], "}", "default {", *["    " + l for l in U], "}"]
    else: pair = [f"switch sub({test}, add(node_, 1))", "case 0 {", *["    " + l for l in P], "}", "default {", *["    " + l for l in U], "}"]
    even = E + pair
    body = ["let node_ := mload(read)"] + ([st] if c["store"] == "pre" else [])
    if c["sw"] == "c1": body += ["switch and(node_, 1)", "case 1 {", *["    " + l for l in oddb], "}", "default {", *["    " + l for l in even], "}"]
    elif c["sw"] == "c0": body += ["switch and(node_, 1)", "case 0 {", *["    " + l for l in even], "}", "default {", *["    " + l for l in oddb], "}"]
    else: body += ["if and(node_, 1) {", *["    " + l for l in oddb], "    " + H, *(["    " + st] if c["store"] == "post" else []), "    continue", "}", *even]
    body += [H] + ([st] if c["store"] == "post" else [])
    cond = "lt(read, lastEnd)" if c["cond"] == "lt" else "gt(lastEnd, read)"
    hv = "                let hL := add(hS, 1)\n                let hR := add(hS, 33)\n" if c["hv"] == "vars" else ""
    return ("            function walk(first, end, cursor, levels, hS) -> lastEnd, lastCursor {\n" + hv +
            "                lastEnd := end\n                lastCursor := cursor\n                if iszero(levels) { leave }\n"
            "                for { } levels { levels := sub(levels, 1) } {\n                    mstore(lastEnd, not(0))\n"
            "                    let write := first\n"
            f"                    for {{ let read := first }} {cond} {{ write := add(write, 64) }} {{\n" + blk(body, 24) +
            "                    }\n                    lastEnd := write\n                }\n            }\n")
def apply(base, w):
    a = base.index("            function walk(first, end, cursor, levels, hS)")
    b = base.index("            // Node hashes use 65 bytes of unallocated memory above the free pointer.", a)
    return base[:a] + w + base[b:]
if __name__ == "__main__":
    base = open(sys.argv[1]).read()
    for spec in sys.argv[3:]:
        name, _, kv = spec.partition("=")
        c = dict(D); c.update(dict(x.split(":") for x in kv.split(",") if x))
        open(f"{sys.argv[2]}/{name}.sol", "w").write(apply(base, walk(c)))
