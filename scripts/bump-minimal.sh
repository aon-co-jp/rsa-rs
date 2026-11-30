#!/bin/bash
# bump.sh のコミットを作り直し、Cargo.lock は rsa-rs の参照行だけを変える最小差分にする。
. /mnt/f/rsa-rs/scripts/git-id.sh
OUT=/mnt/f/rsa-rs/.adopt-patches
NEWREV=$(git ls-remote https://github.com/aon-co-jp/rsa-rs "refs/tags/v0.1.1^{}" | cut -c1-40)
for R in "$@"; do
  cd ~/bump/$R || continue
  git reset -q --soft HEAD~1
  for L in $(git diff --cached --name-only | grep Cargo.lock); do
    git reset -q HEAD -- $L; git checkout -q HEAD -- $L
    sed -i -E "s|(github\.com/aon-co-jp/rsa-rs\?tag=)v0\.1\.0#[0-9a-f]{40}|\1v0.1.1#$NEWREV|g" $L
    git add $L
  done
  git commit -q -m "deps: rsa-rs を v0.1.1 に更新(検証 約2倍・署名 約25%高速、API変更なし)" -m "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
  git format-patch -1 --stdout > $OUT/$R.bump.patch
  echo "$R: $(git diff --stat HEAD~1 | tail -1)"; git diff HEAD~1 | grep '^[-+][^-+]' | head -6
done
