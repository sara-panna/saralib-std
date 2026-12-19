#!/bin/sh
# sara2wasip3 のテスト。リポジトリのルートで: COTTA=../cotta sh sara2wasip3/tests/run.sh
#   cotta を先に dune build しておく。wasm-tools と wasmtime(WASI 0.3 が既定で動く 46 以上)も要る。
#
#   どのプログラムも、isara で動かした結果と、sara2wasip3 でコンポーネントにして wasmtime で動かした結果を比べる
#   (標準出力、標準エラー出力、終了コード)。
#   - sara2wasip3/tests/*.sara: sara2wasip3 の側から狙ったテスト。1 行目に (* 出力: … *) があれば、isara の出力そのものもそれと同じこと。
#   - sara2go/tests/*.sara(sara2go の側のテストも、同じ意味で動くはず)
#   - cotta の sara2c/tests/*.sara も、あれば同じに流す(CORPUS=0 で飛ばす)。utf8.sara は、不正な UTF-8 のバイトを
#     文字列に入れたテストで、sara の文字列は妥当な UTF-8 という約束の外なので飛ばす。
#   - sara2go/tests/errors/*.sara: コンパイルエラー(フロントエンドは sara2go と同じ)。1 行目の (* 期待: N行目 *) の行で、
#     isara も sara2wasip3 も終了コード 1 で止まり、標準エラー出力が「コンパイルエラー: N行目: 」で始まること。

cd "$(dirname "$0")/../.." || exit 2
export SARALIB=$PWD
COTTA=${COTTA:-../cotta}
ISARA=${ISARA:-$COTTA/_build/default/stage0/isara.exe}
WASMTIME=${WASMTIME:-wasmtime}
# 末尾でない呼び出しの深さは 100 万まで数える(runtime.wat の $enter)。そこまで Wasm のスタックが足りるように広げる
RUN_FLAGS=${RUN_FLAGS:--W max-wasm-stack=1073741824,async-stack-size=1090519040}
S2W="sh sara2wasip3/sara2wasip3.sh"
[ -x "$ISARA" ] || { echo "isara がありません($ISARA)。cotta で dune build してください"; exit 2; }
command -v "$WASMTIME" >/dev/null 2>&1 || { echo "wasmtime がありません"; exit 2; }
command -v "${WASM_TOOLS:-wasm-tools}" >/dev/null 2>&1 || { echo "wasm-tools がありません"; exit 2; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ok=0; bad=0

# 1 本を比べる。引数: 表示名 ファイル 固定の出力を確かめるか(1 か 0)
check() {
  name=$1; f=$2; pin=$3
  "$ISARA" "$f" > "$TMP/want.out" 2> "$TMP/want.err"; want_code=$?
  if [ "$pin" = 1 ]; then
    pinned=$(head -n 1 "$f" | sed -n 's/^(\* 出力: \(.*\) \*)$/\1/p')
    if [ -n "$pinned" ] && [ "$pinned" != "$(cat "$TMP/want.out")" ]; then
      echo "FAIL $name: isara の出力が 1 行目の (* 出力: … *) と違います"
      echo "   期待: $pinned"; echo "   実際: $(cat "$TMP/want.out")"
      bad=$((bad+1)); return
    fi
  fi
  rm -f "$TMP/p.wasm"
  if ! $S2W "$f" -o "$TMP/p.wasm" 2> "$TMP/c.err"; then
    echo "FAIL $name: sara2wasip3 が失敗: $(head -n 3 "$TMP/c.err")"; bad=$((bad+1)); return
  fi
  # shellcheck disable=SC2086
  "$WASMTIME" run $RUN_FLAGS "$TMP/p.wasm" > "$TMP/got.out" 2> "$TMP/got.err"; got_code=$?
  if cmp -s "$TMP/want.out" "$TMP/got.out" && cmp -s "$TMP/want.err" "$TMP/got.err" && [ "$want_code" = "$got_code" ]; then
    ok=$((ok+1)); echo "ok   $name"
  else
    bad=$((bad+1)); echo "FAIL $name"
    echo "   isara:    out='$(head -c 300 "$TMP/want.out")' err='$(head -n 2 "$TMP/want.err")' code=$want_code"
    echo "   wasmtime: out='$(head -c 300 "$TMP/got.out")' err='$(head -n 4 "$TMP/got.err")' code=$got_code"
  fi
}

# コンパイルエラー 1 本。1 行目の (* 期待: N行目 *) の N が、どちらの報告にもあること
check_error() {
  name=$1; f=$2
  line=$(head -n 1 "$f" | sed -n 's/^(\* 期待: \([0-9]*\)行目 \*)$/\1/p')
  [ -n "$line" ] || { echo "FAIL $name: 1 行目に (* 期待: N行目 *) がありません"; bad=$((bad+1)); return; }
  want="コンパイルエラー: ${line}行目: "
  "$ISARA" "$f" > "$TMP/e.out" 2> "$TMP/e.err"; c1=$?
  rm -f "$TMP/e.wasm"
  $S2W "$f" -o "$TMP/e.wasm" > /dev/null 2> "$TMP/s.err"; c2=$?
  good=1
  [ "$c1" = 1 ] && [ ! -s "$TMP/e.out" ] && case $(cat "$TMP/e.err") in "$want"*) ;; *) good=0 ;; esac || good=0
  [ "$c2" = 1 ] && [ ! -e "$TMP/e.wasm" ] && case $(cat "$TMP/s.err") in "$want"*) ;; *) good=0 ;; esac || good=0
  if [ $good = 1 ]; then ok=$((ok+1)); echo "ok   [compile-error] $name"
  else
    bad=$((bad+1)); echo "FAIL [compile-error] $name"
    echo "   期待: $want…"
    echo "   isara:       $(head -n 1 "$TMP/e.err") (終了コード $c1)"
    echo "   sara2wasip3: $(head -n 1 "$TMP/s.err") (終了コード $c2)"
  fi
}

for f in sara2wasip3/tests/*.sara; do [ -e "$f" ] && check "$(basename "$f" .sara)" "$f" 1; done
# Int には上限がない(2026-12-19)が、sara2wasip3 の Int はまだ 64 ビット。大きな数を入れるまで、int64 の外へ出る試験は飛ばす
bigint_skip() { case $1 in big_add|big_mul|big_ops|div_big) return 0 ;; esac; return 1; }
for f in sara2go/tests/*.sara; do
  name=$(basename "$f" .sara)
  if bigint_skip "$name"; then echo "skip [sara2go] $name: 大きな数はまだ"; continue; fi
  check "[sara2go] $name" "$f" 0
done
for f in sara2go/tests/errors/*.sara; do check_error "[sara2go] errors/$(basename "$f" .sara)" "$f"; done

if [ "${CORPUS:-1}" != 0 ] && [ -d "$COTTA/sara2c/tests" ]; then
  for f in "$COTTA"/sara2c/tests/*.sara; do
    name=$(basename "$f" .sara)
    case $name in utf8) echo "skip [cotta] $name: 不正な UTF-8 のバイトを含む"; continue ;; esac
    if bigint_skip "$name"; then echo "skip [cotta] $name: 大きな数はまだ"; continue; fi
    check "[cotta] $name" "$f" 0
  done
else
  echo "skip: cotta のテスト($COTTA/sara2c/tests)"
fi

echo "$ok passed, $bad failed"
[ "$bad" = 0 ]
