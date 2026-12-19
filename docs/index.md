# saralib-std

[English README](https://github.com/sara-panna/saralib-std#readme)

sara に関することを、sara(.sara)で書くライブラリです。Racket の集まり(collection)の分け方を参考にしています。

```
saralib-std/
  std/          使う人の標準(Racket の racket/base にあたる)
    lang/       std.lang: 言語を扱う型
  core/         Core という言語の定義と検証(Racket の syntax/ や compiler/ にあたる)。check.sara は型の検査の正本
  eval/         Core を実行するもの(core eval)の正本
  sara2go/      sara を Go に変換するもの(sara2go)。Core から Go を書く gen.sara と、Go のランタイム、isara との差分テスト
  sara2wasip3/  sara を WebAssembly のコンポーネント(WASI 0.3)に変換するもの。Core から WAT を書く gen.sara と、runtime.wat、isara との差分テスト
```

## 二種類の矢印

さらりには、向きの違う二種類の矢印があります(2026-12-10)。Racket の `require` と `#lang` の分け方にならっています。

### 使う(`require` にあたる)

```
std  <-  std.lang  <-  core
```

- 一方向です。下は上を知りません。循環を禁じるだけでなく、積む順番まで決めます。
- `core/` は `std/` と `std/lang/` を使えます。`std/` は `core/` を知りません。
- だから、言語を拡張するコードも、ふつうの std をそのまま使えます(Racket の `(require (for-syntax racket/base))` と同じ考え方)。

### 書かれている言語(`#lang` にあたる)

```
std  ->  core      (std は、core が意味を決める sara で書かれている)
```

- 「使う」の矢印とは別のもので、逆を向いてかまいません。
- ファイルの先頭の印(`(*# core #*)` など)が、この矢印です。
- コンパイラが std の名前(`二択` の Up/Down など)を名指しで知っていることも、こちらの矢印に数えます。

一方向の決まりは「使う」の矢印にだけかかります。二種類を分けておくので、std が core に乗っていることは、決まりの違反ではなく、仕組みの一部になります。

## 輪の外の錨

二種類の矢印があるので、輪ができます。std を変えると、std を使う `core/`(言語を検査する道具)も変わります。std にまちがいが入ると、それを確かめる道具も一緒に壊れることがあります。

そこで、輪の外の錨を、cotta の OCaml の写し(sara の正本を手で移したもの)にします(2026-12-10)。

- OCaml の写しは、さらりの std に依存しません。
- 正本の std や `core/` を変えたら、写しとの差分テスト(同じ入力を両方で動かして比べる)を通します。

GHC が前のリリースのコンパイラで次を組み立てるのと同じく、輪の外に固定した点を一つ持っておくやり方です。

## `(*# core #*)` と `core/`

ファイルの先頭の印 `(*# core #*)` の `core` は、この `core/` が定義する言語の名前です。Racket の `#lang racket/base` が、そのファイルの言語を定義するモジュールを指すのと同じ形です(2026-12-10)。

## まだ決めていないこと

- cotta の `stage0/prelude.sara` を、ここの正本にするか。
- sara2core を `core/` の隣に置く時期。
