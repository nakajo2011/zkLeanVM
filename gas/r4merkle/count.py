# count occurrences of the walk's keccak-site signature (PUSH1 0x41 ... KECCAK256) in WhirRounds runtime
import json,sys
o=json.load(open(sys.argv[1]))["deployedBytecode"]["object"][2:]
c=bytes.fromhex(o); pc=0; n=0; ops=[]
while pc<len(c):
    op=c[pc]; k=op-0x5f if 0x60<=op<=0x7f else 0
    ops.append((pc,op,c[pc+1:pc+1+k])); pc+=1+k
for i,(pc,op,im) in enumerate(ops):
    if op==0x20 and i>=2 and ops[i-2][1]==0x60 and ops[i-2][2]==b'\x41': n+=1; print("keccak65 at",pc)
print("count",n)
