  ;; sara2wasip3 のランタイム。sara2wasip3.sh が、この前に "(module" を、後ろに gen.sara の出力と ")" をつないで、1 つのモジュールにする。
  ;; 値の意味と、実行時エラーの文面は、cotta の stage0(core.ml)と、sara2go の runtime.go と同じ。
  ;;
  ;; 値はどれも eqref(Wasm GC の参照)。
  ;;   Int      (ref $Int)    i64 を 1 つ持つ struct
  ;;   Char     (ref $Char)   スカラ値を 1 つ持つ struct
  ;;   Str      (ref $Str)    UTF-8 のバイトの配列(作ったあとは変えない)
  ;;   束       (ref $Tup)    eqref の配列(() は長さ 0)
  ;;   リスト   (ref $Cons)   つなぎ目。空のリストは null
  ;;   和の値   (ref $Inj)    和の番号 * 256 + タグ と、中身
  ;;   関数     (ref $Fn)     コード(1 引数)と、捕まえた値の配列
  ;; 型はひとつの rec の組に入れて、形が同じでも別の型にする(ref.test で見分けられる)。
  ;;
  ;; 入出力は WASI 0.3(P3)。wasi:cli/run の run を出し、main の表示は wasi:cli/stdout のストリーム(stream<u8>)に、
  ;; 実行時エラーは wasi:cli/stderr に書いて、wasi:cli/exit で終了コード 1 にする。

  (rec
    (type $Int (struct (field i64)))
    (type $Char (struct (field i32)))
    (type $Str (array (mut i8)))
    (type $Tup (array (mut eqref)))
    (type $Cons (struct (field eqref) (field (ref null $Cons))))
    (type $Inj (struct (field i32) (field eqref)))
    (type $Fn (struct (field (ref $Code)) (field (ref null $Tup))))
    (type $Code (func (param (ref $Fn)) (param eqref) (result eqref))))

  ;; ---- WASI 0.3 ----
  (import "wasi:cli/stdout@0.3.0" "[stream-new-0]write-via-stream" (func $rt.stdout_new (result i64)))
  (import "wasi:cli/stdout@0.3.0" "write-via-stream" (func $rt.stdout_wvs (param i32) (result i32)))
  (import "wasi:cli/stdout@0.3.0" "[async-lower][stream-write-0]write-via-stream" (func $rt.stdout_write (param i32 i32 i32) (result i32)))
  (import "wasi:cli/stdout@0.3.0" "[stream-drop-writable-0]write-via-stream" (func $rt.stdout_drop_w (param i32)))
  (import "wasi:cli/stdout@0.3.0" "[async-lower][future-read-1]write-via-stream" (func $rt.stdout_fread (param i32 i32) (result i32)))
  (import "wasi:cli/stdout@0.3.0" "[future-drop-readable-1]write-via-stream" (func $rt.stdout_fdrop (param i32)))
  (import "wasi:cli/stderr@0.3.0" "[stream-new-0]write-via-stream" (func $rt.stderr_new (result i64)))
  (import "wasi:cli/stderr@0.3.0" "write-via-stream" (func $rt.stderr_wvs (param i32) (result i32)))
  (import "wasi:cli/stderr@0.3.0" "[async-lower][stream-write-0]write-via-stream" (func $rt.stderr_write (param i32 i32 i32) (result i32)))
  (import "wasi:cli/stderr@0.3.0" "[stream-drop-writable-0]write-via-stream" (func $rt.stderr_drop_w (param i32)))
  (import "wasi:cli/stderr@0.3.0" "[async-lower][future-read-1]write-via-stream" (func $rt.stderr_fread (param i32 i32) (result i32)))
  (import "wasi:cli/stderr@0.3.0" "[future-drop-readable-1]write-via-stream" (func $rt.stderr_fdrop (param i32)))
  (import "wasi:cli/exit@0.3.0" "exit" (func $rt.exit (param i32)))
  (import "$root" "[waitable-set-new]" (func $rt.ws_new (result i32)))
  (import "$root" "[waitable-set-wait]" (func $rt.ws_wait (param i32 i32) (result i32)))
  (import "$root" "[waitable-join]" (func $rt.w_join (param i32 i32)))
  (import "$root" "[waitable-set-drop]" (func $rt.ws_drop (param i32)))

  ;; 線形メモリ: 0..64 は待ちの結果を受ける場所、1024.. は決まった文面、4096.. は書き出すバイトをためる場所
  (memory (export "memory") 1)
  (func (export "cabi_realloc") (param i32 i32 i32 i32) (result i32) unreachable)

  ;; 決まった文面(場所とバイト数は、下の関数が持つ)
  (data (i32.const 1024) "整数があふれました")
  (data (i32.const 1051) "0 で割りました")
  (data (i32.const 1071) "関数は比べられません")
  (data (i32.const 1101) "合う枝がありません")
  (data (i32.const 1128) "2つの条件が同時に成り立ちました")
  (data (i32.const 1174) "スタックがあふれました")
  (data (i32.const 1207) "演算の引数が合いません: lt")
  (data (i32.const 1244) "実行時エラー: ")
  (data (i32.const 1264) "main がありません\n")
  (data (i32.const 1288) "main = ")
  (data (i32.const 1295) "<関数>")
  (data (i32.const 1303) "タグ")

  ;; ---- 書き出すバイトをためる ----
  (global $rt.pos (mut i32) (i32.const 4096))

  (func $rt.room (param $n i32)
    (local $need i32)
    (local.set $need (i32.add (global.get $rt.pos) (local.get $n)))
    (if (i32.gt_u (local.get $need) (i32.shl (memory.size) (i32.const 16)))
      (then
        (if (i32.eq (memory.grow (i32.shr_u (i32.add (local.get $need) (i32.const 65535)) (i32.const 16))) (i32.const -1))
          (then unreachable)))))

  (func $rt.out_byte (param $b i32)
    (call $rt.room (i32.const 1))
    (i32.store8 (global.get $rt.pos) (local.get $b))
    (global.set $rt.pos (i32.add (global.get $rt.pos) (i32.const 1))))

  (func $rt.out_mem (param $at i32) (param $n i32)
    (call $rt.room (local.get $n))
    (memory.copy (global.get $rt.pos) (local.get $at) (local.get $n))
    (global.set $rt.pos (i32.add (global.get $rt.pos) (local.get $n))))

  (func $rt.out_str (param $s (ref $Str))
    (local $i i32) (local $n i32)
    (local.set $n (array.len (local.get $s)))
    (call $rt.room (local.get $n))
    (block $done
      (loop $next
        (br_if $done (i32.ge_u (local.get $i) (local.get $n)))
        (i32.store8 (i32.add (global.get $rt.pos) (local.get $i)) (array.get_u $Str (local.get $s) (local.get $i)))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $next)))
    (global.set $rt.pos (i32.add (global.get $rt.pos) (local.get $n))))

  ;; ---- ストリームに書く(WASI 0.3) ----

  ;; h に知らせが来るまで待ち、その中身(書けた数と状態)を返す
  (func $rt.wait (param $h i32) (result i32)
    (local $ws i32)
    (local.set $ws (call $rt.ws_new))
    (call $rt.w_join (local.get $h) (local.get $ws))
    (drop (call $rt.ws_wait (local.get $ws) (i32.const 0)))
    (call $rt.w_join (local.get $h) (i32.const 0))
    (call $rt.ws_drop (local.get $ws))
    (i32.load offset=4 (i32.const 0)))

  ;; ためたバイト(4096 から $rt.pos まで)を、stdout(to_err = 0)か stderr(to_err = 1)に書いて、ためた分を空にする
  (func $rt.flush (param $to_err i32)
    (local $pair i64) (local $w i32) (local $fut i32) (local $at i32) (local $left i32) (local $st i32)
    (local.set $pair (if (result i64) (local.get $to_err) (then (call $rt.stderr_new)) (else (call $rt.stdout_new))))
    (local.set $w (i32.wrap_i64 (i64.shr_u (local.get $pair) (i64.const 32))))
    (local.set $fut
      (if (result i32) (local.get $to_err)
        (then (call $rt.stderr_wvs (i32.wrap_i64 (local.get $pair))))
        (else (call $rt.stdout_wvs (i32.wrap_i64 (local.get $pair))))))
    (local.set $at (i32.const 4096))
    (local.set $left (i32.sub (global.get $rt.pos) (i32.const 4096)))
    (block $done
      (loop $more
        (br_if $done (i32.eqz (local.get $left)))
        (local.set $st
          (if (result i32) (local.get $to_err)
            (then (call $rt.stderr_write (local.get $w) (local.get $at) (local.get $left)))
            (else (call $rt.stdout_write (local.get $w) (local.get $at) (local.get $left)))))
        (if (i32.eq (local.get $st) (i32.const -1)) (then (local.set $st (call $rt.wait (local.get $w)))))
        ;; 下の 4 ビットが状態(0 は書けた、1 は相手が閉じた)、上が書けたバイト数
        (br_if $done (i32.ne (i32.and (local.get $st) (i32.const 15)) (i32.const 0)))
        (local.set $at (i32.add (local.get $at) (i32.shr_u (local.get $st) (i32.const 4))))
        (local.set $left (i32.sub (local.get $left) (i32.shr_u (local.get $st) (i32.const 4))))
        (br $more)))
    (if (local.get $to_err) (then (call $rt.stderr_drop_w (local.get $w))) (else (call $rt.stdout_drop_w (local.get $w))))
    (local.set $st
      (if (result i32) (local.get $to_err)
        (then (call $rt.stderr_fread (local.get $fut) (i32.const 16)))
        (else (call $rt.stdout_fread (local.get $fut) (i32.const 16)))))
    (if (i32.eq (local.get $st) (i32.const -1)) (then (drop (call $rt.wait (local.get $fut)))))
    (if (local.get $to_err) (then (call $rt.stderr_fdrop (local.get $fut))) (else (call $rt.stdout_fdrop (local.get $fut))))
    (global.set $rt.pos (i32.const 4096)))

  ;; ---- 実行時エラー ----

  ;; 「実行時エラー: 」と文面を stderr に書いて、終了コード 1 で終わる(戻らない)
  (func $rt.fail_mem (param $at i32) (param $n i32)
    (global.set $rt.pos (i32.const 4096))
    (call $rt.out_mem (i32.const 1244) (i32.const 20))
    (call $rt.out_mem (local.get $at) (local.get $n))
    (call $rt.out_byte (i32.const 10))
    (call $rt.flush (i32.const 1))
    (call $rt.exit (i32.const 1))
    unreachable)

  (func $rt.fail (param $msg (ref $Str))
    (global.set $rt.pos (i32.const 4096))
    (call $rt.out_mem (i32.const 1244) (i32.const 20))
    (call $rt.out_str (local.get $msg))
    (call $rt.out_byte (i32.const 10))
    (call $rt.flush (i32.const 1))
    (call $rt.exit (i32.const 1))
    unreachable)

  (func $rt.overflow (call $rt.fail_mem (i32.const 1024) (i32.const 27)))
  (func $rt.fail_nomatch (result eqref) (call $rt.fail_mem (i32.const 1101) (i32.const 27)) unreachable)
  (func $rt.fail_overlap (call $rt.fail_mem (i32.const 1128) (i32.const 46)))

  ;; ---- 深さ ----
  ;; 末尾でない呼び出しのうち、関数の値の呼び出し(apply)と、同じ rec の組の関数の呼び出しを数える(sara2go と同じ)。
  ;; 100 万を超えたら「スタックがあふれました」で止まる。
  (global $rt.depth (mut i32) (i32.const 0))

  (func $rt.enter
    (global.set $rt.depth (i32.add (global.get $rt.depth) (i32.const 1)))
    (if (i32.gt_u (global.get $rt.depth) (i32.const 1000000))
      (then (call $rt.fail_mem (i32.const 1174) (i32.const 33)))))

  (func $rt.leave (global.set $rt.depth (i32.sub (global.get $rt.depth) (i32.const 1))))

  ;; ---- 関数の値を呼ぶ ----

  (func $rt.call (param $f eqref) (param $a eqref) (result eqref)
    (local $fn (ref $Fn))
    (local.set $fn (ref.cast (ref $Fn) (local.get $f)))
    (return_call_ref $Code (local.get $fn) (local.get $a) (struct.get $Fn 0 (local.get $fn))))

  ;; 末尾でない呼び出し(深さを数える)
  (func $rt.apply (param $f eqref) (param $a eqref) (result eqref)
    (local $r eqref)
    (call $rt.enter)
    (local.set $r (call $rt.call (local.get $f) (local.get $a)))
    (call $rt.leave)
    (local.get $r))

  ;; 捕まえた値の配列 env の後ろに a を足した、新しい配列
  (func $rt.env_push (param $env (ref null $Tup)) (param $a eqref) (result (ref $Tup))
    (local $n i32) (local $new (ref $Tup))
    (if (i32.eqz (ref.is_null (local.get $env))) (then (local.set $n (array.len (local.get $env)))))
    (local.set $new (array.new $Tup (local.get $a) (i32.add (local.get $n) (i32.const 1))))
    (if (local.get $n) (then (array.copy $Tup $Tup (local.get $new) (i32.const 0) (local.get $env) (i32.const 0) (local.get $n))))
    (local.get $new))

  (func $rt.env_get (param $self (ref $Fn)) (param $i i32) (result eqref)
    (array.get $Tup (ref.as_non_null (struct.get $Fn 1 (local.get $self))) (local.get $i)))

  ;; ---- 値を作る ----

  (func $rt.int (param $n i64) (result (ref $Int)) (struct.new $Int (local.get $n)))
  (func $rt.i64 (param $v eqref) (result i64) (struct.get $Int 0 (ref.cast (ref $Int) (local.get $v))))
  (func $rt.chr (param $v eqref) (result i32) (struct.get $Char 0 (ref.cast (ref $Char) (local.get $v))))
  (func $rt.str (param $v eqref) (result (ref $Str)) (ref.cast (ref $Str) (local.get $v)))

  (global $rt.unit (ref $Tup) (array.new_fixed $Tup 0))

  ;; 束の中身を、左から順にリストにする(CList)
  (func $rt.list_of (param $t (ref $Tup)) (result eqref)
    (local $i i32) (local $l (ref null $Cons))
    (local.set $i (array.len (local.get $t)))
    (block $done
      (loop $next
        (br_if $done (i32.eqz (local.get $i)))
        (local.set $i (i32.sub (local.get $i) (i32.const 1)))
        (local.set $l (struct.new $Cons (array.get $Tup (local.get $t) (local.get $i)) (local.get $l)))
        (br $next)))
    (local.get $l))

  ;; ---- 演算 ----

  (func $rt.add (param $a eqref) (param $b eqref) (result eqref)
    (local $x i64) (local $y i64) (local $r i64)
    (local.set $x (call $rt.i64 (local.get $a)))
    (local.set $y (call $rt.i64 (local.get $b)))
    (local.set $r (i64.add (local.get $x) (local.get $y)))
    (if (i64.lt_s (i64.and (i64.xor (local.get $x) (local.get $r)) (i64.xor (local.get $y) (local.get $r))) (i64.const 0))
      (then (call $rt.overflow)))
    (call $rt.int (local.get $r)))

  (func $rt.sub (param $a eqref) (param $b eqref) (result eqref)
    (local $x i64) (local $y i64) (local $r i64)
    (local.set $x (call $rt.i64 (local.get $a)))
    (local.set $y (call $rt.i64 (local.get $b)))
    (local.set $r (i64.sub (local.get $x) (local.get $y)))
    (if (i64.lt_s (i64.and (i64.xor (local.get $x) (local.get $y)) (i64.xor (local.get $x) (local.get $r))) (i64.const 0))
      (then (call $rt.overflow)))
    (call $rt.int (local.get $r)))

  (func $rt.mul (param $a eqref) (param $b eqref) (result eqref)
    (local $x i64) (local $y i64) (local $r i64)
    (local.set $x (call $rt.i64 (local.get $a)))
    (local.set $y (call $rt.i64 (local.get $b)))
    (local.set $r (i64.mul (local.get $x) (local.get $y)))
    (if (i32.and (i64.eq (local.get $x) (i64.const -1)) (i64.eq (local.get $y) (i64.const 0x8000000000000000)))
      (then (call $rt.overflow)))
    (if (i64.ne (local.get $x) (i64.const 0))
      (then
        (if (i64.ne (i64.div_s (local.get $r) (local.get $x)) (local.get $y)) (then (call $rt.overflow)))))
    (call $rt.int (local.get $r)))

  ;; ユークリッドの割り算: x = y·q + r、0 <= r < |y|。is_div が 1 なら q、0 なら r
  (func $rt.divmod (param $is_div i32) (param $a eqref) (param $b eqref) (result eqref)
    (local $x i64) (local $y i64) (local $q i64) (local $r i64)
    (local.set $x (call $rt.i64 (local.get $a)))
    (local.set $y (call $rt.i64 (local.get $b)))
    (if (i64.eqz (local.get $y)) (then (call $rt.fail_mem (i32.const 1051) (i32.const 20))))
    (if (i32.and (local.get $is_div)
          (i32.and (i64.eq (local.get $x) (i64.const 0x8000000000000000)) (i64.eq (local.get $y) (i64.const -1))))
      (then (call $rt.overflow)))
    (if (i64.eq (local.get $y) (i64.const -1))
      (then (local.set $q (i64.sub (i64.const 0) (local.get $x))) (local.set $r (i64.const 0)))
      (else (local.set $q (i64.div_s (local.get $x) (local.get $y))) (local.set $r (i64.rem_s (local.get $x) (local.get $y)))))
    (if (i64.lt_s (local.get $r) (i64.const 0))
      (then
        (if (i64.gt_s (local.get $y) (i64.const 0))
          (then (local.set $q (i64.sub (local.get $q) (i64.const 1))) (local.set $r (i64.add (local.get $r) (local.get $y))))
          (else (local.set $q (i64.add (local.get $q) (i64.const 1))) (local.set $r (i64.sub (local.get $r) (local.get $y)))))))
    (call $rt.int (if (result i64) (local.get $is_div) (then (local.get $q)) (else (local.get $r)))))

  (func $rt.div (param $a eqref) (param $b eqref) (result eqref) (call $rt.divmod (i32.const 1) (local.get $a) (local.get $b)))
  (func $rt.mod (param $a eqref) (param $b eqref) (result eqref) (call $rt.divmod (i32.const 0) (local.get $a) (local.get $b)))

  (func $rt.cons (param $h eqref) (param $t eqref) (result eqref)
    (struct.new $Cons (local.get $h) (ref.cast (ref null $Cons) (local.get $t))))

  ;; Str のリストをつなぐ
  (func $rt.concat (param $l eqref) (result eqref)
    (local $c (ref null $Cons)) (local $n i32) (local $s (ref $Str)) (local $new (ref $Str)) (local $at i32)
    (local.set $c (ref.cast (ref null $Cons) (local.get $l)))
    (block $done
      (loop $next
        (br_if $done (ref.is_null (local.get $c)))
        (local.set $n (i32.add (local.get $n) (array.len (call $rt.str (struct.get $Cons 0 (local.get $c))))))
        (local.set $c (struct.get $Cons 1 (local.get $c)))
        (br $next)))
    (local.set $new (array.new_default $Str (local.get $n)))
    (local.set $c (ref.cast (ref null $Cons) (local.get $l)))
    (block $done
      (loop $next
        (br_if $done (ref.is_null (local.get $c)))
        (local.set $s (call $rt.str (struct.get $Cons 0 (local.get $c))))
        (array.copy $Str $Str (local.get $new) (local.get $at) (local.get $s) (i32.const 0) (array.len (local.get $s)))
        (local.set $at (i32.add (local.get $at) (array.len (local.get $s))))
        (local.set $c (struct.get $Cons 1 (local.get $c)))
        (br $next)))
    (local.get $new))

  (func $rt.codePoint (param $c eqref) (result eqref) (call $rt.int (i64.extend_i32_u (call $rt.chr (local.get $c)))))
  (func $rt.lenBytes (param $s eqref) (result eqref) (call $rt.int (i64.extend_i32_u (array.len (call $rt.str (local.get $s))))))

  ;; スカラ値 c の UTF-8 のバイト数
  (func $rt.utf8_len (param $c i32) (result i32)
    (if (result i32) (i32.lt_u (local.get $c) (i32.const 0x80)) (then (i32.const 1))
      (else (if (result i32) (i32.lt_u (local.get $c) (i32.const 0x800)) (then (i32.const 2))
        (else (if (result i32) (i32.lt_u (local.get $c) (i32.const 0x10000)) (then (i32.const 3)) (else (i32.const 4))))))))

  ;; c を UTF-8 にして、s の at から書く
  (func $rt.utf8_put (param $s (ref $Str)) (param $at i32) (param $c i32)
    (local $n i32)
    (local.set $n (call $rt.utf8_len (local.get $c)))
    (if (i32.eq (local.get $n) (i32.const 1)) (then (array.set $Str (local.get $s) (local.get $at) (local.get $c)) (return)))
    (if (i32.eq (local.get $n) (i32.const 2))
      (then
        (array.set $Str (local.get $s) (local.get $at) (i32.or (i32.const 0xC0) (i32.shr_u (local.get $c) (i32.const 6))))
        (array.set $Str (local.get $s) (i32.add (local.get $at) (i32.const 1)) (i32.or (i32.const 0x80) (i32.and (local.get $c) (i32.const 0x3F))))
        (return)))
    (if (i32.eq (local.get $n) (i32.const 3))
      (then
        (array.set $Str (local.get $s) (local.get $at) (i32.or (i32.const 0xE0) (i32.shr_u (local.get $c) (i32.const 12))))
        (array.set $Str (local.get $s) (i32.add (local.get $at) (i32.const 1)) (i32.or (i32.const 0x80) (i32.and (i32.shr_u (local.get $c) (i32.const 6)) (i32.const 0x3F))))
        (array.set $Str (local.get $s) (i32.add (local.get $at) (i32.const 2)) (i32.or (i32.const 0x80) (i32.and (local.get $c) (i32.const 0x3F))))
        (return)))
    (array.set $Str (local.get $s) (local.get $at) (i32.or (i32.const 0xF0) (i32.shr_u (local.get $c) (i32.const 18))))
    (array.set $Str (local.get $s) (i32.add (local.get $at) (i32.const 1)) (i32.or (i32.const 0x80) (i32.and (i32.shr_u (local.get $c) (i32.const 12)) (i32.const 0x3F))))
    (array.set $Str (local.get $s) (i32.add (local.get $at) (i32.const 2)) (i32.or (i32.const 0x80) (i32.and (i32.shr_u (local.get $c) (i32.const 6)) (i32.const 0x3F))))
    (array.set $Str (local.get $s) (i32.add (local.get $at) (i32.const 3)) (i32.or (i32.const 0x80) (i32.and (local.get $c) (i32.const 0x3F)))))

  (func $rt.toStr (param $v eqref) (result eqref)
    (local $c i32) (local $s (ref $Str))
    (local.set $c (call $rt.chr (local.get $v)))
    (local.set $s (array.new_default $Str (call $rt.utf8_len (local.get $c))))
    (call $rt.utf8_put (local.get $s) (i32.const 0) (local.get $c))
    (local.get $s))

  ;; ---- 等しさ ----
  ;; 関数を含まないデータなら、どの型でも比べられる。関数に当たったら止まる。
  ;; 左から順に調べ、リストは長さを比べてから先頭から(cotta の equal、sara2go の equal と同じ順)。

  (func $rt.str_eq (param $a (ref $Str)) (param $b (ref $Str)) (result i32)
    (local $i i32) (local $n i32)
    (local.set $n (array.len (local.get $a)))
    (if (i32.ne (local.get $n) (array.len (local.get $b))) (then (return (i32.const 0))))
    (block $done
      (loop $next
        (br_if $done (i32.ge_u (local.get $i) (local.get $n)))
        (if (i32.ne (array.get_u $Str (local.get $a) (local.get $i)) (array.get_u $Str (local.get $b) (local.get $i)))
          (then (return (i32.const 0))))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $next)))
    (i32.const 1))

  (func $rt.list_len (param $l (ref null $Cons)) (result i32)
    (local $n i32)
    (block $done
      (loop $next
        (br_if $done (ref.is_null (local.get $l)))
        (local.set $n (i32.add (local.get $n) (i32.const 1)))
        (local.set $l (struct.get $Cons 1 (local.get $l)))
        (br $next)))
    (local.get $n))

  (func $rt.equal (param $a eqref) (param $b eqref) (result i32)
    (local $ta (ref $Tup)) (local $tb (ref $Tup)) (local $i i32) (local $n i32)
    (local $ca (ref null $Cons)) (local $cb (ref null $Cons))
    (loop $again
      (if (i32.or (ref.test (ref $Fn) (local.get $a)) (ref.test (ref $Fn) (local.get $b)))
        (then (call $rt.fail_mem (i32.const 1071) (i32.const 30))))
      (if (ref.test (ref $Int) (local.get $a))
        (then (if (i32.eqz (ref.test (ref $Int) (local.get $b))) (then (return (i32.const 0))))
              (return (i64.eq (call $rt.i64 (local.get $a)) (call $rt.i64 (local.get $b))))))
      (if (ref.test (ref $Char) (local.get $a))
        (then (if (i32.eqz (ref.test (ref $Char) (local.get $b))) (then (return (i32.const 0))))
              (return (i32.eq (call $rt.chr (local.get $a)) (call $rt.chr (local.get $b))))))
      (if (ref.test (ref $Str) (local.get $a))
        (then (if (i32.eqz (ref.test (ref $Str) (local.get $b))) (then (return (i32.const 0))))
              (return (call $rt.str_eq (call $rt.str (local.get $a)) (call $rt.str (local.get $b))))))
      (if (ref.test (ref $Tup) (local.get $a))
        (then
          (if (i32.eqz (ref.test (ref $Tup) (local.get $b))) (then (return (i32.const 0))))
          (local.set $ta (ref.cast (ref $Tup) (local.get $a)))
          (local.set $tb (ref.cast (ref $Tup) (local.get $b)))
          (local.set $n (array.len (local.get $ta)))
          (if (i32.ne (local.get $n) (array.len (local.get $tb))) (then (return (i32.const 0))))
          (if (i32.eqz (local.get $n)) (then (return (i32.const 1))))
          (local.set $i (i32.const 0))
          (block $last
            (loop $next
              (br_if $last (i32.eq (local.get $i) (i32.sub (local.get $n) (i32.const 1))))
              (if (i32.eqz (call $rt.equal (array.get $Tup (local.get $ta) (local.get $i)) (array.get $Tup (local.get $tb) (local.get $i))))
                (then (return (i32.const 0))))
              (local.set $i (i32.add (local.get $i) (i32.const 1)))
              (br $next)))
          (local.set $a (array.get $Tup (local.get $ta) (local.get $i)))
          (local.set $b (array.get $Tup (local.get $tb) (local.get $i)))
          (br $again)))
      (if (ref.test (ref $Inj) (local.get $a))
        (then
          (if (i32.eqz (ref.test (ref $Inj) (local.get $b))) (then (return (i32.const 0))))
          (if (i32.ne (struct.get $Inj 0 (ref.cast (ref $Inj) (local.get $a))) (struct.get $Inj 0 (ref.cast (ref $Inj) (local.get $b))))
            (then (return (i32.const 0))))
          (local.set $a (struct.get $Inj 1 (ref.cast (ref $Inj) (local.get $a))))
          (local.set $b (struct.get $Inj 1 (ref.cast (ref $Inj) (local.get $b))))
          (br $again)))
      ;; のこりはリスト(null が空)
      (if (i32.eqz (ref.test (ref null $Cons) (local.get $a))) (then (return (i32.const 0))))
      (if (i32.eqz (ref.test (ref null $Cons) (local.get $b))) (then (return (i32.const 0))))
      (local.set $ca (ref.cast (ref null $Cons) (local.get $a)))
      (local.set $cb (ref.cast (ref null $Cons) (local.get $b)))
      (if (i32.ne (call $rt.list_len (local.get $ca)) (call $rt.list_len (local.get $cb))) (then (return (i32.const 0))))
      (if (ref.is_null (local.get $ca)) (then (return (i32.const 1))))
      (block $last
        (loop $next
          (br_if $last (ref.is_null (struct.get $Cons 1 (local.get $ca))))
          (if (i32.eqz (call $rt.equal (struct.get $Cons 0 (local.get $ca)) (struct.get $Cons 0 (local.get $cb))))
            (then (return (i32.const 0))))
          (local.set $ca (struct.get $Cons 1 (local.get $ca)))
          (local.set $cb (struct.get $Cons 1 (local.get $cb)))
          (br $next)))
      (local.set $a (struct.get $Cons 0 (local.get $ca)))
      (local.set $b (struct.get $Cons 0 (local.get $cb)))
      (br $again))
    (unreachable))

  ;; Str をバイトの辞書順で比べる(a < b なら 1)
  (func $rt.str_lt (param $a (ref $Str)) (param $b (ref $Str)) (result i32)
    (local $i i32) (local $na i32) (local $nb i32) (local $x i32) (local $y i32)
    (local.set $na (array.len (local.get $a)))
    (local.set $nb (array.len (local.get $b)))
    (block $done
      (loop $next
        (br_if $done (i32.or (i32.ge_u (local.get $i) (local.get $na)) (i32.ge_u (local.get $i) (local.get $nb))))
        (local.set $x (array.get_u $Str (local.get $a) (local.get $i)))
        (local.set $y (array.get_u $Str (local.get $b) (local.get $i)))
        (if (i32.ne (local.get $x) (local.get $y)) (then (return (i32.lt_u (local.get $x) (local.get $y)))))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $next)))
    (i32.lt_u (local.get $na) (local.get $nb)))

  ;; ---- テスト(Guard の腕が聞くこと)----
  ;; 成り立てば、腕が受け取るもの(null でない)。成り立たなければ null。

  (func $rt.t_eq (param $a eqref) (param $b eqref) (result eqref)
    (if (result eqref) (call $rt.equal (local.get $a) (local.get $b)) (then (global.get $rt.unit)) (else (ref.null eq))))

  (func $rt.lt (param $a eqref) (param $b eqref) (result i32)
    (if (i32.and (ref.test (ref $Int) (local.get $a)) (ref.test (ref $Int) (local.get $b)))
      (then (return (i64.lt_s (call $rt.i64 (local.get $a)) (call $rt.i64 (local.get $b))))))
    (if (i32.and (ref.test (ref $Str) (local.get $a)) (ref.test (ref $Str) (local.get $b)))
      (then (return (call $rt.str_lt (call $rt.str (local.get $a)) (call $rt.str (local.get $b))))))
    (call $rt.fail_mem (i32.const 1207) (i32.const 37))
    (unreachable))

  (func $rt.t_lt (param $a eqref) (param $b eqref) (result eqref)
    (if (result eqref) (call $rt.lt (local.get $a) (local.get $b)) (then (global.get $rt.unit)) (else (ref.null eq))))

  (func $rt.t_uncons (param $v eqref) (result eqref)
    (local $c (ref null $Cons))
    (local.set $c (ref.cast (ref null $Cons) (local.get $v)))
    (if (ref.is_null (local.get $c)) (then (return (ref.null eq))))
    (array.new_fixed $Tup 2 (struct.get $Cons 0 (local.get $c)) (struct.get $Cons 1 (local.get $c))))

  ;; 先頭の 1 字と残り(s は妥当な UTF-8)
  (func $rt.t_uncons_scalar (param $v eqref) (result eqref)
    (local $s (ref $Str)) (local $n i32) (local $b i32) (local $c i32) (local $k i32) (local $i i32) (local $rest (ref $Str))
    (local.set $s (call $rt.str (local.get $v)))
    (local.set $n (array.len (local.get $s)))
    (if (i32.eqz (local.get $n)) (then (return (ref.null eq))))
    (local.set $b (array.get_u $Str (local.get $s) (i32.const 0)))
    (if (i32.lt_u (local.get $b) (i32.const 0x80))
      (then (local.set $c (local.get $b)) (local.set $k (i32.const 1)))
      (else (if (i32.lt_u (local.get $b) (i32.const 0xE0))
        (then (local.set $c (i32.and (local.get $b) (i32.const 0x1F))) (local.set $k (i32.const 2)))
        (else (if (i32.lt_u (local.get $b) (i32.const 0xF0))
          (then (local.set $c (i32.and (local.get $b) (i32.const 0x0F))) (local.set $k (i32.const 3)))
          (else (local.set $c (i32.and (local.get $b) (i32.const 0x07))) (local.set $k (i32.const 4))))))))
    (local.set $i (i32.const 1))
    (block $done
      (loop $next
        (br_if $done (i32.ge_u (local.get $i) (local.get $k)))
        (local.set $c (i32.or (i32.shl (local.get $c) (i32.const 6))
                              (i32.and (array.get_u $Str (local.get $s) (local.get $i)) (i32.const 0x3F))))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $next)))
    (local.set $rest (array.new_default $Str (i32.sub (local.get $n) (local.get $k))))
    (array.copy $Str $Str (local.get $rest) (i32.const 0) (local.get $s) (local.get $k) (i32.sub (local.get $n) (local.get $k)))
    (array.new_fixed $Tup 2 (struct.new $Char (local.get $c)) (local.get $rest)))

  ;; バイトの区間 [a, b) を切り出す。両端が字の切れ目にないとき、範囲の外のときは、成り立たない
  (func $rt.edge (param $s (ref $Str)) (param $i i64) (result i32)
    (if (result i32) (i32.or (i64.eqz (local.get $i)) (i64.eq (local.get $i) (i64.extend_i32_u (array.len (local.get $s)))))
      (then (i32.const 1))
      (else (i32.ne (i32.and (array.get_u $Str (local.get $s) (i32.wrap_i64 (local.get $i))) (i32.const 0xC0)) (i32.const 0x80)))))

  (func $rt.t_slice_span (param $v eqref) (param $span eqref) (result eqref)
    (local $s (ref $Str)) (local $t (ref $Tup)) (local $a i64) (local $b i64) (local $r (ref $Str))
    (local.set $s (call $rt.str (local.get $v)))
    (local.set $t (ref.cast (ref $Tup) (local.get $span)))
    (local.set $a (call $rt.i64 (array.get $Tup (local.get $t) (i32.const 0))))
    (local.set $b (call $rt.i64 (array.get $Tup (local.get $t) (i32.const 1))))
    (if (i64.lt_s (local.get $a) (i64.const 0)) (then (return (ref.null eq))))
    (if (i64.gt_s (local.get $a) (local.get $b)) (then (return (ref.null eq))))
    (if (i64.gt_s (local.get $b) (i64.extend_i32_u (array.len (local.get $s)))) (then (return (ref.null eq))))
    (if (i32.eqz (call $rt.edge (local.get $s) (local.get $a))) (then (return (ref.null eq))))
    (if (i32.eqz (call $rt.edge (local.get $s) (local.get $b))) (then (return (ref.null eq))))
    (local.set $r (array.new_default $Str (i32.wrap_i64 (i64.sub (local.get $b) (local.get $a)))))
    (array.copy $Str $Str (local.get $r) (i32.const 0) (local.get $s) (i32.wrap_i64 (local.get $a)) (i32.wrap_i64 (i64.sub (local.get $b) (local.get $a))))
    (local.get $r))

  (func $rt.t_from_cp (param $v eqref) (result eqref)
    (local $n i64)
    (local.set $n (call $rt.i64 (local.get $v)))
    (if (i32.or (i64.lt_s (local.get $n) (i64.const 0)) (i64.gt_s (local.get $n) (i64.const 0x10FFFF))) (then (return (ref.null eq))))
    (if (i32.and (i64.ge_s (local.get $n) (i64.const 0xD800)) (i64.le_s (local.get $n) (i64.const 0xDFFF))) (then (return (ref.null eq))))
    (struct.new $Char (i32.wrap_i64 (local.get $n))))

  ;; Guard の腕の数を数える(成り立った腕の結果は null でない)
  (func $rt.hit (param $v eqref) (result i32) (i32.eqz (ref.is_null (local.get $v))))

  ;; ---- 表示(main の値)----
  ;; 書式は cotta の Core.show と同じ。和の値は 構成子の名前 と中身(名前は、生成した $rt.ctor_name から)

  (func $rt.out_dec (param $n i64)
    (local $buf i32) (local $len i32) (local $neg i32) (local $u i64)
    (if (i64.lt_s (local.get $n) (i64.const 0))
      (then (local.set $neg (i32.const 1)) (local.set $u (i64.sub (i64.const 0) (local.get $n))))
      (else (local.set $u (local.get $n))))
    ;; 32..63 を数字の置き場に使う(後ろから詰める)
    (local.set $buf (i32.const 64))
    (loop $next
      (local.set $buf (i32.sub (local.get $buf) (i32.const 1)))
      (i32.store8 (local.get $buf) (i32.add (i32.const 48) (i32.wrap_i64 (i64.rem_u (local.get $u) (i64.const 10)))))
      (local.set $u (i64.div_u (local.get $u) (i64.const 10)))
      (br_if $next (i64.ne (local.get $u) (i64.const 0))))
    (if (local.get $neg) (then (call $rt.out_byte (i32.const 45))))
    (call $rt.out_mem (local.get $buf) (i32.sub (i32.const 64) (local.get $buf))))

  (func $rt.out_hex (param $n i32)
    (local $d i32)
    (if (i32.ge_u (local.get $n) (i32.const 16)) (then (call $rt.out_hex (i32.shr_u (local.get $n) (i32.const 4)))))
    (local.set $d (i32.and (local.get $n) (i32.const 15)))
    (call $rt.out_byte (i32.add (local.get $d) (if (result i32) (i32.lt_u (local.get $d) (i32.const 10)) (then (i32.const 48)) (else (i32.const 55))))))

  (func $rt.out_quoted (param $s (ref $Str))
    (local $i i32) (local $n i32) (local $c i32)
    (local.set $n (array.len (local.get $s)))
    (call $rt.out_byte (i32.const 34))
    (block $done
      (loop $next
        (br_if $done (i32.ge_u (local.get $i) (local.get $n)))
        (local.set $c (array.get_u $Str (local.get $s) (local.get $i)))
        (block $plain
          (if (i32.eq (local.get $c) (i32.const 34)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 34)) (br $plain)))
          (if (i32.eq (local.get $c) (i32.const 92)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 92)) (br $plain)))
          (if (i32.eq (local.get $c) (i32.const 10)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 110)) (br $plain)))
          (if (i32.eq (local.get $c) (i32.const 13)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 114)) (br $plain)))
          (if (i32.eq (local.get $c) (i32.const 9)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 116)) (br $plain)))
          (call $rt.out_byte (local.get $c)))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $next)))
    (call $rt.out_byte (i32.const 34)))

  (func $rt.out_char (param $c i32)
    (local $s (ref $Str))
    (call $rt.out_byte (i32.const 39))
    (block $done
      (if (i32.eq (local.get $c) (i32.const 39)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 39)) (br $done)))
      (if (i32.eq (local.get $c) (i32.const 92)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 92)) (br $done)))
      (if (i32.eq (local.get $c) (i32.const 10)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 110)) (br $done)))
      (if (i32.eq (local.get $c) (i32.const 9)) (then (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 116)) (br $done)))
      (if (i32.or (i32.lt_u (local.get $c) (i32.const 0x20)) (i32.eq (local.get $c) (i32.const 0x7F)))
        (then
          (call $rt.out_byte (i32.const 92)) (call $rt.out_byte (i32.const 117)) (call $rt.out_byte (i32.const 123))
          (call $rt.out_hex (local.get $c))
          (call $rt.out_byte (i32.const 125))
          (br $done)))
      (local.set $s (array.new_default $Str (call $rt.utf8_len (local.get $c))))
      (call $rt.utf8_put (local.get $s) (i32.const 0) (local.get $c))
      (call $rt.out_str (local.get $s)))
    (call $rt.out_byte (i32.const 39)))

  (func $rt.show (param $v eqref)
    (local $t (ref $Tup)) (local $i i32) (local $n i32) (local $c (ref null $Cons)) (local $name (ref null $Str))
    (if (ref.test (ref $Int) (local.get $v)) (then (call $rt.out_dec (call $rt.i64 (local.get $v))) (return)))
    (if (ref.test (ref $Str) (local.get $v)) (then (call $rt.out_quoted (call $rt.str (local.get $v))) (return)))
    (if (ref.test (ref $Char) (local.get $v)) (then (call $rt.out_char (call $rt.chr (local.get $v))) (return)))
    (if (ref.test (ref $Fn) (local.get $v)) (then (call $rt.out_mem (i32.const 1295) (i32.const 8)) (return)))
    (if (ref.test (ref $Tup) (local.get $v))
      (then
        (local.set $t (ref.cast (ref $Tup) (local.get $v)))
        (local.set $n (array.len (local.get $t)))
        (call $rt.out_byte (i32.const 40))
        (block $done
          (loop $next
            (br_if $done (i32.ge_u (local.get $i) (local.get $n)))
            (if (local.get $i) (then (call $rt.out_byte (i32.const 32)) (call $rt.out_byte (i32.const 124)) (call $rt.out_byte (i32.const 32))))
            (call $rt.show (array.get $Tup (local.get $t) (local.get $i)))
            (local.set $i (i32.add (local.get $i) (i32.const 1)))
            (br $next)))
        (call $rt.out_byte (i32.const 41))
        (return)))
    (if (ref.test (ref $Inj) (local.get $v))
      (then
        (local.set $name (call $rt.ctor_name (struct.get $Inj 0 (ref.cast (ref $Inj) (local.get $v)))))
        (if (ref.is_null (local.get $name))
          (then
            (call $rt.out_mem (i32.const 1303) (i32.const 6))
            (call $rt.out_dec (i64.extend_i32_u (i32.and (struct.get $Inj 0 (ref.cast (ref $Inj) (local.get $v))) (i32.const 255)))))
          (else (call $rt.out_str (ref.as_non_null (local.get $name)))))
        (call $rt.out_byte (i32.const 32))
        (call $rt.show (struct.get $Inj 1 (ref.cast (ref $Inj) (local.get $v))))
        (return)))
    ;; のこりはリスト
    (local.set $c (ref.cast (ref null $Cons) (local.get $v)))
    (call $rt.out_byte (i32.const 60))
    (block $done
      (loop $next
        (br_if $done (ref.is_null (local.get $c)))
        (call $rt.show (struct.get $Cons 0 (local.get $c)))
        (local.set $c (struct.get $Cons 1 (local.get $c)))
        (if (i32.eqz (ref.is_null (local.get $c))) (then (call $rt.out_byte (i32.const 44)) (call $rt.out_byte (i32.const 32))))
        (br $next)))
    (call $rt.out_byte (i32.const 62)))

  ;; ---- 入口: wasi:cli/run の run ----
  ;; 大域の値を上から順に評価して($rt.init)、main を表示する。
  (func (export "wasi:cli/run@0.3.0#run") (result i32)
    (call $rt.init)
    (if (i32.eqz (global.get $rt.has_main))
      (then
        (call $rt.out_mem (i32.const 1264) (i32.const 24))
        (call $rt.flush (i32.const 1))
        (call $rt.exit (i32.const 1))
        (unreachable)))
    (call $rt.out_mem (i32.const 1288) (i32.const 7))
    (call $rt.show (call $rt.main))
    (call $rt.out_byte (i32.const 10))
    (call $rt.flush (i32.const 0))
    (i32.const 0))
