#!/bin/bash
export PATH="$HOME/.cargo/bin:/usr/bin:/bin"
export CARGO_TARGET_DIR=$HOME/rsa-target
cd /mnt/f/rsa-rs/core
for run in 1 2; do
echo "== cache ON run $run"; cargo test --release --offline --color never --test timing -- --ignored --nocapture 2>&1 | grep "t(raw)"
echo "== cache OFF run $run"; cargo test --release --offline --color never --no-default-features --features os-rng --test timing -- --ignored --nocapture 2>&1 | grep "t(raw)"
done
