W = "src/leanvm/LeanVmWhir.sol"
A = "uint256 count = statement.selectors.length;"
PROBES = [
    (W, "groupWeightShared", A, "RAW", 'GasProbe.mark("stmt", i); for (uint256 q; q < statement.point.length; ++q) GasProbe.mark("c", (statement.point[q] >> 224) * 1000 + q);'),
    (W, "evaluateThreeGroupWeights", "SharedWeights memory context;", "RAW", 'for (uint256 q; q < point.length; ++q) GasProbe.mark("P", (point[q] >> 224) * 1000 + q);'),
    (W, "finishThreeCommitments", "uint256 thetaPower = ONE;", "RAW", 'for (uint256 q; q < initial.oodStatements[0].point.length; ++q) GasProbe.mark("O", (initial.oodStatements[0].point[q] >> 224) * 1000 + q);'),
]
TEST = "testCompleteGroupedTerminal"
