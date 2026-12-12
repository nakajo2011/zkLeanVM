"""Fault injection for the audit of 5da1624: the author's 21 faults (gas/r4poseidon/faults.py) plus the
auditor's, each applied to a scratch copy of the source closure of test/r4audit/R4Audit.t.sol, then
R4AuditTest (default scale) is run; a fault is caught if any test fails. Expected survivors (EQUIVALENT)
are proven equivalent in the report.
usage (container, cwd verifier/): python3 -I ../gas/r4audit/faults.py [name...]"""
import json, os, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

_src = (Path(__file__).resolve().parents[1] / "r4poseidon/faults.py").read_text()
exec(_src[_src.index("V = Path"):_src.index("def closure")])          # author's FAULTS, lanes, LIN, POLY
exec(_src[_src.index("def closure"):_src.index("files = closure")])    # closure(), apply()
OUT = V.parent / "gas/profile/out/r4audit-faults"
AUTHOR = [f[0] for f in FAULTS]
# The author's partial_round_count_19 (lt(r, 19)) does not compile in this test's closure (stack too deep);
# the same fault with a runtime bound (19 for every real call, firstRow != 0) is used instead.
FAULTS = [f if f[0] != "partial_round_count_19" else (f[0], f[1], f[2], [("lt(r, 20)", "lt(r, sub(20, gt(firstRow, 0)))")])
          for f in FAULTS]
# Halving the sum and the bias separately is EXACT: per lane floor((2y + B)/2) - floor(B/2) = y, and the low bit
# each odd lane shifts into the lane below is the same in both words, so it cancels (likewise S + 273p and N have
# equal parity per lane). Proven equivalent; kept to document it. A_halving_split is the non-equivalent variant.
EQUIVALENT = set(EQUIVALENT) | {"A_halving_before_bias"}
P273 = "let p273 := " + lanes(OLD_POS, 273 * P)
MINE = [
    ("A_bias_272p", LIN, "function fullRoundPair(", [(P273, "let p273 := " + lanes(OLD_POS, 272 * P))]),
    ("A_halving_split", LIN, "function fullRoundPair(", [
        ("w := shr(1, w)", "w := w"),
        ("mstore(dst, pack(sub(add(s, n), p273)))", "mstore(dst, pack(sub(add(shr(1, s), shr(1, n)), shr(1, p273))))"),
        ("mstore(add(dst, 256), pack(sub(add(s, p273), n)))", "mstore(add(dst, 256), pack(sub(add(shr(1, s), shr(1, p273)), shr(1, n))))")]),
    ("A_bias_274p", LIN, "function fullRoundPair(", [(P273, "let p273 := " + lanes(OLD_POS, 274 * P))]),
    ("A_c3_lane_one_bit_high", LIN, "function fullRoundPair(", [("shl(138, and(v, 0xffffffff00000000))", "shl(139, and(v, 0xffffffff00000000))")]),
    ("A_halving_before_bias", LIN, "function fullRoundPair(", [
        ("w := shr(1, w)", "w := w"),
        ("mstore(dst, pack(sub(add(s, n), p273)))", "mstore(dst, pack(sub(shr(1, add(s, n)), shr(1, p273))))"),
        ("mstore(add(dst, 256), pack(sub(add(s, p273), n)))", "mstore(add(dst, 256), pack(sub(shr(1, add(s, p273)), shr(1, n))))")]),
    ("A_negacyclic_sign_index3", LIN, "function fullRoundPair(", [
        ("mstore(add(dst, 768), sub(add(a, p48), b))", "mstore(add(dst, 768), xor(sub(add(a, p48), b), mul(eq(j, 3), xor(sub(add(a, p48), b), t))))")]),
    ("A_coeff_swap_cyclic_negacyclic", LIN, "function fullRoundPair(", [
        ("let s := add(mul(102, mload(base))", "let s := add(mul(100, mload(base))"),
        ("let n := add(mul(100, mload(base))", "let n := add(mul(102, mload(base))")]),
    ("A_transform_last_element_skipped", LIN, "function _transform(", [
        ("a := add(a, mul(scalar, mload(add(src, 192))))", "a := add(a, mul(mul(scalar, lt(src, add(scratch, 768))), mload(add(src, 192))))")]),
    ("A_partial_last_slot_v_skipped", LIN, "function partialRounds(", [
        ("w := shr(224, mload(add(vrow, k)))", "w := mul(shr(224, mload(add(vrow, k))), lt(k, 60))")]),
    ("A_next_eq_prime_used_early", POLY, "function nextAndEq(", [("EF.sub(out, equality), EF.sub(equality, next)", "EF.sub(out, next), EF.sub(equality, next)")]),
    ("A_next_peel_eq_xx", POLY, "function nextAndEq(", [("equality = Packed.eq(x0, y0);", "equality = Packed.eq(x0, x0);")]),
]
ALL = FAULTS + MINE
files = closure("test/r4audit/R4Audit.t.sol")
want = set(sys.argv[1:])

def run(fault):
    name, f, anchor, edits = fault
    d = OUT / name / "verifier"
    if d.exists(): shutil.rmtree(d)
    d.mkdir(parents=True)
    for x in ("foundry.toml", "remappings.txt"): shutil.copy(V / x, d / x)
    (d / "lib").symlink_to(V / "lib")
    for x in files:
        (d / x).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(V / x, d / x)
    for x in ("test/r4audit/sweep.hex", "test/r4audit/struct.hex"): shutil.copy(V / x, d / x)
    t = (d / f).read_text()
    for old, new in edits: t = apply(t, anchor, old, new)
    (d / f).write_text(t)
    r = subprocess.run(["forge", "test", "--offline", "--ffi", "--match-contract", "R4AuditTest", "--gas-limit",
                        "9000000000000000000"], cwd=d, capture_output=True, text=True,
                       env=dict(os.environ, R4A_VEC="1"))
    fails = sorted(set(re.findall(r"\[FAIL[^\]]*\] (\w+)\(", r.stdout)))
    built = "Suite result" in r.stdout
    caught = built and bool(fails)
    ok = built and ((not fails) if name in EQUIVALENT else caught)
    res = {"fault": name, "origin": "author" if name in AUTHOR else "auditor", "built": built,
           "caught_by": fails, "verdict": "OK" if ok else "PROBLEM"}
    if not built: res["log"] = (r.stdout + r.stderr)[-1500:]
    shutil.rmtree(OUT / name, ignore_errors=True)
    print(json.dumps(res), flush=True)
    return res

sel = [x for x in ALL if not want or x[0] in want]
with ThreadPoolExecutor(4) as ex:
    results = list(ex.map(run, sel))
print("SUMMARY", sum(r["verdict"] == "OK" for r in results), "/", len(results))
