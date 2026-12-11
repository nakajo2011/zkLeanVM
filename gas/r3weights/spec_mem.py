V = "src/leanvm/LeanVmGroupedTerminalVerifier.sol"
G = "src/leanvm/LeanVmGroupedExecution.sol"
W = "src/leanvm/LeanVmWhir.sol"
F = "GasProbe.free()"
PROBES = [
    (V, "verify", "Program memory program = pinned;", "m0 start", F),
    (V, "verify", "Grouped.Claimed memory claimed = claimProof();", "m1 after program", F),
    (V, "verify", "Execution.FixedProgramClaims memory claims", "m2 after claimProof", F),
    (G, "open", "Whir.Statement[][3] memory groups = buildStatements(", "m3 open", F),
    (G, "open", "Whir.TwoCommitmentInitial memory initial =", "m4 after build", F),
    (G, "open", "Whir.Reduced memory reduced = rounds.verify(", "m5 after begin", F),
    (G, "open", "Whir.finishThreeCommitments(initial, groups, reduced);", "m6 after call", F),
    (W, "finishThreeCommitments", "require(reduced.target ==", "m7 end finish", F),
    (W, "initializeThreeCommitments", "uint256[] memory crossValues", "i1 after diag", F),
    (W, "initializeThreeCommitments", "uint256[] memory oodPoints", "i2 after cross/pow", F),
    (W, "initializeThreeCommitments", "initial.oodStatements = new", "i3 after ood", F),
    (W, "initializeThreeCommitments", "state.duplex();\n        initial.theta", "i4 after oodStatements", F),
]
TEST = "testCompleteGroupedTerminal"
