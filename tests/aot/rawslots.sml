(* The reals a native frame keeps across a call, in its raw slots beside the
   stack (D27 B), each used again once the call is over: what is below the
   frame changed them, or the area moved, where one is not what it was. The
   area grows with the stack below forty thousand frames; a raise goes
   past frames that have some into a handler's that reads its own; C calls
   back into SML above them, which recurses past the stack's end and
   collects; reals that no immediate holds, an infinity, a NaN and ~0.0
   keep their bits; and a loop moves reals between raw slots at its end.
   Run with the heap checked at each collection of a small one (.vmargs);
   with every other function left to tier 2 by the oracle exe. The reals
   are whole numbers and halves of them, below 2^53, so that each sum is
   exact, and the values expected are worked out on paper. *)
exception E of real
fun line (s, x) = print (s ^ ": " ^ Real.fmt (StringCvt.FIX (SOME 2)) x ^ "\n")
val more = length (CommandLine.arguments ())   (* 0, which no compile knows *)

(* at depth k (0 to n - 1), a is k + 1 and b 2 k: the sum of k - 1, n (n - 1) / 2 - n *)
fun deep (n, x) = if n = 0 then 0.0 else let val a = x + 1.0 val b = x * 2.0 in deep (n - 1, a) + b - a end
val () = line ("deep", deep (10000 + more, 0.0))
val () = line ("deep again", deep (40000 + more, 0.0))

(* E carries x + k / 2 from k frames down; p = 5/4 x, q = x - 3/4: with x = 4, 4 + k / 2 + 5 + 5 * 3.25 *)
fun down (n, x) = if n = 0 then raise E x else let val a = x + 0.5 val b = x * 3.0 in down (n - 1, a) + a * b end
fun catch (k, x) = let val p = x * 1.25 val q = x - 0.75 val r = down (k, x) handle E y => y + p in r + p * q end
val () = line ("raise 10", catch (10 + more, 4.0))
val () = line ("raise 20000", catch (20000 + more, 4.0))
(* 100 of them, garbage between: 25.25 each and k / 2 for k from 0 to 99 *)
fun catches (k, acc) =
  if k = 100 then acc
  else let val c = catch (k, 4.0) val l = List.tabulate (300, fn i => (i, k)) in catches (k + 1, acc + c + real (length l) - 300.0) end
val () = line ("raises", catches (more, 0.0))

(* what the frame has when C calls back: a, b, c across the call of sort, whose comparison is SML's *)
fun order (x : int, y : int) =
  let val u = real x * 0.5 val v = real y * 0.5 val z = deep (2000, 0.0)   (* 1997000 *)
  in Runtime.collect (); if z + u < 1997000.0 + v then ~1 else if u > v then 1 else 0 end
fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
fun number s = List.foldr (fn (c, n) => n * 256 + Char.ord c) 0 (String.explode s)
fun insertion [] = []
  | insertion (x :: xs) =
      let fun put [] = [x] | put (y :: ys) = if order (x, y) > 0 then y :: put ys else x :: y :: ys in put (insertion xs) end
fun qsort xs =
  let
    open RuneForeign
    val n = length xs
    val libc = openLibrary "libc.so.6"
    val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    fun at p = number (read (view (p, 0w0, 0w4), 0w0, 4))
    val compare = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0),
                            function = fn [Address (SOME p), Address (SOME q)] => Signed (Int64.fromInt (order (at p, at q)))
                                        | _ => raise Fail "arguments"}
    val space = allocate (Word64.fromInt (4 * n))
    val () = write (space, 0w0, String.concat (List.map word32 xs))
    val _ = invoke (sort, [Address (SOME space), Unsigned (Word64.fromInt n), Unsigned 0w4, Address (SOME compare)])
  in List.tabulate (n, fn i => number (read (space, Word64.fromInt (4 * i), 4))) end
fun sorted xs = if RuneForeign.available () then qsort xs handle RuneForeign.Error _ => insertion xs else insertion xs
fun around (x, xs) =
  let val a = x * 2.0 val b = x + 0.5 val c = a * b val ys = sorted xs
  in print (String.concatWith " " (List.map Int.toString ys) ^ "\n"); a + b * 100.0 + c * 10000.0 end
val () = line ("callback", around (3.0 + real more, [7, 3, 9, 1, 8, 2, 6, 5, 4]))   (* 6 + 350 + 210000 *)

(* bits: each across a call that has raw slots of its own *)
fun bits (x, y) =
  let val a = x * y val b = x / y val c = a - a val d = ~ c val e = deep (3, x)
  in [Real.toString a, Real.toString b, Real.toString c, Bool.toString (Real.isNan c orelse Real.signBit d), Bool.toString (Real.isNan c), Bool.toString (e > 0.0)] end
val () = List.app (fn xy => print (String.concatWith " " (bits xy) ^ "\n")) [(1E150, 1E150), (1E~150, 1E150), (1E200, 1E200), (1.0, 3.0)]

(* a and b change places each pass and c is their sum, across a call: after an even number of passes a = 1, b = 2, and c has 3 for each *)
fun swap (n, a, b, c) =
  if n = 0 then a + b * 10.0 + c * 100.0
  else let val s = a + b val z = deep (4, a) in if z > ~1000.0 then swap (n - 1, b, a, c + s) else swap (n - 1, a, b, z) end
val () = line ("swap", swap (1000 + more, 1.0, 2.0, 0.0))
