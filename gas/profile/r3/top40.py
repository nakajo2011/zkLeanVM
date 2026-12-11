"""Top-40 table for round 3: attr.py outputs (leaf set incl. Unchecked/Shared) vs round-0 profile.py output.
usage: top40.py attr_leanvm.json attr_xmss.json round0_profile.txt"""
import json, re, sys, collections
def load(p):
    d = json.load(open(p)); W = {(a, b): (g, f) for a, b, g, f in d["with"]}; S = {(a, b): g for a, b, g in d["self"]}
    return W, S, d["total"]
LW, LS, LT = load(sys.argv[1]); XW, XS, XT = load(sys.argv[2])
R0 = {}
for l in open(sys.argv[3]):
    m = re.match(r"\s*([\d,]+)\s+([\d.]+)%\s+([\d,]+)\s+([\d,-]+)\s+([\d,]+)\s+spill\s+([\d,]+)\s+(\S+)$", l)
    if m: R0[m.group(7)] = (int(m.group(1).replace(",", "")), int(m.group(3).replace(",", "")))
    m = re.match(r"\s*([\d,]+)\s+([\d.]+)%\s+(\S+)$", l)
    if m and m.group(3) not in R0: R0[m.group(3)] = (None, int(m.group(1).replace(",", "")))
print("| # | file:function | leanvm total | % exec | own (self) | of which leaves charged | xmss total | round-0 total / own |")
print("|---:|---|---:|---:|---:|---:|---:|---|")
for i, (k, (g, f)) in enumerate(sorted(LW.items(), key=lambda x: -x[1][0])[:40], 1):
    name = f"{k[0]}:{k[1]}"; own = LS.get(k, 0); x = XW.get(k, (0, 0))[0]; r = R0.get(name)
    rs = "-" if not r else (f"{r[0]:,} / {r[1]:,}" if r[0] else f"- / {r[1]:,}")
    print(f"| {i} | {name} | {g:,} | {100*g/LT:.1f} | {own:,} | {g-own:,} | {x:,} | {rs} |")
print("\nLeaf kernels by themselves (pc-attributed, all contracts):\n\n| kernel | leanvm | xmss | round-0 |\n|---|---:|---:|---:|")
for k in sorted(LS, key=lambda k: -LS[k]):
    if (k[0] in ("KoalaBearExt5.sol", "KoalaBearPackedField.sol", "KoalaBearExt5Shared.sol", "LeanVmUnchecked.sol", "-") or k[1] == "<file scope>") and LS[k] > 15000:
        r = R0.get(f"{k[0]}:{k[1]}"); print(f"| {k[0]}:{k[1]} | {LS[k]:,} | {XS.get(k,0):,} | {r[1]:,} |" if r else f"| {k[0]}:{k[1]} | {LS[k]:,} | {XS.get(k,0):,} | - |")
