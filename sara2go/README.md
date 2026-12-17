# sara2go

sara を Go に変換するもの(sara2go)を、sara で書いたものです。`core/`、`eval/` の隣に、役目の名前で置いています。
`core/` の sara のフロントエンド(字句、構文、そろえる、型の検査、Core への lowering)で Core にして、
そのあとを、ここの `opt.sara` と `gen.sara` が Go のソースにします。変換のプログラムは全部 sara で、isara の上で動きます。
**出力は、手で書いた Go に近い、読める形**を目指しています(下の「読みやすさ」)。

```bash
export SARALIB=path/to/saralib-std
COTTA=path/to/cotta sh sara2go/sara2go.sh prog.sara -o prog.go   # COTTA の既定は、隣の ../cotta(dune build 済み)
go run prog.go                                                    # main = … と出る。isara で動かしたときと同じ

sh sara2go/sara2go.sh prog.sara --split out/                      # プログラム(main.go)と、ランタイム(sara_runtime.go)を別のファイルに
go run out/main.go out/sara_runtime.go
```

## 中身

| ファイル | 役目 |
|---|---|
| `opt.sara` | Core から Core への書き換え(意味は変えない)。`use sara2go.opt;` の `optimize`。下の「読みやすさ」 |
| `gen.sara` | Core(`core/types.sara` の `Group*`)から Go のソースを書く。`use sara2go.gen;` の `goProgram` |
| `compile.sara` | ソースの文字列から Go のソースまで(フロントエンド + `gen.sara`)。`use sara2go.compile;` の `tryCompile` |
| `runtime.go` | 生成した Go が使うランタイム(値の表し方、演算、末尾呼び出し、表示)。ふつうの Go のファイルで、`go vet` できる |
| `sara2go.sh` | ファイルの読み書きをする薄いスクリプト |
| `tests/` | 差分テスト(`tests/run.sh`) |

sara にはファイルの入出力がないので、`sara2go.sh` が、標準(`std/*.sara`)と変換したいプログラムを、sara の文字列として埋め込んだ小さなプログラムを作って isara で動かし、
結果の表示(`main = Up "…"`)から Go のソースを取り出して、`runtime.go` をつなぎ、(`gofmt` があれば)整えます。
出力は、ひとつのファイル(`package main`)です。

## Go への写し方

値は Go の `any` です。

| sara | Go |
|---|---|
| Int / Str / Char | `int64` / `string` / `Char` |
| 束 `( a \| b )` | `Tuple`(`[]any`。`()` は長さ 0) |
| リスト | `*cons`(つなぎ目。`nil` が空。不変なので共有してよい) |
| 和の値 | `Inject{和の番号, タグ, 中身}`(`inj(Up, x)` と書く。構成子は `const Up = 1*256 + 1`。1 つの和の構成子は 255 個まで、というフロントエンドの制限があるので、重ならない) |
| 関数 | 引数が 1〜4 個の大域の関数は、Go の `func f(a, b any) any`。値として使うときは `curry2(f)`。それ以外は `Fun`(`func(any) any`) |

- 整数のあふれ、0 で割る、ユークリッドの割り算、関数の比較、`main` の値の表示と実行時エラーの文面は、cotta の `core.ml` と同じです。
- `Guard` は、腕が 1 つなら `if`、2 つ以上なら全部のテストを調べて、成り立ったものを数える `switch` にします。2 つ以上成り立てば `2つの条件が同時に成り立ちました` で止まります。
- 定義は、`main` と、関数でない定義(評価するだけで止まるかもしれない)からたどれるものだけ書きます。使っていない標準の関数は出ません。

### 末尾呼び出しと深さ

- **自分への末尾呼び出しは `for` ループ**にします(関数の中にクロージャがないとき)。
- それ以外の末尾の呼び出しは、`return tail2(g, a, b)`(呼ばずに「あとで呼ぶ」印を返す)で、末尾再帰が Go のスタックを積みません(相互再帰も、100 万段で確かめています)。
  印を返しうる関数(`thunky`)を末尾でなく呼ぶときは `run(g(a))` で包みます。末尾の呼び出しがない関数(leaf)への末尾呼び出しは、ふつうに `return g(a)` と書きます。
- 末尾でない呼び出しの深さは、`defer enter()()` で数え、100 万を超えると `実行時エラー: スタックがあふれました` で止まります。数えるのは、**自分と同じ rec の組の関数を、末尾でなく呼ぶ関数だけ**です(輪になれるのは rec の組の中だけ)。
  クロージャの呼び出し(`apply`)も数えます。

## 読みやすさ

変換は 3 段で、意味は変えずに、見た目だけを整えます(`tests/run.sh` の差分テストで、isara との一致を確かめています)。

1. **Core から Core へ**(`opt.sara`)
   - `(fn x |-> b) a` を `let x = a in b` に畳む。
   - `let x = (ガード。腕の本体は構成子を作る) in (x で分岐する switch)` を、1 つのガードにする(`Up`/`Down` を作ってすぐ分解しない)。
   - `let` の値の中の `let %y = …` を外に出す。一度だけ呼ばれる関数の `let` を、呼ぶ場所に置く。
   - 使われない名前を `_` にし、評価しても何も起きない値の `let` は消す。枝やガードの腕が受けた値を、すぐ束として開くだけなら、`%payload` の印をつける。
2. **Go の文へ**(`gen.sara`)
   - Core の名前をそのまま Go の名前にする(英数字、かな、漢字はそのまま。`?` は `_q`、`'` は `_p` …。ちがう名前が同じにならない)。かぶるときだけ `2`、`3`、…。
   - 部分式は入れ子の式のまま。評価の順を守る必要があるときだけ一時変数 `t1_2`。変数や定数の別名は宣言しない。
   - 束は作らずその場で開く(`a, b := open2(x)`)。リストは `h, t, ok := unconsPair(xs)`。
   - 結果を返す位置の `if` は `else` を書かず、続きを下に書く。構成子をそろえた `switch` は、最後の枝を `default:` にする。
