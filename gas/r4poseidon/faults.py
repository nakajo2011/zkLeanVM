"""Fault injection for the round-4 Poseidon/nextAndEq change: for each fault, copy the source closure of
verifier/test/r4poseidon/R4Poseidon.t.sol to gas/profile/out/r4poseidon/<name>/verifier, apply the textual
change(s) to the real src, run R4PoseidonTest (default scale) and record which tests fail.
usage (container, cwd verifier/): python3 -I ../gas/r4poseidon/faults.py [name...]
Every fault must be caught by a structured (grid / boundary / extreme / valid-trace) test; RANDOM lists the
random-input tests. `bias_too_small_lane_c4` changes results only when a lane of T underflows (x_j = p-1 and
x_(j+8) = 0 in lane c4 of an MDS input), so it is expected to escape the random tests (`random` == []) and is
caught by the boundary-constructed MDS inputs only."""
import json, re, shutil, subprocess, sys
from pathlib import Path

V = Path(".").resolve()
OUT = V.parent / "gas/profile/out/r4poseidon"
LIN, POLY = "src/leanvm/LeanVmAirLinear.sol", "src/leanvm/LeanVmPolynomial.sol"
P = 0x7F000001

def lanes(positions, v):
    return hex(sum(v << k for k in positions))

OLD_POS, NEW_POS = (0, 64, 128, 170, 212), (0, 64, 128, 169, 212)
EQUIVALENT = {"bias_too_small_lane_c4"}
RANDOM = {"testFullRandom", "testFullRandom1", "testFullRandom2", "testFullRandom3", "testPartialAndMatrixRandom", "testAirVectorRandom", "testNextRandom"}

# (name, file, anchor of the enclosing function, [(old, new), ...])
FAULTS = [
    ("pack_one_mod_dropped", LIN, "function fullRoundPair(", [("shl(192, mod(shr(212, w), p))", "shl(192, shr(212, w))")]),
    ("mds_wrong_coefficient", LIN, "function fullRoundPair(", [("s := add(s, mul(66, mload(add(base, 64))))", "s := add(s, mul(65, mload(add(base, 64))))")]),
    ("mds_negative_coeff_sign", LIN, "function fullRoundPair(", [("n := add(n, mul(36, mload(add(base, 320))))", "n := add(n, mul(36, mload(add(base, 64))))")]),
    ("mds_wrap_copy_dropped", LIN, "function fullRoundPair(", [("mstore(add(dst, 1024), t)", "")]),
    ("mds_u_stored_once", LIN, "function fullRoundPair(", [("mstore(add(dst, 256), u)", "")]),
    ("halving_dropped", LIN, "function fullRoundPair(", [("w := shr(1, w)", "w := shr(0, w)")]),
    ("bias_lane1_off_by_p", LIN, "function fullRoundPair(", [
        ("let p273 := " + lanes(OLD_POS, 273 * P), "let p273 := " + hex(int(lanes(OLD_POS, 273 * P), 16) + (P << 212)))]),
    # one bit too narrow: c3 at bit 169 instead of 170, so lane c0 (bits 128..168) has 41 bits; S + N reaches
    # 1288 p > 2^41 only near the all-(p-1) corner
    ("lane_width_41_bits", LIN, "function fullRoundPair(", [
        ("shl(138, and(v, 0xffffffff00000000))", "shl(137, and(v, 0xffffffff00000000))"),
        ("mod(and(shr(170, w), lane), p)", "mod(and(shr(169, w), lane), p)"),
        ("let p273 := " + lanes(OLD_POS, 273 * P), "let p273 := " + lanes(NEW_POS, 273 * P)),
        ("let p48 := " + lanes(OLD_POS, P), "let p48 := " + lanes(NEW_POS, P))]),
    # T = b + (p - 2) - a in lane c4 (bit 0), compensated in p273: identical unless a - b = p - 1 (T = -1 borrows)
    ("bias_too_small_lane_c4", LIN, "function fullRoundPair(", [
        ("let p273 := " + lanes(OLD_POS, 273 * P), "let p273 := " + hex(int(lanes(OLD_POS, 273 * P), 16) - 273 * 2)),
        ("let p48 := " + lanes(OLD_POS, P), "let p48 := " + hex(int(lanes(OLD_POS, P), 16) - 2))]),
    ("full_round_count_1", LIN, "function fullRoundPair(", [("lt(round, 2)", "lt(round, 1)")]),
    ("partial_one_cube_skipped", LIN, "function partialRounds(", [
        ("mstore(add(cubes, shl(5, r)), cubeE(s0))", "mstore(add(cubes, shl(5, r)), xor(cubeE(s0), mul(eq(r, 7), xor(cubeE(s0), s0))))")]),
    ("partial_round_count_19", LIN, "function partialRounds(", [("lt(r, 20)", "lt(r, 19)")]),
    ("partial_v_off_by_one", LIN, "function partialRounds(", [("shl(2, sub(add(sparseV, shl(4, r)), 1))", "shl(2, add(sparseV, shl(4, r)))")]),
    ("partial_slot_count_14", LIN, "function partialRounds(", [("lt(slot, add(scratch, 1024))", "lt(slot, add(scratch, 960))")]),
    ("transform_unroll_offset", LIN, "function _transform(", [("add(rows, 12)", "add(rows, 8)")]),
    ("transform_column_count", LIN, "function _transform(", [("lt(src, add(scratch, 1024))", "lt(src, add(scratch, 768))")]),
    ("next_xy_swapped_roles", POLY, "function nextAndEq(", [("EF.add(xOnly, EF.sub(yi, xy))", "EF.add(xOnly, EF.sub(xi, xy))")]),
    ("next_sum_after_update", POLY, "function nextAndEq(", [(
        "out = EF.mulAdd(xOnly, EF.sub(out, equality), EF.sub(equality, next));\n            equality = next;",
        "equality = next;\n            out = EF.mulAdd(xOnly, EF.sub(out, equality), EF.sub(equality, next));")]),
    ("next_peel_x_for_y", POLY, "function nextAndEq(", [("out = EF.sub(y0, product);", "out = EF.sub(x0, product);")]),
    ("next_coordinate0_twice", POLY, "function nextAndEq(", [("for (uint256 i = 1; i < x.length;)", "for (uint256 i; i < x.length;)")]),
    ("next_product_reduction_dropped", POLY, "function nextAndEq(", [("product = Packed.mul(product, xy);", "product = EF.add(product, xy);")]),
]

