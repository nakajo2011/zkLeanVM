import runpy
from pathlib import Path
d = runpy.run_path("/work/tools/verifier-gas/spec_all.py")
PROBES = d["PROBES"]
TEST = "testProverCalldata"
