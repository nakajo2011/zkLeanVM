import os
W = "src/leanvm/LeanVmWhir.sol"
A = "uint256 count = statement.selectors.length;"
PROBES = [
    (W, "groupWeightShared", A, "ptr", "uint256(keccak256(abi.encode(statement.point))) % 1000000000000 * 1000000 + i"),
    (W, "groupWeightShared", A, "shape", "statement.point.length * 1000000 + statement.selectors.length * 1000 + (statement.isNext ? 10 : 0)"),
    (W, "groupWeightShared", A, "sel0", "statement.selectors.length == 0 ? 999999 : statement.selectors[0]"),
    (W, "groupWeightShared", A, "selLast", "statement.selectors.length == 0 ? 999999 : statement.selectors[statement.selectors.length-1]"),
    (W, "groupWeightShared", A, "pp", "uint256(keccak256(abi.encode(point))) % 1000000"),
    (W, "finishThreeCommitments", "uint256 thetaPower = ONE;", "ood", "initial.oodStatements.length * 1000 + (initial.oodStatements.length == 0 ? 0 : initial.oodStatements[0].point.length)"),
]
TEST = os.environ.get("PROBE_TEST", "testCompleteGroupedTerminal")
