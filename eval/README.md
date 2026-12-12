# eval

Core を実行するもの(core eval)を、sara で書いた正本です。`core/` の隣に、役目の名前で置いています。

- `core_eval.sara`: Core のインタプリタ。cotta の `stage0/core.ml` の評価器は、これを OCaml に手で移した写しです。
- Core の形は `core/types.sara` にあり、先頭の `use core.types;` で読みます。
- cotta の `sara2c/tests/core_eval.sara` は、このファイルの写しです。saralib なしでも動くよう、`use core.types;` の行を `core/types.sara` の中身に置き換えてあります(cotta の `sh sara2c/tests/copy_core_eval.sh` で作ります)。cotta のテスト(`sh sara2c/tests/run.sh`)は、隣に saralib-std があると、2 つが同じかを確かめます。

変えるときは、いつもここを先に変えて、それから cotta の写し(テストの写しと `core.ml`)を直します。

## 差分テスト

cotta の `sh sara2c/tests/run.sh` の `[差分]` が、cotta のテストのプログラムそれぞれについて、同じ Core をここと `core.ml` の両方で動かし、`main` の値(または失敗の理由)が同じかを確かめます。`isara --core-data` が、Core と `core.ml` の結果を、ここの型(`Group*` と `u'Value +| d'Fault`)のデータとして書き出します。テストは、このファイルの「---- 試し」の行から上だけを使います。

2026-12-10 の時点で、38 のプログラムで同じでした。最初に動かしたとき、ここの Guard が腕の引数を逆の順に並べていたまちがいが見つかりました。

## あふれとスタックの深さ

- 整数のあふれは、計算する前に範囲を調べて見つけます。調べる式そのものはあふれません。
- スタックの深さは、`core.ml` と同じ数え方で数えます。末尾でない位置の式を評価するあいだ、深さが 1 増えます。上限は `run?` に渡します。
- 差分テストは、上限を 10000 にして両方を動かします。この評価器は sara の上で動くので、`core.ml` の 1000000 までは届かないためです。境目(深さ 9998 は通り、9999 で止まる)でも同じになることを、cotta の `depth_edge.sara` で確かめています。

## まだないもの

- 結果が関数を含むときの比べ方。差分テストでは飛ばしています。
