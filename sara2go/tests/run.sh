#!/bin/sh
# sara2go のテスト。リポジトリのルートで: COTTA=../cotta sh sara2go/tests/run.sh
#   cotta を先に dune build しておく。Go(go コマンド)も要る。
#
#   - sara2go/tests/*.sara: isara で動かした結果と、sara2go で Go にして go で動かした結果を比べる
#     (標準出力、標準エラー出力、終了コード)。1 行目に (* 出力: … *) があれば、isara の出力そのものもそれと同じこと
#     (isara と Go が同じようにまちがえるのを見逃さない)。
#   - sara2go/tests/errors/*.sara: コンパイルエラー。1 行目の (* 期待: N行目 *) の行で、isara も sara2go も
#     終了コード 1 で止まり、標準エラー出力が「コンパイルエラー: N行目: 」で始まること(文面は、フロントエンドの違いで変わりうるので見ない)。
#   - sara2go/tests/golden/*.sara: 同じに isara と比べるのに加えて、生成した Go が go vet を通ること、
#     生成した部分(main.go)が X.go.golden と同じこと(読みやすさが崩れないように。UPDATE_GOLDEN=1 で書き直す)。
#   - runtime.go が定義する名前が、gen.sara の reservedNames に全部あること(生成した名前とかぶらないため)。
#   - cotta の sara2c/tests/*.sara も、あれば同じに流す(CORPUS=0 で飛ばす)。utf8.sara は、不正な UTF-8 のバイトを
#     文字列に入れたテストで、sara の文字列は妥当な UTF-8 という約束の外なので飛ばす(sara2go/README.md の「できないこと」)。
#   - 1 本ごとの時間は、おもに sara のフロントエンドを isara で動かす時間(数秒)。

cd "$(dirname "$0")/../.." || exit 2
export SARALIB=$PWD
COTTA=${COTTA:-../cotta}
ISARA=${ISARA:-$COTTA/_build/default/stage0/isara.exe}
GO=${GO:-go}
S2G="sh sara2go/sara2go.sh"
[ -x "$ISARA" ] || { echo "isara がありません($ISARA)。cotta で dune build してください"; exit 2; }
command -v "$GO" >/dev/null 2>&1 || { echo "go がありません"; exit 2; }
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
      [ -s "$TMP/want.err" ] && echo "   標準エラー出力: $(head -n 3 "$TMP/want.err")"
      bad=$((bad+1)); return
    fi
  fi
  if ! $S2G "$f" -o "$TMP/p.go" 2> "$TMP/c.err"; then
    echo "FAIL $name: sara2go が失敗: $(head -n 2 "$TMP/c.err")"; bad=$((bad+1)); return
  fi
  if ! "$GO" build -o "$TMP/p" "$TMP/p.go" 2> "$TMP/b.err"; then
    echo "FAIL $name: Go のビルドに失敗"; head -n 5 "$TMP/b.err"; bad=$((bad+1)); return
  fi
  "$TMP/p" > "$TMP/got.out" 2> "$TMP/got.err"; got_code=$?
  if cmp -s "$TMP/want.out" "$TMP/got.out" && cmp -s "$TMP/want.err" "$TMP/got.err" && [ "$want_code" = "$got_code" ]; then
    ok=$((ok+1)); echo "ok   $name"
  else
    bad=$((bad+1)); echo "FAIL $name"
    echo "   isara: out='$(head -n 2 "$TMP/want.out")' err='$(head -n 2 "$TMP/want.err")' code=$want_code"
    echo "   Go:    out='$(head -n 2 "$TMP/got.out")' err='$(head -n 2 "$TMP/got.err")' code=$got_code"
  fi
}

