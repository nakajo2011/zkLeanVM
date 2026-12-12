"""Count both sides of the verifier's data-dependent branches on valid proofs (gas container).

usage: python3 -I branches.py <work_dir> <calldata.bin>...   -> one JSON line per calldata, then totals

Copies verifier/ (sources of the CANDIDATE, i.e. the current tree) to <work_dir>, inserts probes that send
(site, outcome) pairs to forge's console (a STATICCALL, legal in view code; `pure` becomes `view` as in
tools/verifier-gas/probe.py), and runs one forge test that calls `verify` on each calldata. The probes change
gas and code layout only, never a value; a proof that the probed copy rejects is reported as such.
Sites (id: meaning of the outcome key):
  10 sampleBase: 1 = candidate >= p rejected, 0 = accepted
  11 sampleExt5Packed: 1 = a four-lane chunk held a rejected lane (slow path), 0 = chunk taken
  12 sampleExt5Packed slow path: 1 = single candidate rejected, 0 = accepted
  20 WHIR weights `inner == ONE` (1 = shortcut)       21 `common == ONE` (1 = shortcut)
  22 PackedPolynomial eq product `acc == ONE` (1 = shortcut, first factor)
  23 continuation weights eq cache: 0 = reused at an even distance, 1 = odd distance -> new cache,
     2 = first cache, 3 = round without base points
  24 statement weight with an empty point (1)          25 hornerFrom `acc == 0` start (1) vs acc != 0 (0)
  26 LogUp GKR top: padding fraction 0/1 skipped (1) vs combined (0)
  27 grouped LogUp `num == ONE` (1) vs general numerator (0)
  30 Merkle batch: number of duplicate query indices   31 number of sibling pairs among the leaves
  32 Merkle batch: number of queries (one event per opened batch)
  40 WHIR leaf fold width (16, 32 = table kernels; anything else = generic path)
"""
import json, re, shutil, subprocess, sys
from pathlib import Path

work = Path(sys.argv[1]); files = [str(Path(f).resolve()) for f in sys.argv[2:]]
src = Path(__file__).resolve().parent.parent.parent / "verifier"
if work.exists(): shutil.rmtree(work)
shutil.copytree(src, work, ignore=shutil.ignore_patterns("out", "out-deploy", "cache", "cache-deploy", "test", "script"), symlinks=True)
(work / "test").mkdir()
CONSOLE = "0x000000000000000000636F6e736F6c652e6c6f67"
YUL = "{ let m__ := mload(0x40) mstore(m__, shl(224, 0xf666715a)) mstore(add(m__, 4), %s) mstore(add(m__, 36), %s) pop(staticcall(gas(), " + CONSOLE + ", m__, 68, 0, 0)) }"
SOL = "assembly (\"memory-safe\") " + YUL + "\n"

# (file, exact snippet, replacement) — each snippet must occur exactly once.
EDITS = [
    ("src/transcript/KeccakChallenger.sol",
     "            if (value < KOALABEAR_MODULUS) {\n                return value;",
     "            { uint256 r__ = value < KOALABEAR_MODULUS ? 0 : 1; " + SOL % ("10", "r__") + " }\n            if (value < KOALABEAR_MODULUS) {\n                return value;"),
    ("src/transcript/KeccakChallenger.sol",
     "                            taken := 1\n                        }\n",
     "                            taken := 1\n                        }\n                        " + YUL % ("11", "iszero(taken)") + "\n"),
    ("src/transcript/KeccakChallenger.sol",
     "                    if lt(candidate, 0x7f000001) {\n                        lanes",
     "                    " + YUL % ("12", "iszero(lt(candidate, 0x7f000001))") + "\n                    if lt(candidate, 0x7f000001) {\n                        lanes"),
    ("src/leanvm/LeanVmWhir.sol",
     "                uint256 weighted = inner == ONE",
     "                { uint256 a__ = inner == ONE ? 1 : 0; uint256 b__ = common == ONE ? 1 : 0; " + SOL % ("20", "a__") + SOL % ("21", "b__") + " }\n                uint256 weighted = inner == ONE"),
    ("src/leanvm/LeanVmPackedPolynomial.sol",
     "            acc = acc == ONE ? a : Packed.mul(acc, a);",
     "            { uint256 a__ = acc == ONE ? 1 : 0; " + SOL % ("22", "a__") + " }\n            acc = acc == ONE ? a : Packed.mul(acc, a);"),
    ("src/leanvm/LeanVmWhir.sol",
     "            uint256[] memory roundPoint = Poly.slice(point, skipped, point.length - skipped);\n            if (",
     "            { uint256 c__ = constraints[i].basePoints.length == 0 ? 3 : (eqCache.length == 0 ? 2 : ((skipped - cacheSkipped) & 1)); " + SOL % ("23", "c__") + " }\n            uint256[] memory roundPoint = Poly.slice(point, skipped, point.length - skipped);\n            if ("),
    ("src/leanvm/LeanVmWhir.sol",
     "        if (statement.point.length == 0) return ONE;",
     "        { uint256 e__ = statement.point.length == 0 ? 1 : 0; " + SOL % ("24", "e__") + " }\n        if (statement.point.length == 0) return ONE;"),
    ("src/leanvm/LeanVmPolynomial.sol",
     "                if iszero(acc) {\n                    at := sub(at, 32)",
     "                " + YUL % ("25", "iszero(acc)") + "\n                if iszero(acc) {\n                    at := sub(at, 32)"),
    ("src/leanvm/LeanVmLogUp.sol",
     "            if (numerators[i] == 0 && denominators[i] == ONE) continue;",
     "            { uint256 p__ = (numerators[i] == 0 && denominators[i] == ONE) ? 1 : 0; " + SOL % ("26", "p__") + " }\n            if (numerators[i] == 0 && denominators[i] == ONE) continue;"),
    ("src/leanvm/LeanVmGroupedLogUp.sol",
     "                    numerator = numerator.mul(den).add(num == ONE ? denominator : num.mul(denominator));",
     "                    { uint256 o__ = num == ONE ? 1 : 0; " + SOL % ("27", "o__") + " }\n                    numerator = numerator.mul(den).add(num == ONE ? denominator : num.mul(denominator));"),
    ("src/leanvm/LeanVmMerkle.sol",
     "        uint256 count = indices.length;\n        require(count < 65536, \"MERKLE_INDEX\");",
     "        uint256 count = indices.length;\n        require(count < 65536, \"MERKLE_INDEX\");\n        { (uint256 d__, uint256 s__) = _probeIndices(indices); " + SOL % ("30", "d__") + SOL % ("31", "s__") + SOL % ("32", "count") + " }"),
    ("src/leanvm/LeanVmWhir.sol",
     "    ) private pure returns (uint256 value) {\n        if (width == 16) {",
     "    ) private pure returns (uint256 value) {\n        " + SOL % ("40", "width") + "        if (width == 16) {"),
]
PROBE_FN = '''
    /// @dev Branch probe helper: duplicates and leaf sibling pairs among the query indices.
    function _probeIndices(uint256[] memory indices) private pure returns (uint256 dups, uint256 sibs) {
        uint256 n = indices.length;
        uint256[] memory s = new uint256[](n);
        for (uint256 i; i < n; ++i) s[i] = indices[i];
        for (uint256 i = 1; i < n; ++i) {
            uint256 v = s[i]; uint256 j = i;
            while (j > 0 && s[j - 1] > v) { s[j] = s[j - 1]; --j; }
            s[j] = v;
        }
        for (uint256 i = 1; i < n; ++i) {
            if (s[i] == s[i - 1]) ++dups;
            else if (s[i] == s[i - 1] + 1 && s[i] & 1 == 1) ++sibs;
        }
    }

    function _sortedUnique('''

