(* SWITCHINT and SWITCHWORD on a value past 63 bits, on the machine whose
   ints and words keep 64 bits (bin/runevm-int64, a compiler given
   --int-bits=64; make test-int64): there such a value is a box, which no
   switch's table holds, and it goes past the table, to the default, in the
   JIT as in the C engines (big-adts F3). Until F3 the JIT stopped the
   program there ("SWITCHINT on non-int"), at every tier. ofInt's run of 40
   ints spans 0, ofWord's of 40 words is from 0w0; each arm k gives k + 21
   (k + 1 for a word), the default 0. *)
fun ofInt x =
  case x of
    ~20 => 1
  | ~19 => 2
  | ~18 => 3
  | ~17 => 4
  | ~16 => 5
  | ~15 => 6
  | ~14 => 7
  | ~13 => 8
  | ~12 => 9
  | ~11 => 10
  | ~10 => 11
  | ~9 => 12
  | ~8 => 13
  | ~7 => 14
  | ~6 => 15
  | ~5 => 16
  | ~4 => 17
  | ~3 => 18
  | ~2 => 19
  | ~1 => 20
  | 0 => 21
  | 1 => 22
  | 2 => 23
  | 3 => 24
  | 4 => 25
  | 5 => 26
  | 6 => 27
  | 7 => 28
  | 8 => 29
  | 9 => 30
  | 10 => 31
  | 11 => 32
  | 12 => 33
  | 13 => 34
  | 14 => 35
  | 15 => 36
  | 16 => 37
  | 17 => 38
  | 18 => 39
  | 19 => 40
  | _ => 0
fun ofWord (w : word) =
  case w of
    0w0 => 1
  | 0w1 => 2
  | 0w2 => 3
  | 0w3 => 4
  | 0w4 => 5
  | 0w5 => 6
  | 0w6 => 7
  | 0w7 => 8
  | 0w8 => 9
  | 0w9 => 10
  | 0w10 => 11
  | 0w11 => 12
  | 0w12 => 13
  | 0w13 => 14
  | 0w14 => 15
  | 0w15 => 16
  | 0w16 => 17
  | 0w17 => 18
  | 0w18 => 19
  | 0w19 => 20
  | 0w20 => 21
  | 0w21 => 22
  | 0w22 => 23
  | 0w23 => 24
  | 0w24 => 25
  | 0w25 => 26
  | 0w26 => 27
  | 0w27 => 28
  | 0w28 => 29
  | 0w29 => 30
  | 0w30 => 31
  | 0w31 => 32
  | 0w32 => 33
  | 0w33 => 34
  | 0w34 => 35
  | 0w35 => 36
  | 0w36 => 37
  | 0w37 => 38
  | 0w38 => 39
  | 0w39 => 40
  | _ => 0
(* the values past 63 bits made at run time, so that no pass folds the
   switches away: 2^62 and -2^62 - 1, 2^63 + 5 and 2^64 - 1 *)
val r = ref 1073741824
val big = !r * !r * 4
val ints = [0, ~20, 19, 20, ~21, big, ~big - 1, 7]
val words = [0w0, 0w39, 0w40, Word.<< (0w1, 0w63) + 0w5, Word.fromInt (~1), 0w3]
fun loop (n, acc) =
  if n = 0 then acc
  else loop (n - 1, List.foldl (fn (x, a) => a + ofInt x) acc ints + List.foldl (fn (w, a) => a + ofWord w) 0 words)
val () = print (Int.toString (loop (20000, 0)) ^ "\n")
