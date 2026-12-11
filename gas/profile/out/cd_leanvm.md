total 101,956 bytes, zero 8,275, nonzero 93,681, calldata gas 1,531,996

| section | bytes | zero | nonzero | gas |
|---|---:|---:|---:|---:|
| selector | 4 | 0 | 4 | 64 |
| head offsets (Program, Proof) | 64 | 61 | 3 | 292 |
| Program head offsets (root, fixed) | 64 | 60 | 4 | 304 |
| Program.liftedCapacity[8] | 256 | 225 | 31 | 1,396 |
| Config scalars+capacity | 352 | 315 | 37 | 1,852 |
| Config off whir | 32 | 30 | 2 | 152 |
| Whir.Config scalars | 192 | 187 | 5 | 828 |
| Whir.Config off rounds | 32 | 31 | 1 | 140 |
| Whir.Config finalRound+codec | 288 | 277 | 11 | 1,284 |
| Whir rounds (len + 8 words each) | 800 | 768 | 32 | 3,584 |
| Proof head (offsets, appRoot[8], values) | 480 | 379 | 101 | 3,132 |
| transcript length word | 32 | 30 | 2 | 152 |
| transcript data | 13,088 | 1,136 | 11,952 | 195,776 |
| transcript ABI tail padding | 0 | 0 | 0 | 0 |
| openings length word | 32 | 29 | 3 | 164 |
| openings data | 83,930 | 3,342 | 80,588 | 1,302,776 |
| openings ABI tail padding | 6 | 6 | 0 | 24 |
| sparkPoint length word | 32 | 31 | 1 | 140 |
| sparkPoint elements | 704 | 268 | 436 | 8,048 |
| liftPoint length word | 32 | 31 | 1 | 140 |
| liftPoint elements | 672 | 256 | 416 | 7,680 |
| other Program parts (TwoCommitmentConfig etc.) | 864 | 813 | 51 | 4,068 |

WHIR config: variables, firstFold, nextFold, commitmentOod, firstPow, finalRounds = [23, 5, 4, 1, 0, 6]
  round variables fold domainSize generator queries ood queryPow foldingPow: [18, 5, 536870912, 1791270792, 25, 1, 28, 0]
  round variables fold domainSize generator queries ood queryPow foldingPow: [14, 4, 268435456, 1791270792, 15, 1, 28, 0]
  round variables fold domainSize generator queries ood queryPow foldingPow: [10, 4, 134217728, 1760025929, 12, 1, 25, 4]
  final: [6, 4, 67108864, 542991299, 10, 1, 23, 0]

transcript: 13,088 bytes = 3,272 u32 slots; read via readBase/readExtension: 3,077 scalars + 195 block-padding slots = 13,088 bytes; zero bytes 1,136
  zero bytes by position within u32 (LE: 3 = most significant): {0: 273, 1: 282, 2: 288, 3: 293}

openings: 83,930 bytes; reconstructed from Merkle counts: 83,930 bytes (order assumed: three-batch first, then rounds)
  leaf rows: 21,440 bytes (3,089 zero); sibling digests: 62,490 bytes = 2,083 x 30 (253 zero)
  three u=25 siblings=465 leafScalars=32: leaves 3,200 B (612 zero), siblings 13,950 B (59 zero)
  three u=25 siblings=465 leafScalars=32: leaves 3,200 B (14 zero), siblings 13,950 B (56 zero)
  three u=25 siblings=465 leafScalars=32: leaves 3,200 B (2404 zero), siblings 13,950 B (57 zero)
  batch u=15 siblings=279 leafScalars=80: leaves 4,800 B (25 zero), siblings 8,370 B (37 zero)
  batch u=12 siblings=224 leafScalars=80: leaves 3,840 B (19 zero), siblings 6,720 B (22 zero)
  batch u=10 siblings=185 leafScalars=80: leaves 3,200 B (15 zero), siblings 5,550 B (22 zero)