for f, old, new in EDITS:
    p = work / f; s = p.read_text()
    assert s.count(old) == 1, (f, old[:60], s.count(old))
    p.write_text(s.replace(old, new))
p = work / "src/leanvm/LeanVmMerkle.sol"; s = p.read_text()
p.write_text(s.replace("\n    function _sortedUnique(", PROBE_FN, 1))
for f in (work / "src").rglob("*.sol"):
    f.write_text(re.sub(r"\bpure\b", "view", f.read_text()))
toml = (work / "foundry.toml").read_text().replace('{ access = "read", path = "./testdata" }', '{ access = "read", path = "/" }')
(work / "foundry.toml").write_text(toml)
(work / "test/Branches.t.sol").write_text('''// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Test, console2 } from "forge-std/Test.sol";
import { LeanVmConstraints } from "../src/leanvm/LeanVmConstraints.sol";
import { LeanVmExecutionClaims } from "../src/leanvm/LeanVmExecutionClaims.sol";
import { LeanVmWhirRounds } from "../src/leanvm/LeanVmWhirRounds.sol";
import { LeanVmGroupedTerminalVerifier } from "../src/leanvm/LeanVmGroupedTerminalVerifier.sol";
import { ILeanVmExecutionClaims } from "../src/leanvm/ILeanVmTerminal.sol";
import { ILeanVmWhirRounds, ILeanVmConstraints } from "../src/leanvm/ILeanVmCallees.sol";

contract Branches is Test {
    function testBranches() public {
        LeanVmConstraints constraints = new LeanVmConstraints();
        address claims = address(new LeanVmExecutionClaims(ILeanVmConstraints(address(constraints))));
        address verifier = address(new LeanVmGroupedTerminalVerifier(
            ILeanVmExecutionClaims(claims), ILeanVmWhirRounds(address(new LeanVmWhirRounds()))));
        string[] memory files = vm.split(vm.envString("BRANCH_FILES"), ",");
        for (uint256 i; i < files.length; ++i) {
            console2.log(uint256(99), i);
            (bool ok,) = verifier.call(vm.readFileBinary(files[i]));
            console2.log(uint256(98), ok ? 1 : 0);
        }
    }
}
''')
import os
env = dict(os.environ, BRANCH_FILES=",".join(files))
r = subprocess.run(["forge", "test", "--offline", "--match-test", "testBranches", "-vv", "--gas-limit", "9000000000000000000"],
                   cwd=work, capture_output=True, text=True, env=env)
rows = [tuple(map(int, m.groups())) for m in (re.match(r"\s+(\d+)\s+(\d+)$", l) for l in r.stdout.splitlines()) if m]
if not rows:
    print(r.stdout[-4000:], r.stderr[-4000:]); sys.exit(1)
per = []; cur = None
for site, key in rows:
    if site == 99: cur = {"file": files[key], "counts": {}}; per.append(cur); continue
    if site == 98: cur["accepted"] = bool(key); continue
    if site in (30, 31, 32):  # magnitudes: sum and max
        c = cur["counts"].setdefault(str(site), {"events": 0, "sum": 0, "max": 0, "nonzero": 0})
        c["events"] += 1; c["sum"] += key; c["max"] = max(c["max"], key); c["nonzero"] += key > 0
    else:
        c = cur["counts"].setdefault(str(site), {}); c[str(key)] = c.get(str(key), 0) + 1
tot = {}
for p in per:
    print(json.dumps(p))
    for site, c in p["counts"].items():
        t = tot.setdefault(site, {})
        for k, v in c.items(): t[k] = max(t.get(k, 0), v) if k == "max" else t.get(k, 0) + v
print(json.dumps({"totals": tot, "proofs": len(per), "accepted": sum(p.get("accepted", False) for p in per)}))
