"""gas/audit/shape_fuzz.py restricted to the fields that shape the WHIR statements (selectors,
statement points, counts, depths): same arguments as shape_fuzz.py. Structured and random edits
are kept only for paths whose name matches KEEP; raw offset/length rewrites are kept as is."""
import re, sys
from pathlib import Path

KEEP = re.compile(r"programDimensions|secondary|Prefix|bytecodeLog|endingPc|variables|sparkPoint|liftPoint|"
                  r"sparkValue|liftValue|rootValue|firstFold|nextFold|finalRounds|openingsCodec")
src = (Path(__file__).resolve().parent.parent / "audit" / "shape_fuzz.py").read_text()
a = "def structured(tree):\n    for path, t in walk(tree):\n        if not path: continue\n"
b = "            if path and t[\"type\"] == \"uint256\": edits.append((\"leaf\", path))\n"
assert src.count(a) == 1 and src.count(b) == 1
src = src.replace(a, a + "        if not KEEP.search(name_at(path)): continue\n")
src = src.replace(b, "            if path and not KEEP.search(name_at(path)): continue\n" + b)
exec(compile(src, "shape_fuzz_stmt", "exec"), {"__name__": "__main__", "KEEP": KEEP})
