FROM ghcr.io/foundry-rs/foundry:v1.10.1
USER root
RUN apt-get update -qq && apt-get install -y -qq python3 git && rm -rf /var/lib/apt/lists/*
USER foundry
# Pre-install the pinned solc so runs work offline.
RUN mkdir -p /tmp/w/src && cd /tmp/w && printf '[profile.default]\nsolc="0.8.28"\n' > foundry.toml && printf 'pragma solidity 0.8.28; contract A {}\n' > src/A.sol && forge build && rm -rf /tmp/w
WORKDIR /work/verifier
