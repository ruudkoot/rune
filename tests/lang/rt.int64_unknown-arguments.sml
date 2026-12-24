(* The operations of Int64.int, Word64.word, int and word on numbers that no
   pass of the compiler knows: each is read from a ref, so that nothing is
   worked out before the program runs, and every engine does every operation
   -- the interpreters' loops, their primitives in C, compiled code -- on
   immediates, on the boxes of numbers past 63 bits, and on one of each. What
   each gives, or raises, is added up in a digest a line for each operation,
   whose values were worked out apart (with unbounded integers). *)
val m = 1000003
val p = ref 0
fun add n = p := (!p * 31 + n) mod m
fun text s = CharVector.app (fn c => add (Char.ord c)) s
fun line (what, f, l) =
  (p := 7;
   List.app (fn x => (text (f x) handle Overflow => add 1 | Div => add 2; add 3)) l;
   print (what ^ " " ^ Int.toString (!p) ^ "\n"))
fun pairs l = List.concat (List.map (fn x => List.map (fn y => (x, y)) l) l)

(* Int64.int *)
val a = ref (0 : Int64.int) val b = ref (0 : Int64.int)
(* (boxes and immediates in turn from the first on: an interpreter does the
   first hundred or so of each, and compiled code the rest) *)
val i64 = [~9223372036854775808, 0, 4611686018427387904, ~1, 9223372036854775807, 1, ~4611686018427387905, 4611686018427387903, 2, ~2, 7, ~7,
           1000003, ~4611686018427387904, ~9223372036854775807] : Int64.int list
fun two (what, f) = line ("int64 " ^ what, fn (x, y) => (a := x; b := y; f ()), pairs i64)
fun one (what, f) = line ("int64 " ^ what, fn x => (a := x; f ()), i64)
val s = Int64.toString
fun yes true = "t" | yes false = "f"
fun order LESS = "l" | order EQUAL = "e" | order GREATER = "g"
val () = two ("+", fn () => s (!a + !b))
val () = two ("-", fn () => s (!a - !b))
val () = two ("*", fn () => s (!a * !b))
val () = two ("div", fn () => s (!a div !b))
val () = two ("mod", fn () => s (!a mod !b))
val () = two ("quot", fn () => s (Int64.quot (!a, !b)))
val () = two ("rem", fn () => s (Int64.rem (!a, !b)))
val () = two ("<", fn () => yes (!a < !b))
val () = two ("<=", fn () => yes (!a <= !b))
val () = two (">", fn () => yes (!a > !b))
val () = two (">=", fn () => yes (!a >= !b))
val () = two ("=", fn () => yes (!a = !b))
val () = two ("compare", fn () => order (Int64.compare (!a, !b)))
val () = one ("~", fn () => s (~ (!a)))
val () = one ("abs", fn () => s (Int64.abs (!a)))
val () = one ("toInt", fn () => Int.toString (Int64.toInt (!a)))
val () = one ("toLarge", fn () => IntInf.toString (Int64.toLarge (!a)))
val () = one ("fromLarge", fn () => s (Int64.fromLarge (Int64.toLarge (!a) * 2)))

(* Word64.word *)
val c = ref (0w0 : Word64.word) val d = ref (0w0 : Word64.word) val k = ref 0w0
val w64 = [0wx8000000000000001, 0w0, 0wxFFFFFFFFFFFFFFFF, 0w1, 0wx8000000000000000, 0wx7FFFFFFFFFFFFFFF, 0w2, 0w7, 0w1000003, 0wx7FFFFFFF,
           0wx3FFFFFFFFFFFFFFF, 0wx4000000000000000] : Word64.word list
