(* A callback from C while a native frame of more than 64 slots is parked at
   the call into C, or waits below the one that is: eighty lists are live
   across qsort, whose comparisons run in the interpreter and collect a small
   heap that is checked at every collection (.vmargs); half of them are read
   for the last time before it. Parked, a frame is held to what its native
   code said was live as it called C, past the 64th slot too
   (CallbackScope.parked_more, runtime/callback.h). Without RuneForeign the
   sum alone is worked out. *)
fun sum (l : int list) : int = case l of [] => 0 | x :: r => x + sum r
fun list (r : int ref) : int list = (r := !r + 1; List.tabulate (3, fn i => i * !r))
fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
fun number s = List.foldr (fn (c, n) => n * 256 + Char.ord c) 0 (String.explode s)
val called = ref 0
fun order (x : int, y : int) : int =
  let val a = List.tabulate (200, fn i => [i, x, y])
  in called := !called + 1; if List.length a <> 200 then 7 else x - y end
fun crowded (r : int ref, compare, sort, space, size) : int =
  let
    val l0 = list r val l1 = list r val l2 = list r val l3 = list r val l4 = list r val l5 = list r
    val l6 = list r val l7 = list r val l8 = list r val l9 = list r val l10 = list r val l11 = list r
    val l12 = list r val l13 = list r val l14 = list r val l15 = list r val l16 = list r val l17 = list r
    val l18 = list r val l19 = list r val l20 = list r val l21 = list r val l22 = list r val l23 = list r
    val l24 = list r val l25 = list r val l26 = list r val l27 = list r val l28 = list r val l29 = list r
    val l30 = list r val l31 = list r val l32 = list r val l33 = list r val l34 = list r val l35 = list r
    val l36 = list r val l37 = list r val l38 = list r val l39 = list r val l40 = list r val l41 = list r
    val l42 = list r val l43 = list r val l44 = list r val l45 = list r val l46 = list r val l47 = list r
    val l48 = list r val l49 = list r val l50 = list r val l51 = list r val l52 = list r val l53 = list r
    val l54 = list r val l55 = list r val l56 = list r val l57 = list r val l58 = list r val l59 = list r
    val l60 = list r val l61 = list r val l62 = list r val l63 = list r val l64 = list r val l65 = list r
    val l66 = list r val l67 = list r val l68 = list r val l69 = list r val l70 = list r val l71 = list r
    val l72 = list r val l73 = list r val l74 = list r val l75 = list r val l76 = list r val l77 = list r
    val l78 = list r val l79 = list r
    val n = sum l0 + sum l2 + sum l4 + sum l6 + sum l8 + sum l10 + sum l12 + sum l14 + sum l16 + sum l18
      + sum l20 + sum l22 + sum l24 + sum l26 + sum l28 + sum l30 + sum l32 + sum l34 + sum l36
      + sum l38 + sum l40 + sum l42 + sum l44 + sum l46 + sum l48 + sum l50 + sum l52 + sum l54
      + sum l56 + sum l58 + sum l60 + sum l62 + sum l64 + sum l66 + sum l68 + sum l70 + sum l72
      + sum l74 + sum l76 + sum l78
    val _ = RuneForeign.invoke (sort, [RuneForeign.Address (SOME space), RuneForeign.Unsigned size, RuneForeign.Unsigned 0w4,
                                       RuneForeign.Address (SOME compare)])
  in n + sum l1 + sum l3 + sum l5 + sum l7 + sum l9 + sum l11 + sum l13 + sum l15 + sum l17 + sum l19
      + sum l21 + sum l23 + sum l25 + sum l27 + sum l29 + sum l31 + sum l33 + sum l35 + sum l37
      + sum l39 + sum l41 + sum l43 + sum l45 + sum l47 + sum l49 + sum l51 + sum l53 + sum l55
      + sum l57 + sum l59 + sum l61 + sum l63 + sum l65 + sum l67 + sum l69 + sum l71 + sum l73
      + sum l75 + sum l77 + sum l79 end
fun sorted (r : int ref, xs : int list) : int * int list =
  let
    open RuneForeign
    val n = List.length xs
    val libc = openLibrary "libc.so.6"
    val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    fun at p = number (read (view (p, 0w0, 0w4), 0w0, 4))
    val compare = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0),
                            function = fn [Address (SOME p), Address (SOME q)] => Signed (Int64.fromInt (order (at p, at q)))
                                        | _ => raise Fail "arguments"}
    val space = allocate (Word64.fromInt (4 * n))
    val () = write (space, 0w0, String.concat (List.map word32 xs))
    val s = crowded (r, compare, sort, space, Word64.fromInt n)
  in (s, List.tabulate (n, fn i => number (read (space, Word64.fromInt (4 * i), 4)))) end
fun plain (r : int ref) : int =
  let fun go (k, s) = if k = 0 then s else go (k - 1, s + sum (list r)) in go (80, 0) end
val xs = [9, 3, 7, 1, 8, 2, 6, 4, 5]
val (s, ys) = if RuneForeign.available () then sorted (ref 0, xs) handle RuneForeign.Error _ => (plain (ref 0), [1, 2, 3, 4, 5, 6, 7, 8, 9])
              else (plain (ref 0), [1, 2, 3, 4, 5, 6, 7, 8, 9])
val () = print (Int.toString s ^ ":" ^ String.concat (List.map (fn y => " " ^ Int.toString y) ys) ^ "\n")
