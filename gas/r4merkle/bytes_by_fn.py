# bytes_by_fn.py <out-dir> : bytes of the WhirRounds runtime per (source file, function) via the source map
import json, re, sys, collections
from pathlib import Path
out = Path(sys.argv[1]); n = "LeanVmWhirRounds"; root = Path(".")
art = json.loads((out / f"{n}.sol/{n}.json").read_text())
cache = next(c for c in (json.loads(f.read_text()) for f in root.glob("*/solidity-files-cache.json")) if c["paths"]["artifacts"] == out.name)
bid = next(a["build_id"] for f in cache["files"].values() for v in f["artifacts"].values() for p in v.values() for a in p.values() if a["path"] == f"{n}.sol/{n}.json")
info = json.loads((out / f"build-info/{bid}.json").read_text())
paths = {int(k): v for k, v in info["source_id_to_path"].items()}
spans = {}
def fn_at(file, off):
    if file not in spans:
        t = (root / file).read_text(); o = []
        for m in re.finditer(r"\bfunction (\w+)\(", t):
            i = t.find("{", m.end()); d, j = 1, i + 1
            while d and j < len(t): d += (t[j] == "{") - (t[j] == "}"); j += 1
            o.append((m.start(), j, m.group(1)))
        spans[file] = o
    inner = [s for s in spans[file] if s[0] <= off < s[1]]
    return max(inner)[2] if inner else "<file>"
code = bytes.fromhex(art["deployedBytecode"]["object"][2:]); ins = []; pc = 0
while pc < len(code):
    op = code[pc]; k = op - 0x5f if 0x60 <= op <= 0x7f else 0; ins.append(1 + k); pc += 1 + k
cur = [0, 0, -1]; c = collections.Counter()
for i, e in enumerate(art["deployedBytecode"]["sourceMap"].split(";")):
    for j, f in enumerate(e.split(":")[:3]):
        if f: cur[j] = int(f)
    if i >= len(ins): break
    f = cur[2]; key = (paths.get(f, "-").split("/")[-1], fn_at(paths[f], cur[0]) if f in paths else "<gen>")
    c[key] += ins[i]
for k, v in sorted(c.items(), key=lambda x: -x[1]):
    if "Merkle" in k[0] or len(sys.argv) > 2: print(v, k)
print("total", len(code))
