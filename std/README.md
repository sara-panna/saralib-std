# std

使う人の標準です。`core/` に依存しません。

## 読み方(2026-12-11 に決めた形)

`std/` の直下のファイルは、`use` を書かずに使えます(racket/base のような土台)。ほかは、ファイルの先頭に `use` を書きます。

```
use std.lang;    (* std/lang/lang.sara *)
use std.ui;      (* std/ui/ui.sara: 画面の部品の型と修飾 *)
use core.check;  (* core/check.sara *)

main := <3, 1, 2> -> reverse;   (* std/list.sara の reverse は use なしで *)
```

cotta(stage0)は、環境変数 `SARALIB` にこのリポジトリの場所を書くと読みます。

```bash
export SARALIB=path/to/saralib-std
path/to/cotta/_build/default/stage0/isara.exe prog.sara
```

std と同じ名前を自分で定義すると、自分のものが勝ちます(std の中からは std のものが使われます)。

## ファイル

| ファイル | 中身 |
|---|---|
| [list.sara](list.sara) | `Opt`、`Res`、`Index`、条件で分ける(`keep`、`drop`、`partition`、`find?`、`all?`、`any?`、`in?`)、並べ替えと取り出し(`reverse`、`at?`、`zip`、`splitAt`、`lookup?` など) |
| [str.sara](str.sara) | 区間 `Span` |
| [lang/](lang/README.md) | `std.lang`: 言語を扱う型(`use std.lang;`) |

テストは [tests/](tests/) にあり、リポジトリのルートで `COTTA=../cotta sh tests/run.sh` で動かします。
