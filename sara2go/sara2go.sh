#!/bin/sh
# sara2go: sara のプログラムを Go(1 つのファイル)に変換する。
#
#   sh sara2go/sara2go.sh prog.sara -o prog.go && go run prog.go
#   sh sara2go/sara2go.sh prog.sara --split out/ && go run out/main.go out/sara_runtime.go
#     (--split は、プログラムの Go(main.go)と、ランタイム(sara_runtime.go)を、別のファイルにする。main.go だけを読めば、プログラムが読める)
#
# 変換の本体は sara で書いてある(compile.sara と gen.sara)。それを cotta の isara で動かす。
# sara にはファイルの入出力がないので、このスクリプトは次のことだけをする:
#   1. 標準(std/*.sara)と、変換したいプログラムを、sara の文字列として埋め込んだ小さなプログラムを作る
#   2. isara で動かす(結果は main の値の表示)
#   3. 表示から Go のソースを取り出し、runtime.go をつないで 1 つのファイルにする(gofmt があれば整える)
#
# 環境変数:
#   COTTA   cotta の場所(dune build 済み)。既定は saralib-std の隣の ../cotta
#   ISARA   isara.exe の場所。既定は $COTTA/_build/default/stage0/isara.exe
usage() { echo "使い方: sara2go.sh プログラム.sara [-o 出力.go] [--no-std] [--split ディレクトリ]" >&2; exit 2; }

HERE=$(cd "$(dirname "$0")" && pwd)
export SARALIB=$(cd "$HERE/.." && pwd)
COTTA=${COTTA:-$SARALIB/../cotta}
ISARA=${ISARA:-$COTTA/_build/default/stage0/isara.exe}
[ -x "$ISARA" ] || { echo "isara がありません($ISARA)。cotta で dune build してください" >&2; exit 2; }

src=; out=; std=1; split=
while [ $# -gt 0 ]; do
  case "$1" in
    -o) [ $# -ge 2 ] || usage; out=$2; shift 2 ;;
    --no-std) std=0; shift ;;
    --split) [ $# -ge 2 ] || usage; split=$2; shift 2 ;;
    -*) usage ;;
    *) [ -z "$src" ] || usage; src=$1; shift ;;
  esac
done
[ -n "$src" ] && [ -f "$src" ] || usage

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# sara の文字列リテラルに入れる: \ と " だけをエスケープする(文字列の中の生の改行は、そのまま読める)
esc() { sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

# 利用者の use std.xxx; は、std/xxx/*.sara を標準の後ろに足して、その行は空にする(行の番号はずらさない)
uses=$(sed -n 's/^use std\.\([A-Za-z0-9_]*\);.*$/\1/p' "$src")

{
  printf 'use sara2go.compile;\n\nstdSrc := "'
  if [ $std = 1 ]; then cat "$SARALIB"/std/*.sara | esc; fi
  for u in $uses; do cat "$SARALIB/std/$u"/*.sara | esc; done
  printf '";\n\nuserSrc := "'
  sed 's/^use std\.[A-Za-z0-9_]*;.*$//' "$src" | esc
  printf '";\n\nmain := tryCompile stdSrc userSrc;\n'
} > "$TMP/driver.sara"

"$ISARA" "$TMP/driver.sara" > "$TMP/result" 2> "$TMP/err"
code=$?
if [ $code -ne 0 ]; then cat "$TMP/err" >&2; exit 1; fi

# main = Up "…"(変換できた)か main = Down "…"(コンパイルエラー)。中の \\ \" \n \t \r を戻す
unescape() { sed -e 's/\\\\/\x01/g' -e 's/\\n/\n/g' -e 's/\\"/"/g' -e 's/\\t/\t/g' -e 's/\\r/\r/g' -e 's/\x01/\\/g'; }
case $(cut -c1-11 "$TMP/result") in
  'main = Up "')
    sed -e 's/^main = Up "//' -e 's/"$//' "$TMP/result" | unescape > "$TMP/gen.txt"
    fmt() { if command -v gofmt >/dev/null 2>&1 && gofmt "$1" > "$1.fmt" 2>/dev/null; then mv "$1.fmt" "$1"; fi; }
    if [ -n "$split" ]; then
      mkdir -p "$split" || exit 1
      { printf 'package main\n\n'; cat "$TMP/gen.txt"; } > "$TMP/main.go"
      cp "$HERE/runtime.go" "$TMP/sara_runtime.go"
      fmt "$TMP/main.go"; fmt "$TMP/sara_runtime.go"
      cp "$TMP/main.go" "$split/main.go"; cp "$TMP/sara_runtime.go" "$split/sara_runtime.go"
    else
      cat "$HERE/runtime.go" "$TMP/gen.txt" > "$TMP/prog.go"
      fmt "$TMP/prog.go"
      if [ -n "$out" ]; then cp "$TMP/prog.go" "$out"; else cat "$TMP/prog.go"; fi
    fi
    ;;
  'main = Down')
    printf 'コンパイルエラー: ' >&2
    sed -e 's/^main = Down "//' -e 's/"$//' "$TMP/result" | unescape >&2
    exit 1
    ;;
  *) echo "sara2go: 予想しない結果です: $(head -n 3 "$TMP/result")" >&2; exit 1 ;;
esac