def closure(start):
    seen, todo = set(), [start]
    while todo:
        f = todo.pop()
        if f in seen: continue
        seen.add(f)
        for m in re.finditer(r'^import[^"]*"([^"]+)"', (V / f).read_text(), re.M):
            if m.group(1).startswith("forge-std"): continue
            todo.append(str((V / f).parent.joinpath(m.group(1)).resolve().relative_to(V)))
    return seen

def apply(text, anchor, old, new):
    i = text.index(anchor)
    j = text.find("\n    function ", i + len(anchor))
    j = len(text) if j < 0 else j
    body = text[i:j]
    assert body.count(old) == 1, (anchor, old, body.count(old))
    return text[:i] + body.replace(old, new) + text[j:]

files = closure("test/r4poseidon/R4Poseidon.t.sol")
want = set(sys.argv[1:])
results = []
for name, f, anchor, edits in FAULTS:
    if want and name not in want: continue
    d = OUT / name / "verifier"
    if d.exists(): shutil.rmtree(d)
    d.mkdir(parents=True)
    for x in ("foundry.toml", "remappings.txt"): shutil.copy(V / x, d / x)
    (d / "lib").symlink_to(V / "lib")
    for x in files:
        (d / x).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(V / x, d / x)
    t = (d / f).read_text()
    for old, new in edits: t = apply(t, anchor, old, new)
    (d / f).write_text(t)
    r = subprocess.run(["forge", "test", "--offline", "--match-contract", "R4PoseidonTest",
                        "--gas-limit", "9000000000000000000"], cwd=d, capture_output=True, text=True)
    fails = sorted(set(re.findall(r"\[FAIL[^\]]*\] (\w+)\(", r.stdout)))
    reasons = sorted(set(re.findall(r"\[FAIL: ([A-Za-z0-9_ ]+)\]", r.stdout)))
    built = "Suite result" in r.stdout
    structured = [x for x in fails if x not in RANDOM]
    ok = built and ((not fails) if name in EQUIVALENT else bool(structured))
    results.append({"fault": name, "built": built, "caught_by": len(fails), "structured": len(structured),
                    "random": sorted(set(fails) & RANDOM), "reasons": reasons, "first": fails[:5],
                    "verdict": "OK" if ok else "PROBLEM"})
    print(json.dumps(results[-1]), flush=True)
    if not built: print(r.stdout[-2000:], r.stderr[-2000:])
print("SUMMARY", sum(r["verdict"] == "OK" for r in results), "/", len(results))
