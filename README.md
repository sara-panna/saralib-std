# saralib-std

sara に関することを、sara(.sara)で書くライブラリです。Racket の集まり(collection)の分け方を参考にしています。

```
saralib-std/
  std/          使う人の標準(Racket の racket/base にあたる)
    lang/       std.lang: 言語を扱う型
  core/         Core という言語の定義と検証(Racket の syntax/ や compiler/ にあたる)
```

## 依存の向き

使う向きは一方向です。

```
std  <-  std.lang  <-  core
```

- `core/` は `std/` と `std/lang/` を使えます。`std/` は `core/` を知りません。
- だから、言語を拡張するコードも、ふつうの std をそのまま使えます(Racket の `(require (for-syntax racket/base))` と同じ考え方)。

## `(*# core #*)` と `core/`

ファイルの先頭の印 `(*# core #*)` の `core` は、この `core/` が定義する言語の名前です。Racket の `#lang racket/base` が、そのファイルの言語を定義するモジュールを指すのと同じ形です(2026-12-10)。

## まだ決めていないこと

- cotta の `stage0/prelude.sara` と `stage0/core_eval.sara` を、ここの正本にするか。そのとき cotta は、ここを読むか、写しを持つか。
- sara2core を `core/` の隣に置く時期。
