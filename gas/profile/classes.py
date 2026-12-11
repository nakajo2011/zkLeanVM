"""Combined opcode-class table for two trace.py outputs. usage: classes.py a.json b.json"""
import json, sys, collections
def cls(op):
    if op == "KECCAK256": return "KECCAK256"
    if op in ("MULMOD", "ADDMOD", "MUL", "MOD", "ADD", "SUB", "MLOAD", "MSTORE", "MCOPY", "CALLDATALOAD", "CALLDATACOPY", "JUMP", "JUMPI", "JUMPDEST", "POP", "RETURNDATACOPY"): return op
    if op in ("DIV", "SDIV", "SMOD", "EXP", "SIGNEXTEND"): return "DIV/EXP/other arith"
    if op in ("LT", "GT", "SLT", "SGT", "EQ", "ISZERO"): return "LT/GT/EQ/ISZERO"
    if op in ("AND", "OR", "XOR", "NOT", "BYTE", "SHL", "SHR", "SAR"): return "AND/OR/XOR/NOT/SHL/SHR"
    if op.startswith("PUSH"): return "PUSH0-32"
    if op.startswith("DUP"): return "DUP1-16"
    if op.startswith("SWAP"): return "SWAP1-16"
    if op in ("CALL", "STATICCALL"): return "STATICCALL (beyond callee)"
    return "everything else"
T = []
for p in sys.argv[1:3]:
    d = json.load(open(p)); C = collections.defaultdict(lambda: [0, 0])
    for r in d["rows"]: c = C[cls(r["op"])]; c[0] += r["count"]; c[1] += r["gas"]
    T.append((C, sum(r["gas"] for r in d["rows"])))
print("| class | leanvm count | leanvm gas | % | xmss count | xmss gas | % |\n|---|---:|---:|---:|---:|---:|---:|")
for k in sorted(T[0][0], key=lambda k: -T[0][0][k][1]):
    a = T[0][0][k]; b = T[1][0][k]
    print(f"| {k} | {a[0]:,} | {a[1]:,} | {100*a[1]/T[0][1]:.2f} | {b[0]:,} | {b[1]:,} | {100*b[1]/T[1][1]:.2f} |")
print(f"| total | | {T[0][1]:,} | 100 | | {T[1][1]:,} | 100 |")
