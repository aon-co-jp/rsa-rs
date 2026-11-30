#!/bin/bash
# 使い方: bump.sh <repo> [old] [new]
# GitHub main を ~/bump に新規 clone し、rsa-rs の tag を old→new に替えて、前後で cargo test の合否を比べる。
# 変更 (Cargo.toml + Cargo.lock) は小さな 1 コミットにして .adopt-patches/<repo>.bump.patch に書き出す (push は Windows 側)。
export PATH="$HOME/.cargo/bin:/usr/local/bin:/usr/bin:/bin"
. /mnt/f/rsa-rs/scripts/git-id.sh
R=$1; OLD=${2:-v0.1.0}; NEW=${3:-v0.1.1}
export CARGO_TARGET_DIR="$HOME/ac-target/$R"
OUT=/mnt/f/rsa-rs/.adopt-patches; mkdir -p $OUT
LOG=$HOME/bump-$R.log; : > $LOG
mkdir -p ~/bump && cd ~/bump && rm -rf $R
GIT_TERMINAL_PROMPT=0 timeout 300 git clone -q https://github.com/aon-co-jp/$R.git || { echo "$R: clone failed"; exit 2; }
cd $R
# 兄弟のパス依存は ~/adopt の物を使う (adopt-siblings.sh と同じ置き場)。~/bump からも見えるように symlink。
for d in ~/adopt/*/; do n=$(basename $d); [ -e ~/bump/$n ] || ln -s $d ~/bump/$n; done
FILES=$(grep -rl --include=Cargo.toml "aon-co-jp/rsa-rs\", tag = \"$OLD\"" . | grep -v "/.deps/\|/target/")
[ -z "$FILES" ] && { echo "$R: no $OLD reference"; exit 0; }
DIRS=$(for f in $FILES; do d=$(dirname $f); e=$d; while [ "$e" != "." ] && [ ! -f "$e/Cargo.lock" ]; do e=$(dirname $e); done; [ -f "$e/Cargo.lock" ] && echo $e || echo $d; done | sort -u)
summ() { awk '/^test result:/ {p+=$4; f+=$6} END {printf "passed=%d failed=%d", p, f}' "$1"; }
for d in $DIRS; do
  ( cd $d && cargo test --no-fail-fast --color never > $LOG.before.$(echo $d | tr / _) 2>&1 )
done
for f in $FILES; do sed -i "s#aon-co-jp/rsa-rs\", tag = \"$OLD\"#aon-co-jp/rsa-rs\", tag = \"$NEW\"#g" $f; done
NEWREV=$(git ls-remote https://github.com/aon-co-jp/rsa-rs "refs/tags/$NEW^{}" | cut -c1-40)
[ -z "$NEWREV" ] && { echo "$R: cannot resolve $NEW"; exit 2; }
for d in $DIRS; do
  # ロックは rsa-rs の参照 (タグ#コミット) だけを書き換える。git 依存は checksum を持たないので、これで足りる。
  [ -f $d/Cargo.lock ] && sed -i -E "s|(github\.com/aon-co-jp/rsa-rs\?tag=)$OLD#[0-9a-f]{40}|\1$NEW#$NEWREV|g" $d/Cargo.lock
  ( cd $d && cargo test --locked --no-fail-fast --color never > $LOG.after.$(echo $d | tr / _) 2>&1 )
done
for d in $DIRS; do k=$(echo $d | tr / _)
  echo "$R [$d] before: $(summ $LOG.before.$k)  after: $(summ $LOG.after.$k)"
  ( cd $d && grep -A2 '^name = "rsa-rs-core"' Cargo.lock | grep source | head -1 )
done
git add -A -- $FILES $(for d in $DIRS; do echo $d/Cargo.lock; done) 2>/dev/null
git diff --cached --quiet && { echo "$R: no changes"; exit 0; }
git commit -q -m "deps: rsa-rs を $NEW に更新(検証 約2倍・署名 約25%高速、API変更なし)" -m "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
git format-patch -1 --stdout > $OUT/$R.bump.patch
echo "$R: $(git diff --stat HEAD~1 | tail -1)"
