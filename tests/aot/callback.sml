(* C calls back into functions that have native code, which a callback runs
   in the interpreter (runtime/register/README.md, Foreign callback
   delimiters): frames of the interpreter's, of the size the bytecode wants,
   above the parked native ones, that wait with lists in many registers over
   calls that collect a small heap checked at each collection (.vmargs), and
   whose live registers the native code's tables do not say; what each
   callback worked out is held to what the native code makes of the same
   after it. Without RuneForeign the comparisons are called from SML. *)
fun build (n, l) = if n = 0 then l else build (n - 1, n :: l)
fun total [] = 0 | total (x :: xs) = x + total xs
fun work (k : int, seed : int) : int =
  let
    val a = build (20 + k mod 3, [seed])
    val b = build (30 + k mod 5, a)
    val c = build (10, [k, seed])
    val d = List.map (fn x => x + 1) b
    val e = build (15, c)
    val f = if k = 0 then 0 else work (k - 1, seed + 1)
    val g = List.map (fn x => x * 2) d
    val h = build (25, e)
  in (total a + total b + total c + total d + total e + f + total g + total h) mod 1000003 end
val sums : (int * int) list ref = ref []
fun order (x : int, y : int) =
  let val seed = x * 10 + y in sums := (seed, work (8, seed)) :: !sums; if x < y then ~1 else if x > y then 1 else 0 end

fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
fun number s = List.foldr (fn (c, n) => n * 256 + Char.ord c) 0 (String.explode s)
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
fun insertion [] = []
  | insertion (x :: xs) =
      let fun put [] = [x] | put (y :: ys) = if order (x, y) > 0 then y :: put ys else x :: y :: ys in put (insertion xs) end
fun sorted xs = if RuneForeign.available () then qsort xs handle RuneForeign.Error _ => insertion xs else insertion xs
val () = print (String.concatWith " " (List.map Int.toString (sorted [3, 1, 2, 5, 4])) ^ "\n")
val () = print (Bool.toString (length (!sums) >= 4 andalso List.all (fn (seed, n) => work (8, seed) = n) (!sums)) ^ "\n")
val () = print (Int.toString (work (8, 12)) ^ "\n")   (* 38472, as worked out in another language *)
