#!/bin/bash
export PATH="$HOME/.cargo/bin:/usr/bin:/bin"
export CARGO_TARGET_DIR=$HOME/rsa-target
cd /mnt/f/rsa-rs/core && cargo test --release --offline --color never --test timing -- --ignored --nocapture 2>&1 | grep -viE "^\s*(Compiling|Finished|Running)" | tail -12
