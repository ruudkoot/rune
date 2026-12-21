(* the primitives native code does in line (M14), against the interpreter's:
   orders, IntInf's small cases, quot and rem, a word's div and mod, Int64 and
   Word64, a real's floor, trunc and ceiling, the C library's functions on
   reals, real arrays and byte arrays, each at its edges *)
fun line s = print (s ^ "\n")
fun ord' LESS = "<" | ord' EQUAL = "=" | ord' GREATER = ">"
fun b x = if x then "t" else "f"
fun tryS f = f () handle Overflow => "Overflow" | Div => "Div" | Domain => "Domain" | Subscript => "Subscript"

val strs = ["", "a", "b", "ab", "abc", "abd", "abcdefgh", "abcdefgi", "abcdefghi", "abcdefgh\255",
            "abcdefghijklmnop", "abcdefghijklmnoq", "abcdefghijklmnopq", "\128", "\127", "zz",
            String.implode (List.tabulate (40, fn i => Char.chr (97 + i mod 26)))]
val strs2 = List.map (fn s => s ^ "") strs
val () = List.app (fn x => line (String.concat (List.map (fn y =>
           ord' (String.compare (x, y)) ^ b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ " ") strs2))) strs

val ints = [0, 1, ~1, 7, ~7, 100, 4611686018427387903, ~4611686018427387904]
val () = List.app (fn x => line (String.concat (List.map (fn y => ord' (Int.compare (x, y))) ints))) ints
val chars = [#"a", #"b", #"\000", #"\255"]
val () = List.app (fn x => line (String.concat (List.map (fn y => ord' (Char.compare (x, y))) chars))) chars
val words = [0w0, 0w1, 0w7, 0wx7FFFFFFFFFFFFFFF, 0wx4000000000000000]
val () = List.app (fn x => line (String.concat (List.map (fn y => ord' (Word.compare (x, y))
           ^ tryS (fn () => Word.toString (x div y) ^ "," ^ Word.toString (x mod y)) ^ " ") words))) words

val ys = [1, 2, 3, 7, ~1, ~2, ~3, ~7, 0]
val () = List.app (fn x => line (String.concat (List.map (fn y =>
           tryS (fn () => Int.toString (Int.quot (x, y)) ^ "," ^ Int.toString (Int.rem (x, y))) ^ " ") ys))) ints

val bigs = [0, 1, ~1, 3, ~3, 1000000007, ~1000000007, 4611686018427387903, ~4611686018427387904,
            4611686018427387904, ~4611686018427387905, 123456789012345678901234567890] : IntInf.int list
fun ii x = IntInf.toString x
val () = List.app (fn x => line (String.concat (List.map (fn y =>
           ii (x + y) ^ "," ^ ii (x - y) ^ "," ^ ii (x * y) ^ "," ^ ord' (IntInf.compare (x, y)) ^ b (x < y) ^ b (x <= y)
           ^ b (x > y) ^ b (x >= y) ^ "," ^ tryS (fn () => ii (IntInf.quot (x, y)) ^ "," ^ ii (IntInf.rem (x, y))) ^ " ") bigs)
           ^ ii (~x) ^ " " ^ tryS (fn () => Int.toString (IntInf.toInt x)) ^ " " ^ ii (IntInf.fromInt (Int.fromLarge 5) * x))) bigs

val i64s = [0, 1, ~1, 4611686018427387903, ~4611686018427387904, 4611686018427387904, ~4611686018427387905,
            9223372036854775807, ~9223372036854775807 - 1] : Int64.int list
fun i6 x = Int64.toString x
val () = List.app (fn x => line (String.concat (List.map (fn y =>
           tryS (fn () => i6 (x + y)) ^ "," ^ tryS (fn () => i6 (x - y)) ^ "," ^ tryS (fn () => i6 (x * y)) ^ ","
           ^ ord' (Int64.compare (x, y)) ^ b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ " ") i64s)
           ^ tryS (fn () => i6 (~x)) ^ " " ^ tryS (fn () => Int.toString (Int64.toInt x))
           ^ " " ^ Word64.toString (Word64.fromLargeInt (Int64.toLarge x)))) i64s
val w64s = [0w0, 0w1, 0wx7FFFFFFFFFFFFFFF, 0wx8000000000000000, 0wxFFFFFFFFFFFFFFFF, 0wxcbf29ce484222325, 0w1099511628211]
           : Word64.word list
fun w6 x = Word64.toString x
val () = List.app (fn x => line (String.concat (List.map (fn y =>
           w6 (x + y) ^ "," ^ w6 (x - y) ^ "," ^ w6 (x * y) ^ "," ^ ord' (Word64.compare (x, y))
           ^ b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ " ") w64s)
           ^ w6 (Word64.notb x) ^ " " ^ Int64.toString (Int64.fromLarge (Word64.toLargeIntX x)))) w64s
fun fnv s = CharVector.foldl (fn (c, h) => (h * 0w1099511628211) + Word64.fromInt (Char.ord c)) (0wxcbf29ce484222325 : Word64.word) s
val () = line (w6 (fnv "the quick brown fox jumps over the lazy dog"))

val reals = [0.0, ~0.0, 0.5, ~0.5, 1.5, ~1.5, 2.0, ~2.0, 1E15 + 0.5, ~1E15 - 0.5, 4.6E18, ~4.6E18, 4.7E18, ~4.7E18,
             1E300, ~1E300, Real.posInf, Real.negInf, 0.0 / 0.0, 1E~300, 3.999999999]
fun r2 f x = tryS (fn () => Int.toString (f x))
val () = List.app (fn x => line (Real.toString x ^ ": " ^ r2 Real.floor x ^ " " ^ r2 Real.trunc x ^ " " ^ r2 Real.ceil x
           ^ " " ^ r2 Real.round x)) reals
val () = List.app (fn x => line (String.concatWith " " (List.map Real.toString
           [Math.exp x, Math.ln x, Math.sin x, Math.cos x, Math.tan x, Math.atan x, Math.sinh x, Math.cosh x, Math.tanh x,
            Math.atan2 (x, 2.0), Math.pow (x, 3.0), Math.pow (2.0, x)]))) [0.0, 1.0, ~1.5, 2.5, 100.0, 1E~10]

val ra = RealArray.tabulate (10, fn i => real i * 1.5)
fun rs i = tryS (fn () => Real.toString (RealArray.sub (ra, i)))
val () = line (String.concatWith " " (List.map rs [0, 1, 9, 10, ~1]))
val () = List.app (fn (i, v) => line (tryS (fn () => (RealArray.update (ra, i, v); "ok")))) [(0, 2.5), (9, ~0.0), (10, 1.0), (~1, 1.0), (3, 1E300 * 10.0), (10, 1E300 * 10.0), (~1, 1E~300)]
val () = line (String.concatWith " " (List.map rs [0, 1, 3, 9]) ^ " " ^ Int.toString (RealArray.length ra))
fun sum (a, i, acc) = if i = RealArray.length a then acc else sum (a, i + 1, acc + RealArray.sub (a, i))
val () = line (Real.toString (sum (ra, 0, 0.0)))

val ba = Word8Array.array (5, 0w0)
val () = List.app (fn (i, v) => line (tryS (fn () => (Word8Array.update (ba, i, v); "ok")))) [(0, 0w1), (4, 0w255), (5, 0w1), (~1, 0w2)]
val () = line (String.concatWith " " (List.map Word8.toString (Word8Array.foldr op:: [] ba)))
val cs = CharArray.array (3, #"a")
val () = (CharArray.update (cs, 1, #"\255"); CharArray.update (cs, 2, #"z"))
val () = line (String.concatWith " " (List.map (Int.toString o Char.ord) (CharArray.foldr op:: [] cs)))