# コンパイルエラー 1 本。1 行目の (* 期待: N行目 *) の N が、どちらの報告にもあること
check_error() {
  name=$1; f=$2
  line=$(head -n 1 "$f" | sed -n 's/^(\* 期待: \([0-9]*\)行目 \*)$/\1/p')
  [ -n "$line" ] || { echo "FAIL $name: 1 行目に (* 期待: N行目 *) がありません"; bad=$((bad+1)); return; }
  want="コンパイルエラー: ${line}行目: "
  "$ISARA" "$f" > "$TMP/e.out" 2> "$TMP/e.err"; c1=$?
  $S2G "$f" -o "$TMP/e.go" > /dev/null 2> "$TMP/s.err"; c2=$?
  good=1
  [ "$c1" = 1 ] && [ ! -s "$TMP/e.out" ] && case $(cat "$TMP/e.err") in "$want"*) ;; *) good=0 ;; esac || good=0
  [ "$c2" = 1 ] && [ ! -e "$TMP/e.go" ] && case $(cat "$TMP/s.err") in "$want"*) ;; *) good=0 ;; esac || good=0
  rm -f "$TMP/e.go"
  if [ $good = 1 ]; then ok=$((ok+1)); echo "ok   [compile-error] $name"
  else
    bad=$((bad+1)); echo "FAIL [compile-error] $name"
    echo "   期待: $want…"
    echo "   isara:  $(head -n 1 "$TMP/e.err") (終了コード $c1)"
    echo "   sara2go: $(head -n 1 "$TMP/s.err") (終了コード $c2)"
  fi
}

# runtime.go が定義する名前(関数、var、const、type、import したパッケージ)が、reservedNames に全部あること
names=$( { sed -n -e 's/^func \([A-Za-z_0-9]*\).*/\1/p' -e 's/^var \([A-Za-z_0-9]*\).*/\1/p' -e 's/^const \([A-Za-z_0-9]*\).*/\1/p' -e 's/^type \([A-Za-z_0-9]*\).*/\1/p' sara2go/runtime.go
             sed -n 's#^	"\(.*/\)\{0,1\}\([a-z0-9]*\)"$#\2#p' sara2go/runtime.go; } | sort -u )
missing=
for n in $names; do grep -q "\"$n\"" sara2go/gen.sara || missing="$missing $n"; done
if [ -z "$missing" ]; then ok=$((ok+1)); echo "ok   reservedNames が runtime.go の名前を全部ふくむ"
else bad=$((bad+1)); echo "FAIL reservedNames にない名前(runtime.go が定義):$missing"; fi

# ゴールデン: 生成した部分が固定の出力と同じで、go vet を通る
check_golden() {
  f=$1; n=$(basename "$f" .sara)
  rm -rf "$TMP/golden"
  if ! $S2G "$f" --split "$TMP/golden" > /dev/null 2> "$TMP/c.err"; then
    echo "FAIL [golden] $n: sara2go が失敗: $(head -n 2 "$TMP/c.err")"; bad=$((bad+1)); return
  fi
  awk '/ここから sara2go/{p=1} p' "$TMP/golden/main.go" > "$TMP/golden.out"
  if [ "${UPDATE_GOLDEN:-0}" = 1 ]; then cp "$TMP/golden.out" "${f%.sara}.go.golden"; echo "update [golden] $n"; return; fi
  if ! cmp -s "$TMP/golden.out" "${f%.sara}.go.golden"; then
    echo "FAIL [golden] $n: 生成した Go が ${n}.go.golden と違います(意図した変更なら UPDATE_GOLDEN=1 で直す)"
    diff "${f%.sara}.go.golden" "$TMP/golden.out" | head -n 10; bad=$((bad+1)); return
  fi
  if ! (cd "$TMP/golden" && "$GO" vet main.go sara_runtime.go > "$TMP/vet.out" 2>&1); then
    echo "FAIL [golden] $n: go vet"; head -n 5 "$TMP/vet.out"; bad=$((bad+1)); return
  fi
  ok=$((ok+1)); echo "ok   [golden] $n"
}

for f in sara2go/tests/*.sara; do check "$(basename "$f" .sara)" "$f" 1; done
for f in sara2go/tests/golden/*.sara; do check "golden/$(basename "$f" .sara)" "$f" 0; check_golden "$f"; done
for f in sara2go/tests/errors/*.sara; do check_error "errors/$(basename "$f" .sara)" "$f"; done

if [ "${CORPUS:-1}" != 0 ] && [ -d "$COTTA/sara2c/tests" ]; then
  for f in "$COTTA"/sara2c/tests/*.sara; do
    name=$(basename "$f" .sara)
    case $name in utf8) echo "skip [cotta] $name: 不正な UTF-8 のバイトを含む"; continue ;; esac
    check "[cotta] $name" "$f" 0
  done
else
  echo "skip: cotta のテスト($COTTA/sara2c/tests)"
fi

echo "$ok passed, $bad failed"
[ "$bad" = 0 ]
