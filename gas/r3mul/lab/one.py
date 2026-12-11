import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import labcore
for f in sys.argv[2:]:
    for cfg in ("frozen", "cand"):
        r = labcore.budget(open(f).read(), cfg, int(sys.argv[1]))
        print(os.path.basename(f), cfg, r.get("gas"), r.get("bytes"), r.get("cls"), "mods", r.get("mods_total"), r.get("error"))
