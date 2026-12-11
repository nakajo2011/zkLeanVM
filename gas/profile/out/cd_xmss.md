total 121,668 bytes, zero 11,168, nonzero 110,500, calldata gas 1,812,672

| section | bytes | zero | nonzero | gas |
|---|---:|---:|---:|---:|
| selector | 4 | 0 | 4 | 64 |
| head offsets (Program, Proof) | 64 | 61 | 3 | 292 |
| Program head offsets (root, fixed) | 64 | 60 | 4 | 304 |
| Program.liftedCapacity[8] | 256 | 224 | 32 | 1,408 |
| Config scalars+capacity | 352 | 315 | 37 | 1,852 |
| Config off whir | 32 | 30 | 2 | 152 |
| Whir.Config scalars | 192 | 187 | 5 | 828 |
| Whir.Config off rounds | 32 | 31 | 1 | 140 |
| Whir.Config finalRound+codec | 288 | 277 | 11 | 1,284 |
| Whir rounds (len + 8 words each) | 800 | 769 | 31 | 3,572 |
| Proof head (offsets, appRoot[8], values) | 480 | 379 | 101 | 3,132 |
| transcript length word | 32 | 30 | 2 | 152 |
| transcript data | 12,960 | 1,074 | 11,886 | 194,472 |
| transcript ABI tail padding | 0 | 0 | 0 | 0 |
| openings length word | 32 | 29 | 3 | 164 |
| openings data | 103,768 | 6,297 | 97,471 | 1,584,724 |
| openings ABI tail padding | 8 | 8 | 0 | 32 |
| sparkPoint length word | 32 | 31 | 1 | 140 |
| sparkPoint elements | 704 | 265 | 439 | 8,084 |
| liftPoint length word | 32 | 31 | 1 | 140 |
| liftPoint elements | 672 | 258 | 414 | 7,656 |
| other Program parts (TwoCommitmentConfig etc.) | 864 | 812 | 52 | 4,080 |

WHIR config: variables, firstFold, nextFold, commitmentOod, firstPow, finalRounds = [23, 5, 4, 1, 0, 6]
  round variables fold domainSize generator queries ood queryPow foldingPow: [18, 5, 67108864, 1213133211, 42, 1, 28, 0]
  round variables fold domainSize generator queries ood queryPow foldingPow: [14, 4, 33554432, 1213133211, 18, 1, 28, 0]
  round variables fold domainSize generator queries ood queryPow foldingPow: [10, 4, 16777216, 1364057261, 13, 1, 28, 0]
  final: [6, 4, 8388608, 339671193, 10, 1, 28, 0]

transcript: 12,960 bytes = 3,240 u32 slots; read via readBase/readExtension: 3,073 scalars + 167 block-padding slots = 12,960 bytes; zero bytes 1,074
  zero bytes by position within u32 (LE: 3 = most significant): {0: 265, 1: 269, 2: 264, 3: 276}

openings: 103,768 bytes; reconstructed from Merkle counts: 103,768 bytes (order assumed: three-batch first, then rounds)
  leaf rows: 29,248 bytes (5,997 zero); sibling digests: 74,520 bytes = 2,484 x 30 (300 zero)
  three u=42 siblings=615 leafScalars=32: leaves 5,376 B (1697 zero), siblings 18,450 B (83 zero)
  three u=42 siblings=615 leafScalars=32: leaves 5,376 B (30 zero), siblings 18,450 B (65 zero)
  three u=42 siblings=615 leafScalars=32: leaves 5,376 B (4204 zero), siblings 18,450 B (83 zero)
  batch u=18 siblings=281 leafScalars=80: leaves 5,760 B (37 zero), siblings 8,430 B (23 zero)
  batch u=13 siblings=205 leafScalars=80: leaves 4,160 B (21 zero), siblings 6,150 B (18 zero)
  batch u=10 siblings=153 leafScalars=80: leaves 3,200 B (8 zero), siblings 4,590 B (28 zero)
