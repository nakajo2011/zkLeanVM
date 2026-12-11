"""Fault injection for the round-3 kernel audit: for each fault, copy the minimal source closure of
verifier/test/R3MulAudit.t.sol to gas/profile/out/r3audit/<name>/verifier, apply ONE textual change to the real
src (or to the verbatim cube extract test/r3mul/R3Cube.sol for cube faults), run R3MulAuditTest (default scale)
and record which tests fail. usage (container, cwd verifier/): python3 -I ../gas/r3mul_audit/faults.py [name...]
Every fault must be caught except those marked equivalent (expected to pass: semantically identical mutants)."""
import json, re, shutil, subprocess, sys
from pathlib import Path

V = Path(".").resolve()
OUT = V.parent / "gas/profile/out/r3audit"
E, PF, POLY, CUBE = "src/field/KoalaBearExt5.sol", "src/field/KoalaBearPackedField.sol", "src/leanvm/LeanVmPolynomial.sol", "test/r3mul/R3Cube.sol"
# (name, file, anchor of the enclosing function, old, new, equivalent?)
FAULTS = [
    ("mul_c4_borrow_dropped", E, "function _mulPacked(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := shr(64, W)", False),
    ("mul_c4_carry_masked", E, "function _mulPacked(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := and(shr(64, W), 0xffffffffffffffff)", False),
    ("mul_c4_shift63", E, "function _mulPacked(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := sub(shr(63, W), shl(64, c2))", False),
    ("mul_c4_shift65", E, "function _mulPacked(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := sub(shr(64, W), shl(65, c2))", False),
    ("mul_W_shift63", E, "function _mulPacked(", "let W := add(odd, shr(64, even))", "let W := add(odd, shr(63, even))", False),
    ("mul_bias_lane4_plus1", E, "function _mulPacked(", "mod(add(sub(0x3f800000800000000, c7), c4), 0x7f000001)", "mod(add(sub(0x3f800000800000001, c7), c4), 0x7f000001)", False),
    ("mul_bias_lane0_minus1", E, "function _mulPacked(", "mod(add(sub(0x3f800000800000000, c8), add(c5, c0)), 0x7f000001)", "mod(add(sub(0x3f8000007ffffffff, c8), add(c5, c0)), 0x7f000001)", False),
    ("mul_lane3_mod_p_shl127", E, "function _mulPacked(", "0x7f00000100000000000000000000000000000000", "0x3f80000080000000000000000000000000000000", False),
    ("mul_lane3_mod_p_shl129", E, "function _mulPacked(", "0x7f00000100000000000000000000000000000000", "0xfe00000200000000000000000000000000000000", False),
    ("mul_lane3_n3_shl127", E, "function _mulPacked(", "shl(128, add(sub(0x3f800000800000000, c6), c8))", "shl(127, add(sub(0x3f800000800000000, c6), c8))", False),
    ("mul_lane3_cross_mask_wide", E, "function _mulPacked(", "and(0xffffffffffffffff00000000000000000000000000000000, cross)", "and(0xffffffffffffffffffffffffffffffff00000000000000000000000000000000, cross)", False),
    ("mul_cross_term_swapped", E, "function _mulPacked(", "let cross := add(mul(bo, ae), mul(be, ao))", "let cross := add(mul(bo, ae), mul(bo, ae))", False),
    ("mul_fold_sign_lane2_c5", E, "function _mulPacked(", "add(c2, sub(0x3f800000800000000, c5))", "add(c2, add(0x3f800000800000000, c5))", False),
    ("mul_fold_lane1_c5_for_c6", E, "function _mulPacked(", "shl(192, mod(add(c1, c6), 0x7f000001))", "shl(192, mod(add(c1, c5), 0x7f000001))", False),
    ("mulAdd_c4_borrow_dropped", E, "function mulAdd(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := shr(64, W)", False),
    ("mulAdd_addend_lane_misassigned", E, "function mulAdd(", "and(0x00000000ffffffff00000000ffffffff00000000000000000000000000000000, c)", "and(0x00000000ffffffff00000000ffffffff00000000000000000000000000000000, shl(32, c))", False),
    ("mulAdd_addend_lane0_dropped", E, "function mulAdd(", "add(shr(224, c), mul(shr(224, a), shr(224, b)))", "mul(shr(224, a), shr(224, b))", False),
    ("mulAdd_bias_lane2_plus1", E, "function mulAdd(", "add(c2, sub(0x3f800000800000000, c5))", "add(c2, sub(0x3f800000800000001, c5))", False),
    ("square_c4_borrow_dropped", E, "function _squarePacked(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := shr(64, W)", False),
    ("square_lane3_mod_shl129", E, "function _squarePacked(", "0x7f00000100000000000000000000000000000000", "0xfe00000200000000000000000000000000000000", False),
    ("eq_lane0_bias_minus1", PF, "function eq(", "0x3f8000008be800002", "0x3f8000008be800001", False),
    ("eq_lane0_bias_no_half", PF, "function eq(", "0x3f8000008be800002", "0x3f80000087f000001", False),
    ("eq_lane3_bias_plus1", PF, "function eq(", "shl(128, sub(add(c8, 0x3f80000087f000001), c6))", "shl(128, sub(add(c8, 0x3f80000087f000002), c6))", False),
    ("eq_lane3_s_mask_shift", PF, "function eq(", "and(shl(96, s), 0xffffffff00000000000000000000000000000000)", "and(shl(64, s), 0xffffffff00000000000000000000000000000000)", False),
    ("eq_lane1_2p_minus1", PF, "function eq(", "0xfe000002)", "0xfe000001)", False),
    ("eq_c4_borrow_dropped", PF, "function eq(", "sub(shr(64, W), shl(64, c2))", "shr(64, W)", False),
    ("horner_args_b_c_swapped", POLY, "function hornerFrom(", "acc := mulAdd(acc, x, mload(at))", "acc := mulAdd(acc, mload(at), x)", False),
    ("horner_args_a_b_swapped", POLY, "function hornerFrom(", "acc := mulAdd(acc, x, mload(at))", "acc := mulAdd(x, acc, mload(at))", True),
    ("horner_inline_c4_borrow_dropped", POLY, "function hornerFrom(", "let c4 := sub(shr(64, W), shl(64, c2))", "let c4 := shr(64, W)", False),
    ("horner_inline_bias_lane4_plus1", POLY, "function hornerFrom(", "shl(96, mod(add(sub(0x3f800000800000000, c7), c4), 0x7f000001))", "shl(96, mod(add(sub(0x3f800000800000001, c7), c4), 0x7f000001))", False),
    ("horner_zero_acc_branch_dropped", POLY, "function hornerFrom(", "if iszero(acc) {", "if 0 {", False),
    ("cube_sq_half_borrow_dropped", CUBE, "function cubeNew(", "sub(shr(64, W1), shl(64, c2a))", "shr(64, W1)", False),
    ("cube_mul_half_lane3_shl129", CUBE, "function cubeNew(", "0x7f00000100000000000000000000000000000000", "0xfe00000200000000000000000000000000000000", False),
    ("cube_so_lane_swap", CUBE, "function cubeNew(", "let X := add(mul(ao, se), mul(ae, so))", "let X := add(mul(ao, so), mul(ae, se))", False),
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

files = closure("test/R3MulAudit.t.sol")
want = set(sys.argv[1:])
results = []
for name, f, anchor, old, new, equiv in FAULTS:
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
    (d / f).write_text(apply(t, anchor, old, new))
    r = subprocess.run(["forge", "test", "--offline", "--match-contract", "R3MulAuditTest"], cwd=d, capture_output=True, text=True)
    fails = sorted(set(re.findall(r"\[FAIL[^\]]*\] (\w+)\(", r.stdout)))
    reasons = sorted(set(re.findall(r"\[FAIL: ([A-Z_]+)\]", r.stdout)))
    built = "Suite result" in r.stdout
    ok = built and ((not fails) if equiv else bool(fails))
    results.append({"fault": name, "equivalent": equiv, "built": built, "caught_by": len(fails), "reasons": reasons,
                    "first": fails[:4], "verdict": "OK" if ok else "PROBLEM"})
    print(json.dumps(results[-1]), flush=True)
    if not built: print(r.stdout[-2000:], r.stderr[-2000:])
print("SUMMARY", sum(r["verdict"] == "OK" for r in results), "/", len(results))
