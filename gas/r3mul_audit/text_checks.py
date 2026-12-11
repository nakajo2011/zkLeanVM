"""Textual identity checks for the round-3 audit (container, worktree root): python3 -I gas/r3mul_audit/text_checks.py
1. hornerFrom's inline Yul mulAdd == KoalaBearExt5.mulAdd assembly body (whitespace-normalised)
2. the two cubeE copies of LeanVmAirLinear.sol are identical, and equal R3Cube.cubeNew; both HEAD~1 copies equal R3Cube.cubeOld
3. test/r3mul/orig/* equal `git show HEAD~1:<src>` except the library-name / import lines"""
import re, subprocess
from pathlib import Path

def norm(s): return re.sub(r"\s+", " ", s).strip()
def block(src, start):
    j = src.index("{", start); d = 1; k = j + 1
    while d: d += (src[k] == "{") - (src[k] == "}"); k += 1
    return src[j + 1:k - 1]
def git(rev, path): return Path("gas/profile/out/r3audit/head1", path).read_text()  # git archive HEAD~1 export

E = Path("verifier/src/field/KoalaBearExt5.sol").read_text()
i = E.index("function mulAdd(uint256 a, uint256 b, uint256 c)")
lib = block(E, E.index('assembly ("memory-safe")', i))
POLY = Path("verifier/src/leanvm/LeanVmPolynomial.sol").read_text()
inl = block(POLY, POLY.index("function mulAdd(a, b, c) -> out"))
print("1 horner inline mulAdd == EF.mulAdd:", norm(inl) == norm(lib))

def cubes(src): return [block(src, m.start()) for m in re.finditer(r"function cubeE\(a\) -> out \{", src)]
new = cubes(Path("verifier/src/leanvm/LeanVmAirLinear.sol").read_text())
old = cubes(git("HEAD~1", "verifier/src/leanvm/LeanVmAirLinear.sol"))
R = Path("verifier/test/r3mul/R3Cube.sol").read_text()
rn = cubes(R[R.index("function cubeNew"):R.index("function cubeOld")])[0]
ro = cubes(R[R.index("function cubeOld"):])[0]
print("2 cube copies:", len(new), "new identical:", norm(new[0]) == norm(new[1]), "== R3Cube.cubeNew:", norm(new[0]) == norm(rn),
      "| HEAD~1 copies identical:", norm(old[0]) == norm(old[1]), "== R3Cube.cubeOld:", norm(old[0]) == norm(ro))

for o, s in (("KoalaBearExt5Orig", "field/KoalaBearExt5"), ("KoalaBearPackedFieldOrig", "field/KoalaBearPackedField"),
             ("LeanVmAirLinearOrig", "leanvm/LeanVmAirLinear")):
    a = git("HEAD~1", f"verifier/src/{s}.sol").splitlines()
    b = Path(f"verifier/test/r3mul/orig/{o}.sol").read_text().splitlines()
    diff = [(x, y) for x, y in zip(a, b) if x != y]
    ok = len(a) == len(b) and all(re.match(r"(import |library )", x) and re.match(r"(import |library )", y) for x, y in diff)
    print("3", o, "lines", len(a), len(b), "differing lines", len(diff), "only import/library lines:", ok)
