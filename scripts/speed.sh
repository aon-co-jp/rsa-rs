#!/bin/bash
export PATH="$HOME/.cargo/bin:/usr/bin:/bin"
export CARGO_TARGET_DIR=$HOME/rsa-target
cd /mnt/f/rsa-rs/core && cargo test --release --offline --color never --test kat speed -- --ignored --nocapture 2>&1 | grep -E "RSA-|error|panicked"
openssl speed -seconds 3 rsa2048 2>/dev/null | tail -2