3. **整える**(`sara2go.sh`): `gofmt` をかける。関数の上には、元のシグネチャがコメントで付く(`// seek : Str => Env => …`)。

例(`tests/golden/loop_and_list.sara` の出力の関数の部分。sara 6 行で、生成した部分の全体は 30 行):

```go
// loop : Int => Int => Int
func loop(acc, n any) any {
	for {
		if equal(n, int64(0)) {
			return acc
		}
		v := sub(n, int64(1))
		acc, n = add(acc, int64(2)), v
		continue
	}
}

// sumList : Int* => Int
func sumList(v any) any {
	defer enter()()
	if h, t, ok := unconsPair(v); ok {
		return add(h, sumList(t))
	}
	return int64(0)
}
```

`v := sub(n, int64(1))` を `acc, n = add(acc, 2), sub(n, 1)` にまとめないのは、評価の順(パイプの入力が先)を守るためです。
引数が 2 つとも失敗しうるとき、どちらのエラーが出るかが変わってしまいます。

`core_eval.sara`(sara で書いた Core の評価器、606 行)の出力で比べた数字(変換前の最初の版 → いま):

| | 最初の版 | いま |
|---|---|---|
| 生成した Go の行数 | 6884 | 1743 |
| `var` 宣言 / `_ =` | 1314 / 1514 | 13 / 0 |
| 関数の呼び出し | すべて `apply(apply(f, a), b)` | 87 関数がふつうの Go の関数で、`apply` の呼び出しはなし |
| 変換にかかる時間 | 4.5 秒 | 4.0 秒 |

## 差分テスト

GitHub Actions(`.github/workflows/test.yml`)でも、`tests/run.sh` のあとに、このテストを全部流します。

```bash
COTTA=../cotta sh sara2go/tests/run.sh      # 2 分ほど。go と、dune build 済みの cotta が要る(CORPUS=0 で cotta のテストを飛ばす: 30 秒ほど)
```

どのプログラムも、isara で動かした結果と、sara2go で Go にして動かした結果の、標準出力・標準エラー出力・終了コードを比べます。

- `tests/*.sara`: sara2go の側から狙ったテスト(深い末尾再帰、Go の予約語と同じ名前、特殊な文字の文字列、腕が 3 つの Guard、和、閉包、ユークリッドの割り算、あふれなど)。1 行目の `(* 出力: … *)` で、isara の出力そのものも固定しています。
- `tests/golden/*.sara`: 上と同じに比べるのに加えて、生成した Go が `go vet` を通ること、生成した部分が `X.go.golden` と同じこと(読みやすさが崩れないように。意図した変更のときは `UPDATE_GOLDEN=1` で書き直す)。
- `tests/errors/*.sara`: コンパイルエラー。isara と sara2go が、同じ行を報告すること。
- `runtime.go` が定義する名前が、`gen.sara` の `reservedNames` に全部あること(生成した名前とかぶらないため)。
- cotta の `sara2c/tests/*.sara`(隣にあれば)。大きな `core_eval.sara`(sara で書いた Core の評価器、606 行)と、`core_check.sara`(core の印つき)も含みます。

2026-12-17 の時点で、80 項目すべて成功でした(cotta の 57 本、自前の 11 本、ゴールデン 2 本(それぞれ 2 項目)、コンパイルエラー 7 本、予約名の検査)。`utf8.sara` だけは飛ばしています(次の節)。
生成した Go は、isara と比べた 69 本すべてで `go vet` の警告がありませんでした。

## できないこと、まだないもの

- **不正な UTF-8 のバイトを含む文字列**: 生成器は文字列を字(スカラ値)にほどいて Go の文字列リテラルに書くので、不正なバイトは U+FFFD になります。
  sara の文字列は妥当な UTF-8、というのが言語の約束なので、この約束の外のテスト(cotta の `utf8.sara`)は飛ばしています。
- **コンパイルエラーの検査は、`core/` のフロントエンドの範囲**: cotta の `sara2c/tests/errors/` の 93 本のうち、同じ行で報告するのは 78 本、
  行がずれるのが 6 本、受け入れてしまうのが 9 本(`type` や構成子の重複、シグネチャの細かい検査など)です。文面は同じとは限りません。
  エラーの行は、標準を前に足した文字列の中の位置から、利用者のプログラムの行に直して出します。
- **標準の名前を利用者が定義したとき**は、標準の側の名前を `std_名前` に付け替えて読みます(自分のものが勝つ。標準の中からは標準のもの)。付け替えるのは、`type` の名前や構成子ではなく、定義の名前だけです。
- **速さ**: 変換は、sara のフロントエンドを isara(木をたどるインタプリタ)で動かすので、数秒かかります(606 行で 4 秒ほど)。生成した Go は速く動きます。
- 生成した Go は、値を `any` に入れて型を調べながら動きます(`add(acc, int64(2))` など)。整数を `int64` のまま持つような、型で絞った書き方にはしていません。
  そのためには、式ごとの型が要ります。いまの `tryTypeCheck` は、構成子や腕の解決だけを返すので、`core/typing.sara` の拡張が先です。
- 生成した Go の `v`、`v2` のような名前は、コンパイラが作った名前(`%…`)です。sara の元の名前が残らない箇所があります。
- 自分への末尾呼び出しをループにするのは、関数の中にクロージャがないときだけです(ループの変数が、クロージャに捕まって変わってしまうのを避けるため)。そうでないときは、`tail2(f, a, b)` を返します。
