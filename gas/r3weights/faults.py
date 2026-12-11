# Fault injection for the round-3 initial-weights change: each fault is applied to src alone,
# test/r3weights must FAIL, and src is restored. Run in the gas container, cwd verifier/:
#   python3 -I ../gas/r3weights/faults.py
import subprocess, sys
from pathlib import Path

W = Path("src/leanvm/LeanVmWhir.sol")
G = Path("src/leanvm/LeanVmWhirWeight.sol")
FAULTS = [
    ("F1 gamma power off by one for the last (range) statement of a group", W,
     "                    runningGamma\n                );",
     "                    i + 1 == statements.length ? Packed.mul(runningGamma, gamma) : runningGamma\n                );"),
    ("F2 suffix table reused across different depths", W,
     "if eq(mload(add(node, 32)), depth) { break }", "break"),
    ("F3 range split alignment off by one", G,
     "while ((width << 1) <= count && (first & ((width << 1) - 1)) == 0) {\n                    width <<= 1;\n                    ++k;\n                }\n                uint256 weight = selector(",
     "while ((width << 1) <= count && (first & (width - 1)) == 0) {\n                    width <<= 1;\n                    ++k;\n                }\n                uint256 weight = selector("),
    ("F4 suffix table 'filled' overstated by one (stale entry read)", G,
     "_set9(table, 0, filled);", "_set9(table, 0, filled + 1);"),
    ("F5 suffix table extended one step short (power-of-two counts)", G,
     "for (uint256 k = filled + 1; (uint256(1) << k) <= count; ++k) {",
     "for (uint256 k = filled + 1; (uint256(1) << k) < count; ++k) {"),
    ("F6 running gamma not advanced after a range statement", W,
     "                runningGamma = nextGamma;\n", "\n"),
    ("F7 Horner first step takes the wrong selector", W,
     "context.selectorCache, point, statement.selectors[count - 1], depth\n                );",
     "context.selectorCache, point, statement.selectors[0], depth\n                );"),
    ("F8 ONE-skip returns ONE instead of the other operand", W,
     "? common\n", "? ONE\n"),
    ("F9 suffix weight skipped for width-2 blocks too", G,
     "if (k != 0) weight =", "if (k > 1) weight ="),
    ("F10 theta power advanced for the wrong group", W,
     "if (group != 2) thetaPower", "if (group != 1) thetaPower"),
]

orig = {W: W.read_text(), G: G.read_text()}
caught = 0
try:
    for name, f, old, new in FAULTS:
        text = orig[f]
        assert text.count(old) == 1, (name, text.count(old))
        f.write_text(text.replace(old, new))
        r = subprocess.run(["forge", "test", "--offline", "--match-path", "test/r3weights/*"],
                           capture_output=True, text=True)
        out = r.stdout + r.stderr
        failed = [l.strip() for l in out.splitlines() if l.strip().startswith("[FAIL")]
        ok = r.returncode != 0 and failed
        caught += bool(ok)
        print(("CAUGHT " if ok else "MISSED ") + name)
        for l in failed[:3]:
            print("    " + l[:150])
        if not failed and r.returncode != 0:
            print("    (build/other failure)\n" + out[-1500:])
        f.write_text(orig[f])
finally:
    for f, t in orig.items():
        f.write_text(t)
print(f"{caught}/{len(FAULTS)} faults caught")
sys.exit(0 if caught == len(FAULTS) else 1)