val counts = [0w0, 0w1, 0w31, 0w62, 0w63, 0w64, 0w100]
fun two (what, f) = line ("word64 " ^ what, fn (x, y) => (c := x; d := y; f ()), pairs w64)
fun one (what, f) = line ("word64 " ^ what, fn x => (c := x; f ()), w64)
fun shift (what, f) = line ("word64 " ^ what, fn (x, n) => (c := x; k := n; f ()), List.concat (List.map (fn x => List.map (fn n => (x, n)) counts) w64))
val s = Word64.toString
val () = two ("+", fn () => s (!c + !d))
val () = two ("-", fn () => s (!c - !d))
val () = two ("*", fn () => s (!c * !d))
val () = two ("div", fn () => s (!c div !d))
val () = two ("mod", fn () => s (!c mod !d))
val () = two ("andb", fn () => s (Word64.andb (!c, !d)))
val () = two ("orb", fn () => s (Word64.orb (!c, !d)))
val () = two ("xorb", fn () => s (Word64.xorb (!c, !d)))
val () = two ("<", fn () => yes (!c < !d))
val () = two ("<=", fn () => yes (!c <= !d))
val () = two (">", fn () => yes (!c > !d))
val () = two (">=", fn () => yes (!c >= !d))
val () = two ("=", fn () => yes (!c = !d))
val () = two ("compare", fn () => order (Word64.compare (!c, !d)))
val () = shift ("<<", fn () => s (Word64.<< (!c, !k)))
val () = shift (">>", fn () => s (Word64.>> (!c, !k)))
val () = shift ("~>>", fn () => s (Word64.~>> (!c, !k)))
val () = one ("notb", fn () => s (Word64.notb (!c)))
val () = one ("~", fn () => s (Word64.~ (!c)))
val () = one ("toInt", fn () => Int.toString (Word64.toInt (!c)))
val () = one ("toIntX", fn () => Int.toString (Word64.toIntX (!c)))
val () = one ("toLargeInt", fn () => IntInf.toString (Word64.toLargeInt (!c)))
val () = one ("toLargeIntX", fn () => IntInf.toString (Word64.toLargeIntX (!c)))
val () = one ("fromInt", fn () => s (Word64.fromInt (Word64.toInt (!c))))

(* word and int, whose numbers are all immediates *)
val e = ref 0w0 val f = ref 0w0
val words = [0w0, 0w1, 0w2, 0w7, 0w1000003, 0wx3FFFFFFFFFFFFFFF, 0wx4000000000000000, 0wx7FFFFFFFFFFFFFFF]
fun two (what, g) = line ("word " ^ what, fn (x, y) => (e := x; f := y; g ()), pairs words)
fun one (what, g) = line ("word " ^ what, fn x => (e := x; g ()), words)
val s = Word.toString
val () = two ("+", fn () => s (!e + !f))
val () = two ("-", fn () => s (!e - !f))
val () = two ("*", fn () => s (!e * !f))
val () = two ("div", fn () => s (!e div !f))
val () = two ("mod", fn () => s (!e mod !f))
val () = two ("andb", fn () => s (Word.andb (!e, !f)))
val () = two ("orb", fn () => s (Word.orb (!e, !f)))
val () = two ("xorb", fn () => s (Word.xorb (!e, !f)))
val () = two ("<", fn () => yes (!e < !f))
val () = two ("compare", fn () => order (Word.compare (!e, !f)))
val () = one ("notb", fn () => s (Word.notb (!e)))
val () = one ("toInt", fn () => Int.toString (Word.toInt (!e)))
val () = one ("toLarge", fn () => Word64.toString (Word.toLarge (!e)))
val g = ref 0 val h = ref 0
val ints = [0, 1, ~1, 2, ~7, 1000003, 4611686018427387903, ~4611686018427387904]
fun two (what, o') = line ("int " ^ what, fn (x, y) => (g := x; h := y; o' ()), pairs ints)
fun one (what, o') = line ("int " ^ what, fn x => (g := x; o' ()), ints)
val s = Int.toString
val () = two ("+", fn () => s (!g + !h))
val () = two ("-", fn () => s (!g - !h))
val () = two ("*", fn () => s (!g * !h))
val () = two ("div", fn () => s (!g div !h))
val () = two ("mod", fn () => s (!g mod !h))
val () = two ("quot", fn () => s (Int.quot (!g, !h)))
val () = two ("rem", fn () => s (Int.rem (!g, !h)))
val () = two ("<", fn () => yes (!g < !h))
val () = two ("compare", fn () => order (Int.compare (!g, !h)))
val () = one ("~", fn () => s (~ (!g)))
val () = one ("toInt64", fn () => Int64.toString (Int64.fromInt (!g)))
val () = one ("toWord64", fn () => Word64.toString (Word64.fromInt (!g)))
val () = one ("toWord", fn () => Word.toString (Word.fromInt (!g)))
