# Round-3 structural counts for gas/profile/probe_count.py (key logged per call).
import os
W = "src/leanvm/LeanVmWhir.sol"
WW = "src/leanvm/LeanVmWhirWeight.sol"
WA = "src/leanvm/LeanVmWhirArithmetic.sol"
P = "src/leanvm/LeanVmPolynomial.sol"
PP = "src/leanvm/LeanVmPackedPolynomial.sol"
G = "src/leanvm/LeanVmGroupedLogUp.sol"
PROBES = [
    (W, "groupWeightShared", "contribution = EF.mulAdd(\n                runningGamma,", "gws stmt [pointLen*1e6+count*1e3+consecutive]", "statement.point.length * 1000000 + count * 1000 + (consecutive ? 1 : 0)"),
    (W, "groupWeightShared", "uint256 runningGamma = ONE;", "gws group [statements]", "statements.length"),
    (W, "sharedCommon", "if (index == context.commonCount) {", "sharedCommon [isNext*1000+len]", "(statement.isNext ? 1000 : 0) + claimPoint.length"),
    (W, "sharedCommon", "context.common[index].pointPointer = pointer;", "sharedCommon miss [len]", "claimPoint.length"),
    (W, "statementCommon", "if (statement.point.length == 0) return ONE;", "statementCommon [len]", "statement.point.length"),
    (W, "evaluateContinuationWeights", "if (constraints.basePoints.length != 0) {", "contW [basePoints*1000+statements]", "constraints.basePoints.length * 1000 + constraints.statements.length"),
    (WW, "rangeSum", "uint256 gammaPower = ONE;", "rangeSum [count*1000+depth]", "count * 1000 + depth"),
    (WW, "selector", "uint256 cached = count < cache.depth ? count : cache.depth;", "selector [count*100+cacheDepth]", "count * 100 + cache.depth"),
    (WA, "evaluateBaseEq", "uint256 current = x;", "evaluateBaseEq [variables]", "variables"),
    (WA, "prepareBaseEq", "uint256 pairs = variables / 2;", "prepareBaseEq [variables]", "variables"),
    (P, "hornerFrom", "if (values.length == 0) return acc;", "hornerFrom [len]", "values.length"),
    (P, "nextAndEq", "equality = ONE;", "nextAndEq [len]", "x.length"),
    (P, "coefficients", "uint256[] memory work = slice(values, 0, values.length);", "coefficients [vars]", "point.length"),
    (P, "expand", "point = new uint256[](count);", "expand [count]", "count"),
    (P, "hornerBaseAllEqual", "require(coefficients.length <= 1024", "hornerBaseAllEqual [coeffs*1000+points]", "coefficients.length * 1000 + points.length"),
    (PP, "eqPolynomial", 'require(p.length == q.length, "LEN");', "eqPolynomial [len]", "p.length"),
    (PP, "evaluateBaseHypercube", "uint256 size = evaluations.length;", "evaluateBaseHypercube [len]", "evaluations.length"),
    (PP, "eqTable", "out = new uint256[](uint256(1) << count);", "eqTable [count]", "count"),
    (G, "section", "uint256[] memory air;", "section [kind]", "kind"),
]
TEST = os.environ.get("PROBE_TEST", "testCompleteGroupedTerminal")
