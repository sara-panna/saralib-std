# eval

Core を実行するもの(core eval)を、sara で書いた正本です。`core/` の隣に、役目の名前で置いています。

- `core_eval.sara`: Core のインタプリタ。cotta の `stage0/core.ml` の評価器は、これを OCaml に手で移した写しです。
- cotta の `sara2c/tests/core_eval.sara` は、このファイルの写しです。cotta のテスト(`sh sara2c/tests/run.sh`)は、隣に saralib-std があると、2 つが同じかを確かめます。

変えるときは、いつもここを先に変えて、それから cotta の写し(テストの写しと `core.ml`)を直します。

## まだないもの

- いまの Core(リスト、和の番号、else、Open、Guard、Cons)に合わせること。いまの版は、少し前の Core の形です。
- 同じ Core を、ここと `core.ml` の両方で動かして比べる差分テスト。いまあるのは、写しが同じかの確認と、sara2c との結果の比べだけです。
