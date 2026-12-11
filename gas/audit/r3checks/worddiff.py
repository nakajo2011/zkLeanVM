"""Print the 32-byte words where a mutated evaluate() calldata differs from its valid source.
usage: worddiff.py <file with 'data: 0x..' and 'valid: 0x..' lines>"""
import sys
d = {}
for line in open(sys.argv[1]):
    k, v = line.strip().split(': ', 1); d[k] = bytes.fromhex(v[2:])
a, b = d['valid'], d['data']
print('len valid', len(a), 'len data', len(b))
for i in range(0, max(len(a), len(b)) - 4, 32):
    x, y = a[4 + i:36 + i], b[4 + i:36 + i]
    if x != y: print('word', i // 32, 'valid', x.hex(), '\n         data ', y.hex())
