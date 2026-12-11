# Structural counts for probe_count.py: each probe logs a key; probe_count prints how often each (label, key) occurs.
import os
T = "src/leanvm/LeanVmTranscript.sol"
P = "src/leanvm/LeanVmPolynomial.sol"
M = "src/leanvm/LeanVmMerkle.sol"
K = "src/transcript/KeccakChallenger.sol"
PROBES = [
    (T, "checkPow", "if (bits != 0) {", "pow bits", "bits"),
    (T, "readBase", "uint256 start = state.offset;", "readBase count", "count"),
    (T, "readExtension", "uint256 fieldCount = count * 5;", "readExtension count", "count"),
    (T, "sample", "for (uint256 i; i < 5; ++i) {", "sample ext", None),
    (T, "sampleIndex", "return state.challenger.sampleBits(bits);", "sampleIndex bits", "bits"),
    (P, "sumcheck", "point = new uint256[](rounds);", "sumcheck rounds", "rounds"),
    (P, "sumcheck", "uint256[] memory coefficients = state.readExtension(transcript, degree + 1);", "sumcheck degree", "degree"),
    (P, "sumcheck", "uint256 sum = coefficients[0];", "sumcheck powBits", "powBits"),
    (M, "openBatch", "uint256 rowBytes = leafScalars * 4;", "batch queries", "indices.length"),
    (M, "openBatch", "uint256 rowBytes = leafScalars * 4;", "batch unique", "unique"),
    (M, "openBatch", "uint256 rowBytes = leafScalars * 4;", "batch leafScalars", "leafScalars"),
    (M, "openBatch", "uint256 rowBytes = leafScalars * 4;", "batch height", "height"),
    (M, "_openCanonicalBatch", 'require(live == 1 && nodes[0] == 0 && hashes[0] == expectedRoot, "MERKLE_ROOT");', "batch siblings", "(nextOffset - offset - unique * rowBytes) / 30"),
    (M, "openThreeBatches", "uint256 rowBytes = leafScalars * 4;", "three queries", "indices.length"),
    (M, "openThreeBatches", "uint256 rowBytes = leafScalars * 4;", "three unique", "unique"),
    (M, "openThreeBatches", "uint256 rowBytes = leafScalars * 4;", "three leafScalars", "leafScalars"),
    (M, "openThreeBatches", "uint256 rowBytes = leafScalars * 4;", "three height", "height"),
    (M, "openThreeBatches", "uint256 rowBytes = leafScalars * 4;", "three siblings/tree", "internalNodes + 1 - unique"),
    (K, "_flush", "bytes memory buffer = self.inputBuffer;", "keccak flush", None),
]
TEST = os.environ.get("PROBE_TEST", "testCompleteGroupedTerminal")
