"""Side-by-side top-N table from two profile.py outputs. usage: top.py a.txt b.txt N"""
import re, sys
def parse(p):
    d = {}; tot = None
    for l in open(p):
        m = re.match(r"[\d,]+ steps, ([\d,]+) gas traced", l)
        if m: tot = int(m.group(1).replace(",", ""))
        m = re.match(r"\s*([\d,]+)\s+([\d.]+)%\s+([\d,]+)\s+([\d,]+)\s+([\d,]+)\s+spill\s+([\d,]+)\s+(\S+)$", l)
        if m: d[m.group(7)] = [int(x.replace(",", "")) for x in (m.group(1), m.group(3), m.group(4), m.group(5), m.group(6))]
    return d, tot
a, ta = parse(sys.argv[1]); b, tb = parse(sys.argv[2]); n = int(sys.argv[3])
print("| # | file:function | leanvm total | % | own | glue | field | xmss total | % |\n|---:|---|---:|---:|---:|---:|---:|---:|---:|")
for i, (k, v) in enumerate(sorted(a.items(), key=lambda x: -x[1][0])[:n], 1):
    w = b.get(k, [0] * 5)
    print(f"| {i} | {k} | {v[0]:,} | {100*v[0]/ta:.1f} | {v[1]:,} | {v[2]:,} | {v[3]:,} | {w[0]:,} | {100*w[0]/tb:.1f} |")
