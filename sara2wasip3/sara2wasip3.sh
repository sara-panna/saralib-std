#!/bin/sh
# sara2wasip3: sara のプログラムを、WASI 0.3(P3)のコンポーネント(.wasm)に変換する。
#
#   sh sara2wasip3/sara2wasip3.sh prog.sara -o prog.wasm && wasmtime run prog.wasm
#   sh sara2wasip3/sara2wasip3.sh prog.sara --wat prog.wat     (組み立てる前の WAT も残す)
#
# 変換の本体は sara で書いてある(compile.sara と gen.sara)。それを cotta の isara で動かす。
# sara にはファイルの入出力がないので、このスクリプトは次のことだけをする:
#   1. 標準(std/*.sara)と、変換したいプログラムを、sara の文字列として埋め込んだ小さなプログラムを作る
#   2. isara で動かす(結果は main の値の表示)
#   3. 表示から WAT を取り出し、runtime.wat とつないで 1 つのモジュールにする
#   4. wasm-tools で、モジュールにし(parse)、WIT(wit/)を埋め込み(component embed)、コンポーネントにする(component new)
#
# 環境変数:
#   COTTA       cotta の場所(dune build 済み)。既定は saralib-std の隣の ../cotta
#   ISARA       isara.exe の場所。既定は $COTTA/_build/default/stage0/isara.exe
#   WASM_TOOLS  wasm-tools の場所。既定は PATH の wasm-tools
usage() { echo "使い方: sara2wasip3.sh プログラム.sara [-o 出力.wasm] [--wat 出力.wat] [--no-std]" >&2; exit 2; }

HERE=$(cd "$(dirname "$0")" && pwd)
export SARALIB=$(cd "$HERE/.." && pwd)
COTTA=${COTTA:-$SARALIB/../cotta}
ISARA=${ISARA:-$COTTA/_build/default/stage0/isara.exe}
WASM_TOOLS=${WASM_TOOLS:-wasm-tools}
[ -x "$ISARA" ] || { echo "isara がありません($ISARA)。cotta で dune build してください" >&2; exit 2; }
command -v "$WASM_TOOLS" >/dev/null 2>&1 || { echo "wasm-tools がありません" >&2; exit 2; }

src=; out=; wat=; std=1
while [ $# -gt 0 ]; do
  case "$1" in
    -o) [ $# -ge 2 ] || usage; out=$2; shift 2 ;;
    --wat) [ $# -ge 2 ] || usage; wat=$2; shift 2 ;;
    --no-std) std=0; shift ;;
    -*) usage ;;
    *) [ -z "$src" ] || usage; src=$1; shift ;;
  esac
done
[ -n "$src" ] && [ -f "$src" ] || usage
[ -n "$out" ] || out=${src%.sara}.wasm

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# sara の文字列リテラルに入れる: \ と " だけをエスケープする(文字列の中の生の改行は、そのまま読める)
esc() { sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

{
  printf 'use sara2wasip3.compile;\n\nstdSrc := "'
  if [ $std = 1 ]; then cat "$SARALIB"/std/*.sara | esc; fi
  printf '";\n\nuserSrc := "'
  esc < "$src"
  printf '";\n\nmain := tryCompile stdSrc userSrc;\n'
} > "$TMP/driver.sara"

"$ISARA" "$TMP/driver.sara" > "$TMP/result" 2> "$TMP/err"
code=$?
if [ $code -ne 0 ]; then cat "$TMP/err" >&2; exit 1; fi

# main = Up "…"(変換できた)か main = Down "…"(コンパイルエラー)。中の \\ \" \n \t \r を戻す
unescape() { sed -e 's/\\\\/\x01/g' -e 's/\\n/\n/g' -e 's/\\"/"/g' -e 's/\\t/\t/g' -e 's/\\r/\r/g' -e 's/\x01/\\/g'; }
case $(cut -c1-11 "$TMP/result") in
  'main = Up "')
    sed -e 's/^main = Up "//' -e 's/"$//' "$TMP/result" | unescape > "$TMP/gen.wat"
    { echo "(module"; cat "$HERE/runtime.wat" "$TMP/gen.wat"; echo ")"; } > "$TMP/prog.wat"
    [ -z "$wat" ] || cp "$TMP/prog.wat" "$wat"
    "$WASM_TOOLS" parse "$TMP/prog.wat" -o "$TMP/core.wasm" &&
      "$WASM_TOOLS" component embed "$HERE/wit" --world program "$TMP/core.wasm" -o "$TMP/embed.wasm" &&
      "$WASM_TOOLS" component new "$TMP/embed.wasm" -o "$TMP/prog.wasm" || { echo "sara2wasip3: wasm-tools で組み立てられませんでした" >&2; exit 1; }
    cp "$TMP/prog.wasm" "$out"
    ;;
  'main = Down')
    printf 'コンパイルエラー: ' >&2
    sed -e 's/^main = Down "//' -e 's/"$//' "$TMP/result" | unescape >&2
    exit 1
    ;;
  *) echo "sara2wasip3: 予想しない結果です: $(head -n 3 "$TMP/result")" >&2; exit 1 ;;
esac
