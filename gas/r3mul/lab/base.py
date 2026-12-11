import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import labcore, yuleval
for f, kind, n in (("k_orig.yul", "mul", 2), ("k_orig_square.yul", "square", 1), ("k_orig_muladd.yul", "muladd", 3), ("k_orig_eq.yul", "eq", 2)):
    body = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f)).read()
    for cfg in ("frozen", "cand"):
        r = labcore.budget(body, cfg, n); print(f, cfg, r.get("gas"), r.get("bytes"), r.get("cls"), r.get("mods_total"), r.get("error"))
    print("  ref check", yuleval.check(body, kind, 300))
