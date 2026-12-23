(* The stack's limit passed (.vmargs: 1 MiB) by a recursion whose frames keep
   reals in raw slots, and caught (Runtime.catchStackLimit): the area beside
   the stack grows with it, past the limit with the reserve, and shrinks as
   that is given back, and the reals of the frames that stay -- the
   handler's, and those below it -- are what they were; ten rounds, each
   over a hundred frames that wait with reals of their own, then a recursion
   within the limit. A million frames at most, so that the run ends of
   itself where it is run without the limit. *)
exception Overflowed
(* n / 2 + 1 for each frame; one argument and no pair at any level, so that what the program allocates is the
   same however many frames the limit has room for, which are of another size in native code *)
fun deep n = if n = 0 then 0.0 else let val a = real n * 0.5 val b = real n + 1.0 in deep (n - 1) + b - a end
fun attempt (k, x) =
  let
    val p = x * 0.5 val q = x + real k
    val _ = Runtime.catchStackLimit Overflowed
    val r = (deep 1000000; 1.0) handle Overflowed => p * 2.0 - x   (* 0 *)
  in r + p + q end
(* k more frames below it, each with y across the call: x + (1 + 2 + ... + k) *)
fun over (0, k, x) = attempt (k, x)
  | over (n, k, x) = let val y = real n val z = over (n - 1, k, x) in z + y end
fun round k = print (Real.fmt (StringCvt.FIX (SOME 1)) (over (100, k, 10.0)) ^ "\n")   (* 5 + 10 + k + 5050 *)
val () = List.app round [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
val () = print (Real.fmt (StringCvt.FIX (SOME 1)) (deep 2000) ^ "\n")   (* 1000500 + 2000 *)
