# Per-statement split of groupWeightShared (selector part vs common-factor part) + prefix structure.
import os
W = "src/leanvm/LeanVmWhir.sol"
T = "src/leanvm/LeanVmTwoCommitmentExecution.sol"
KEY = "statement.point.length * 1000000 + statement.selectors.length * 1000 + (consecutive ? 1 : 0) + (statement.isNext ? 10 : 0)"
PROBES = [
    (W, "evaluateThreeGroupWeights", "for (uint256 group; group < 3; ++group) {\n            contribution", "gws enter", None),
    (W, "groupWeightShared", "uint256 count = statement.selectors.length;", "gws (loop/prev)", None),
    (W, "groupWeightShared", "contribution = EF.mulAdd(\n                runningGamma,", "gws A selectors [key]", KEY),
    (W, "groupWeightShared", "// count < 256 (required above), so k <= 7 < gammaSquares.length.", "gws B common+mulAdd [key]", KEY),
    (W, "finishThreeCommitments", "require(reduced.target ==", "gws exit", None),
    (T, "validateTwoCommitmentConfig", "uint256 sparkPrefixLength = padding + 1;", "padding [variables*1000+padding]", "variables * 1000 + padding"),
]
TEST = os.environ.get("PROBE_TEST", "testCompleteGroupedTerminal")
