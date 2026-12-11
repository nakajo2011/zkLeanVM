"""Per-call-site counts of the ext5 kernels from jumps.py output (measurement only).
usage (cwd verifier/): python3 -I callsites.py jumps.json out-deploy <project_root>
A kernel entry is a JUMPDEST whose source location lies in a kernel function and that is reached by a JUMP from a pc
whose location lies outside it; the JUMP's own source location is the call site."""
import collections, json, re, sys
from pathlib import Path
J = json.load(open(sys.argv[1])); out = Path(sys.argv[2]); root = Path(sys.argv[3])
KERNELS = {("KoalaBearExt5.sol", f) for f in ("_mulPacked", "mulAdd", "_squarePacked", "_scalarMul", "mul", "square", "mulBase")} | {("KoalaBearPackedField.sol", "eq"), ("KoalaBearPackedField.sol", "mul")}
cache = next(c for c in (json.loads(f.read_text()) for f in root.glob("*/solidity-files-cache.json")) if c["paths"]["artifacts"] == out.name)
build = {a["path"]: a["build_id"] for f in cache["files"].values() for v in f["artifacts"].values() for p in v.values() for a in p.values()}
spans = {}
def fn_at(file, off):
    if file not in spans:
        t = (root / file).read_text(); o = []
        for m in re.finditer(r"\bfunction (\w+)\(", t):
            i = t.find("{", m.end()); d, j = 1, i + 1
            while d and j < len(t): d += (t[j] == "{") - (t[j] == "}"); j += 1
            o.append((m.start(), j, m.group(1)))
        spans[file] = (t, o)
    t, o = spans[file]; inner = [s for s in o if s[0] <= off < s[1]]
    return (max(inner)[2] if inner else "<file scope>"), t.count("\n", 0, off) + 1, t[off:off + 70].replace("\n", " ")
res = collections.Counter(); bykernel = collections.Counter()
for name, addr in J["address"].items():
    art = json.loads((out / f"{name}.sol/{name}.json").read_text())
    info = json.loads((out / f"build-info/{build[f'{name}.sol/{name}.json']}.json").read_text())
    paths = {int(k): v for k, v in info["source_id_to_path"].items()}
    code = bytes.fromhex(art["deployedBytecode"]["object"][2:]); ins, pci, pc = [], {}, 0
    while pc < len(code):
        op = code[pc]; k = op - 0x5f if 0x60 <= op <= 0x7f else 0; pci[pc] = len(ins); ins.append((pc, op)); pc += 1 + k
    sm, cur = [], [0, 0, -1]
    for e in art["deployedBytecode"]["sourceMap"].split(";"):
        for i, f in enumerate(e.split(":")[:3]):
            if f: cur[i] = int(f)
        sm.append(tuple(cur))
    def loc(pc):
        i = pci[pc]
        while i + 1 < len(ins) and 0x5f <= ins[i][1] <= 0x7f: i += 1
        s, l, f = sm[i] if i < len(sm) else (0, 0, -1)
        if f not in paths: return ("-", "<generated>", 0, "")
        fn, line, snip = fn_at(paths[f], s); return (paths[f].split("/")[-1], fn, line, snip)
    for key, c in J["j"].items():
        a, p, d = key.split(":")
        if a.lower() != addr.lower(): continue
        p, d = int(p), int(d)
        if code[p] != 0x56 or d not in pci: continue
        dl = loc(d); sl = loc(p)
        if (dl[0], dl[1]) in KERNELS and (sl[0], sl[1]) != (dl[0], dl[1]) and not sl[0].startswith("KoalaBear"):
            res[(name.replace("LeanVm", ""), dl[1], sl[0], sl[2], sl[1], sl[3])] += c; bykernel[(name, dl[1])] += c
for k, v in sorted(bykernel.items()): print("KERNEL", k, v)
for k, c in sorted(res.items(), key=lambda x: -x[1]):
    print(f"{c:6d} {k[0][:12]:12s} {k[1]:12s} {k[2]}:{k[3]} {k[4]} `{k[5]}`")
