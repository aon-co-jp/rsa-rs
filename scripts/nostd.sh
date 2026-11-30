#!/bin/bash
export PATH="$HOME/.cargo/bin:/usr/bin:/bin"
export CARGO_TARGET_DIR=$HOME/rsa-target
cd /mnt/f/rsa-rs/core && cargo check --offline --color never --no-default-features 2>&1 | tail -2
cargo test --release --offline --color never --test kat 2>&1 | grep -E "test result|FAILED|panicked"
