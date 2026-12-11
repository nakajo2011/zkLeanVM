"""Summarize trace.py JSON: opcode classes, keccak sizes, memory, calls, per-function opcode mix (markdown).
usage: python3 -I analyze.py trace.json"""
import collections, json, sys
d = json.load(open(sys.argv[1]))
rows = d["rows"]; total = sum(r["gas"] for r in rows)
STATIC = {"ADD": 3, "SUB": 3, "MUL": 5, "MOD": 5, "DIV": 5, "ADDMOD": 8, "MULMOD": 8, "MLOAD": 3, "MSTORE": 3, "MSTORE8": 3,
          "JUMP": 8, "JUMPI": 10, "JUMPDEST": 1, "POP": 2, "CALLDATALOAD": 3, "CALLDATACOPY": 3, "KECCAK256": 30,
          "MCOPY": 3, "RETURNDATACOPY": 3}
def cls(op):
    if op in ("KECCAK256", "SHA3"): return "KECCAK256"
    if op in ("MULMOD", "ADDMOD", "MUL", "MOD", "ADD", "SUB"): return op
    if op in ("DIV", "SDIV", "SMOD", "EXP", "SIGNEXTEND"): return "other-arith"
    if op in ("LT", "GT", "SLT", "SGT", "EQ", "ISZERO", "AND", "OR", "XOR", "NOT", "BYTE", "SHL", "SHR", "SAR"): return "cmp/bitwise"
    if op in ("MLOAD", "MSTORE", "MSTORE8", "MCOPY"): return op
    if op in ("CALLDATALOAD", "CALLDATACOPY", "CALLDATASIZE"): return op
    if op in ("JUMP", "JUMPI", "JUMPDEST"): return op
    if op.startswith("PUSH"): return "PUSH"
    if op.startswith("DUP"): return "DUP"
    if op.startswith("SWAP"): return "SWAP"
    if op == "POP": return "POP"
    if op in ("CALL", "STATICCALL", "DELEGATECALL"): return "CALL*"
    if op in ("RETURNDATACOPY", "RETURNDATASIZE"): return op
    return "other:" + op
C = collections.defaultdict(lambda: [0, 0]); CC = collections.defaultdict(lambda: [0, 0])
for r in rows:
    c = cls(r["op"]); C[c][0] += r["count"]; C[c][1] += r["gas"]; CC[(r["contract"], c)][0] += r["count"]; CC[(r["contract"], c)][1] += r["gas"]
print(f"## opcode classes (execution gas {total:,})\n\n| class | count | gas | % | static part | dynamic part (mem exp / words) |\n|---|---:|---:|---:|---:|---:|")
for c, (n, g) in sorted(C.items(), key=lambda x: -x[1][1]):
    st = None
    if c in STATIC: st = STATIC[c] * n
    elif c in ("PUSH", "DUP", "SWAP"): st = 3 * n
    print(f"| {c} | {n:,} | {g:,} | {100*g/total:.2f} | {st if st is None else format(st, ',')} | {'' if st is None else format(g - st, ',')} |")
# spill
sp = [r for r in rows if r["spill"]]
print(f"\nspill (MLOAD/MSTORE at fixed addr 0x80..0x4000 right after PUSH1/2): {sum(r['count'] for r in sp):,} ops, {sum(r['gas'] for r in sp):,} gas (+PUSH ~3 each)")
# per contract
cons = sorted({r["contract"] for r in rows})
print("\n## per contract class gas\n\n| class | " + " | ".join(cons) + " |\n|---|" + "---:|" * len(cons))
for c in sorted(C, key=lambda c: -C[c][1]):
    print(f"| {c} | " + " | ".join(f"{CC[(k, c)][1]:,} ({CC[(k, c)][0]:,})" for k in cons) + " |")
print("| total | " + " | ".join(f"{sum(r['gas'] for r in rows if r['contract']==k):,}" for k in cons) + " |")
# keccak
K = d["kec"]
print("\n## KECCAK256\n")
tot_n = sum(k["count"] for k in K); tot_b = sum(k["count"] * k["size"] for k in K)
tot_min = sum(k["count"] * (30 + 6 * ((k["size"] + 31) // 32)) for k in K)
print(f"total {tot_n:,} hashes, {tot_b:,} bytes, opcode floor (30+6*words) {tot_min:,} gas, measured KECCAK256 op gas {C['KECCAK256'][1]:,}")
bysz = collections.Counter(); byfn = collections.defaultdict(lambda: [0, 0, 0])
for k in K:
    bysz[(k["size"])] += k["count"]
    f = byfn[(k["contract"], k["fn"])]; f[0] += k["count"]; f[1] += k["count"] * k["size"]; f[2] += k["count"] * (30 + 6 * ((k["size"] + 31) // 32))
print("\n| size bytes | count |\n|---:|---:|")
for s, n in sorted(bysz.items(), key=lambda x: -x[1])[:15]: print(f"| {s} | {n:,} |")
print("\n| contract:function | hashes | bytes | floor gas |\n|---|---:|---:|---:|")
for (c, f), v in sorted(byfn.items(), key=lambda x: -x[1][2]): print(f"| {c}:{f} | {v[0]:,} | {v[1]:,} | {v[2]:,} |")
# memory
print("\n## frames / memory\n\n| contract frame | frame gas (incl. children) | peak memory bytes | expansion gas 3w+w^2/512 |\n|---|---:|---:|---:|")
for p in d["peaks"]:
    w = (p["peak_bytes"] + 31) // 32
    print(f"| {p['contract']} | {p['frame_gas']:,} | {p['peak_bytes']:,} | {3*w + w*w//512:,} |")
print("\ncalls:")
for c in d["calls"]: print(f"- {c['op']} {c['from']} -> {c['to']}: args {c['argsLen']:,} B, ret {c['retLen']} B, overhead beyond callee {c['overhead']:,}, callee {c['child']:,}")
print("copies (count, bytes):", d["copy"]); print("returns:", d["rets"])
# per function x class (self attribution by pc)
F = collections.defaultdict(collections.Counter); FT = collections.Counter(); FN = collections.defaultdict(collections.Counter)
for r in rows:
    k = r["contract"].replace("LeanVm", "") + "/" + r["fn"]; c = cls(r["op"]); F[k][c] += r["gas"]; FT[k] += r["gas"]; FN[k][c] += r["count"]
cols = ["MULMOD", "ADDMOD", "KECCAK256", "MLOAD", "MSTORE", "PUSH", "DUP", "SWAP", "POP", "JUMP*", "CALLDATA*", "cmp/bitwise", "ADD/SUB/MUL/MOD"]
def grp(k, c):
    if c == "JUMP*": return F[k]["JUMP"] + F[k]["JUMPI"] + F[k]["JUMPDEST"]
    if c == "CALLDATA*": return F[k]["CALLDATALOAD"] + F[k]["CALLDATACOPY"]
    if c == "ADD/SUB/MUL/MOD": return F[k]["ADD"] + F[k]["SUB"] + F[k]["MUL"] + F[k]["MOD"]
    return F[k][c]
print("\n## self gas by pc-attributed function x class (top 40)\n\n| contract/function | self gas | % | " + " | ".join(cols) + " | mulmod# |\n|---|---:|---:|" + "---:|" * (len(cols) + 1))
for k, g in FT.most_common(40):
    print(f"| {k} | {g:,} | {100*g/total:.1f} | " + " | ".join(f"{grp(k, c):,}" for c in cols) + f" | {FN[k]['MULMOD']:,} |")
