# sara2wasip3

sara を WebAssembly のコンポーネント(WASI 0.3、いわゆる Preview 3)に変換するもの(sara2wasip3)を、sara で書いたものです。
sara2go と同じく、`core/` の sara のフロントエンドで Core にして、そのあとを `gen.sara` が WebAssembly のテキスト(WAT)にします。
できたコンポーネントは WASI 0.3 のコマンド(`wasi:cli/run`)で、`wasmtime run` で動き、isara と同じ `main = …` を出します。

```bash
export SARALIB=path/to/saralib-std
COTTA=path/to/cotta sh sara2wasip3/sara2wasip3.sh prog.sara -o prog.wasm   # COTTA の既定は、隣の ../cotta(dune build 済み)
wasmtime run prog.wasm                                                     # main = … と出る。isara で動かしたときと同じ

sh sara2wasip3/sara2wasip3.sh prog.sara -o prog.wasm --wat prog.wat        # 組み立てる前の WAT も残す
```

要るもの: [wasm-tools](https://github.com/bytecodealliance/wasm-tools)(1.264.0 で確かめた)と、
WASI 0.3 が既定で動く [Wasmtime](https://github.com/bytecodealliance/wasmtime)(46 以上。51.0.2 で確かめた)。
WASI 0.3.0 は 2026-06-11 に正式になりました。ここで使うのは `wasi:cli@0.3.0` の `stdout`、`stderr`、`exit`、`run` だけです。

## 中身

| ファイル | 役目 |
|---|---|
| `gen.sara` | Core(`core/types.sara` の `Group*`)から WAT を書く。`use sara2wasip3.gen;` の `wasmProgram` |
| `compile.sara` | ソースの文字列から WAT まで(フロントエンド + `gen.sara`)。`use sara2wasip3.compile;` の `tryCompile`。標準をつなぐやり方とエラーの行は sara2go と同じ |
| `runtime.wat` | 生成した WAT が使うランタイム(値の形、演算、等しさ、テスト、表示、WASI 0.3 への書き出し) |
| `wit/` | コンポーネントの world(`sara:program/program`)と、WASI 0.3.0 の `wasi:cli` から使うぶんだけ写したもの |
| `sara2wasip3.sh` | ファイルの読み書きと、wasm-tools で組み立てる薄いスクリプト |
| `tests/` | 差分テスト(`tests/run.sh`) |

`sara2wasip3.sh` は、sara2go.sh と同じく、標準とプログラムを文字列として埋め込んだ小さなプログラムを isara で動かして、WAT を取り出します。
それを `runtime.wat` とつないで 1 つのモジュールにし、`wasm-tools parse`、`component embed`(`wit/` の world)、`component new` で、コンポーネントにします。
Core から Core への書き換えは、sara2go の `opt.sara`(`optimize`)をそのまま使っています。

## Wasm への写し方

値はどれも `eqref`(Wasm GC の参照)です。型はひとつの rec の組にまとめているので、形が同じでも別の型として見分けられます。

| sara | Wasm |
|---|---|
| Int | `(ref $Int)`(`i64` を 1 つ持つ struct) |
| Char | `(ref $Char)`(スカラ値の `i32` を持つ struct) |
| Str | `(ref $Str)`(UTF-8 のバイトの配列。作ったあとは変えない) |
| 束 `( a \| b )` | `(ref $Tup)`(`eqref` の配列。`()` は長さ 0) |
| リスト | `(ref $Cons)` のつなぎ目。空のリストは `null` |
| 和の値 | `(ref $Inj)`(和の番号 * 256 + タグ と、中身) |
| 関数 | `(ref $Fn)`(1 引数のコードと、捕まえた値の配列) |

- 大域の関数(引数が n 個)は、Wasm の関数 `$"f"`(引数 n 個)。値として使うときは、大域 `$"f"`(1 引数ずつ受ける閉包)を使います。
- 式の中の関数は閉包にします。コードは別の関数 `$"f λ場所"` に持ち上げ、捕まえる局所の名前は配列に入れます。
- 局所の名前は `$"x@場所"`(場所は、関数の中の木の位置)。同じ名前を付け直しても、Wasm の局所は重なりません。
- Core の名前は、Wasm のテキストの引用符つきの名前 `$"…"` に、そのまま書きます(かな、漢字もそのまま)。ランタイムの名前は `$rt.…` なので、利用者の名前と重なりません。
- 0 で割る、ユークリッドの割り算、関数の比較、`main` の表示、実行時エラーの文面は、cotta の `core.ml` と sara2go と同じです。
- Int はまだ 64 ビットで、あふれたら「整数があふれました」で止まります。仕様では Int に上限がなくなった(2026-12-19)ので、wasm の中の大きな数が要ります(それまで、int64 の外へ出る試験は飛ばしています)。

### 末尾呼び出しと深さ

- 末尾の呼び出しは、Wasm の末尾呼び出し(`return_call`、`return_call_ref`)にします。末尾再帰も相互再帰も、スタックを積みません。
- 末尾でない呼び出しのうち、関数の値の呼び出しと、同じ rec の組の関数の呼び出しを数え、100 万を超えると `実行時エラー: スタックがあふれました` で止まります(sara2go と同じ数え方)。
- そこまで Wasm のスタックが足りるように、テストは `wasmtime run -W max-wasm-stack=1073741824,async-stack-size=1090519040` で動かします。
  Wasmtime の既定のスタックでは、2 万段ほどの非末尾再帰で、Wasmtime 自身のエラー(`call stack exhausted`、終了コード 134)で止まります。

### WASI 0.3 の使い方

- `wasi:cli/run` の `run`(`async func`)を、同期の形で出しています(`async func` は同期のまま中で待てる)。
- 表示は、ためたバイトを `wasi:cli/stdout` の `write-via-stream` に渡す `stream<u8>` に書きます。
  書き込みは async の `stream.write` で、待ちが要るときは waitable set で待ちます(同期の `stream.write` は WASI 0.3.0 ではまだ使えません)。
- 実行時エラーは `wasi:cli/stderr` に書いて、`wasi:cli/exit` の `exit(err)` で終了コード 1 にします。

## 差分テスト

```bash
COTTA=../cotta sh sara2wasip3/tests/run.sh      # 3 分ほど。wasm-tools と wasmtime と、dune build 済みの cotta が要る(CORPUS=0 で cotta のテストを飛ばす)
```

どのプログラムも、isara で動かした結果と、sara2wasip3 で変換して wasmtime で動かした結果の、標準出力・標準エラー出力・終了コードを比べます。

- `tests/*.sara`: sara2wasip3 の側から狙ったテスト(ランタイムと同じ名前の定義、部分適用と余る引数、100 万段の末尾呼び出し、閉包が捕まえる名前)。1 行目の `(* 出力: … *)` で、isara の出力そのものも固定しています。
- `sara2go/tests/*.sara` と、`sara2go/tests/errors/*.sara`(コンパイルエラーの行)。
- cotta の `sara2c/tests/*.sara`(隣にあれば)。大きな `core_eval.sara` と `core_check.sara` も含みます。`utf8.sara` は、sara2go と同じ理由で飛ばします。

2026-12-19 の時点で、79 項目すべて成功でした(自前の 4 本、sara2go の 11 本とコンパイルエラー 7 本、cotta の 57 本)。

## できないこと、まだないもの

- **速さ**: Int をいつも struct に入れて作るので、sara2go の生成した Go より遅いです(`fib 32` で、Go 0.04 秒、Wasm 0.25 秒、isara は `fib 30` で 0.7 秒)。
  小さい整数を `i31ref` にする、型で絞れるところは `i64` のまま持つ、が次の候補です。
- **コマンドだけ**: いまは `main` を表示するコマンド(`wasi:cli/run`)だけです。sara の関数を WIT の関数として出す(ほかの言語から呼ぶ)ことと、
  `Stream A` を `stream<A>` に、`async func` に写すこと(sara-lang の runtime-and-wasi.md)は、まだです。どの関数を出すか、効果をどう写すかは、言語の側で決めることです。
- **ブラウザ(jco)**: 確かめていません。Wasm GC と末尾呼び出しを使うので、それを持つ環境が要ります。
- **不正な UTF-8 のバイトを含む文字列**: sara2go と同じく、約束の外なので扱いません。
- `compile.sara` は、sara2go の `compile.sara` と、呼ぶ生成器のほかは同じです。共通のぶんは、あとで `core` の側にまとめられます。
