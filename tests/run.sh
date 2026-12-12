#!/bin/sh
# saralib-std のテスト。リポジトリのルートで: COTTA=../cotta sh tests/run.sh
#   cotta を先に dune build しておく。
#   std/tests と core/tests のテストを、SARALIB をこのリポジトリにして動かす。std/ の直下は use なしで読まれ、ほかは各テストの先頭の use で読まれる。
#   - 1 行目の (* 出力: … *) と、stage0(isara)の出力が同じこと。
#   - 同じプログラムを sara2c で C にして、cc で動かした結果も同じこと(CC で変えられる。既定は cc)。
cd "$(dirname "$0")/.." || exit 2
COTTA=${COTTA:-../cotta}
ISARA=$COTTA/_build/default/stage0/isara.exe
S2C=$COTTA/_build/default/sara2c/sara2c.exe
CC=${CC:-cc}
[ -x "$ISARA" ] || { echo "isara がありません($ISARA)。cotta で dune build してください"; exit 2; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export SARALIB=$PWD
ok=0; bad=0
for f in std/tests/*.sara core/tests/*.sara; do
  name=$(basename "$f" .sara)
  cp "$f" "$TMP/$name.sara"
  want=$(head -1 "$f" | sed -n 's/^(\* 出力: \(.*\) \*)$/\1/p')
  got=$("$ISARA" "$TMP/$name.sara" 2>&1)
  if [ "$got" != "$want" ]; then
    bad=$((bad+1)); echo "FAIL $name"; echo "   期待: $want"; echo "   実際: $got"; continue
  fi
  if [ -x "$S2C" ] && command -v "$CC" >/dev/null 2>&1; then
    if "$S2C" "$TMP/$name.sara" -o "$TMP/$name.c" 2>"$TMP/ce" \
       && "$CC" -std=c2x -O2 "$TMP/$name.c" -o "$TMP/$name" 2>"$TMP/cc.err"; then
      cgot=$("$TMP/$name" 2>&1)
      if [ "$cgot" != "$want" ]; then
        bad=$((bad+1)); echo "FAIL [C] $name"; echo "   実際: $cgot"; continue
      fi
    else
      bad=$((bad+1)); echo "FAIL [C] $name: $(cat "$TMP/ce" "$TMP/cc.err" | head -3)"; continue
    fi
  fi
  ok=$((ok+1)); echo "ok   $name"
done
echo "$ok passed, $bad failed"
[ "$bad" = 0 ]
