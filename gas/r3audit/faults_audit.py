# Audit fault injection for the round-3 initial-weights change. Each fault is applied to src
# alone; the audit tests (test/r3audit, quick variants) and the author's tests (test/r3weights)
# are run separately so the report can say which suite caught it. src is restored afterwards.
# Run in the gas container, cwd verifier/:  python3 -I ../gas/r3audit/faults_audit.py
import subprocess, sys, importlib.util
from pathlib import Path

W = Path("src/leanvm/LeanVmWhir.sol")
G = Path("src/leanvm/LeanVmWhirWeight.sol")

spec = importlib.util.spec_from_file_location("author", "../gas/r3weights/faults.py")
AUTHOR = []
src = Path("../gas/r3weights/faults.py").read_text()
start = src.index("FAULTS = [")
end = src.index("]\n", start) + 1
ns = {"W": W, "G": G}
exec(src[start:end], ns)
AUTHOR = ns["FAULTS"]

NEW = [
    ("A1 table key collides for depths 2m, 2m+1", W,
     "if eq(mload(add(node, 32)), depth) { break }",
     "if eq(shr(1, mload(add(node, 32))), shr(1, depth)) { break }"),
    ("A2 ONE-compare on lane 0 only (accepts a non-ONE inner)", W,
     "uint256 weighted = inner == ONE", "uint256 weighted = (inner >> 224) == 1"),
    ("A3 ONE-compare on lane 0 only (accepts a non-ONE common)", W,
     ": (common == ONE ? inner", ": ((common >> 224) == 1 ? inner"),
    ("A4 exponent +1 only for blocks after an unaligned first block", G,
     "_get9(table, 1 + k));\n                sum = EF.mulAdd(gammaPower, weight, sum);\n                gammaPower = Packed.mul(gammaPower, _get8(gammaSquares, k));",
     "_get9(table, 1 + k));\n                sum = EF.mulAdd(gammaPower, weight, sum);\n                gammaPower = Packed.mul(gammaPower, _get8(gammaSquares, k));\n                if ((first & 1) == 1 && k == 0 && count > 1) gammaPower = Packed.mul(gammaPower, _get8(gammaSquares, 0));"),
    ("A5 fresh node claims filled = 7 (reads unwritten words)", W,
     "mstore(add(node, 64), 0)", "mstore(add(node, 64), 7)"),
    ("A6 filled not updated (equivalent mutant expected: recompute)", G,
     "_set9(table, 0, filled);", ""),
    ("A7 Horner start wrong for single-selector statements", W,
     "context.selectorCache, point, statement.selectors[count - 1], depth\n                );",
     "context.selectorCache, point, statement.selectors[count - 1], depth\n                );\n                if (count == 1) inner = Packed.mul(inner, gamma);"),
    ("A8 suffix table keyed by depth but stale gammaSquares (table filled with gamma^2 squares)", G,
     "_get9(table, k),\n                    EF.mulAdd(U.at(point, depth - k), EF.sub(_get8(gammaSquares, k - 1), ONE), ONE)",
     "_get9(table, k),\n                    EF.mulAdd(U.at(point, depth - k), EF.sub(_get8(gammaSquares, k), ONE), ONE)"),
    ("A9 width-1 skip also when k == 1", G,
     "if (k != 0) weight =", "if (k > 1) weight ="),
    ("A10 Horner over empty set yields ONE", W,
     "} else if (count != 0) {", "} else if (count == 0) { inner = ONE; } else {"),
    ("A11 theta power not advanced after group 0", W,
     "if (group != 2) thetaPower", "if (group == 1) thetaPower"),
]

SUITES = {
    "audit": ["--gas-limit", "9000000000000000000", "--match-path", "test/r3audit/*", "--match-test", "testOracle|testQuick"],
    "author": ["--match-path", "test/r3weights/*"],
}

orig = {W: W.read_text(), G: G.read_text()}
results = []
try:
    ONLY = sys.argv[1:]
    for name, f, old, new in AUTHOR + NEW:
        if ONLY and name.split()[0] not in ONLY: continue
        text = orig[f]
        assert text.count(old) == 1, (name, text.count(old))
        f.write_text(text.replace(old, new))
        caughtBy = []
        for sname, args in SUITES.items():
            r = subprocess.run(["forge", "test", "--offline", *args], capture_output=True, text=True)
            out = r.stdout + r.stderr
            failed = [l.strip() for l in out.splitlines() if l.strip().startswith("[FAIL")]
            if r.returncode != 0 and not failed:
                print("BUILD/OTHER FAILURE", name, out[-800:])
            if failed:
                caughtBy.append(sname + ":" + ",".join(sorted({l.split("]")[1].split("(")[0].strip() for l in failed}))[:120])
        print(("CAUGHT " if caughtBy else "MISSED ") + name + " | " + " ; ".join(caughtBy), flush=True)
        results.append((name, caughtBy))
        f.write_text(orig[f])
finally:
    for f, t in orig.items():
        f.write_text(t)
print(f"{sum(1 for _, c in results if c)}/{len(results)} faults caught")
