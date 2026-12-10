# saralib-std

sara に関することを、sara(.sara)で書くライブラリです。Racket の集まり(collection)の分け方を参考にしています。

```
saralib-std/
  std/          使う人の標準(Racket の racket/base にあたる)
    lang/       std.lang: 言語を扱う型
  core/         Core という言語の定義と検証(Racket の syntax/ や compiler/ にあたる)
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

## `(*# core #*)` と `core/`

ファイルの先頭の印 `(*# core #*)` の `core` は、この `core/` が定義する言語の名前です。Racket の `#lang racket/base` が、そのファイルの言語を定義するモジュールを指すのと同じ形です(2026-12-10)。

## まだ決めていないこと

- cotta の `stage0/prelude.sara` と `stage0/core_eval.sara` を、ここの正本にするか。そのとき cotta は、ここを読むか、写しを持つか。
- sara2core を `core/` の隣に置く時期。
