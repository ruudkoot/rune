(* dump: --passes=shake,simplify,noreturn --dump-after=simplify *)
(* The cut after a call that never returns (the part noreturn of simplify;
   ir-and-optimization M4, D5 A): fail raises on every path, and loop
   calls itself for ever, so each never returns (Effects): what follows
   their calls in f is cut, unreachable, the calls left where they were,
   not made tail calls, for their frames in a trace. A call of check,
   which may return, is not cut after; nor is a call of fail where what
   follows is no more than the cut would be: in g a jump to the join
   point that the other arm jumps to as well, in h a return of x. *)
exception E and F
fun fail (n : int) : int = if n > 0 then raise E else raise F
fun loop (n : int) : int = loop (n + 1)
fun check (n : int) : int = if n > 0 then n else raise E
fun f (x : int) =
  let
    val a = check x
  in
    if a > 2 then let val y = fail x in y * a + y div 3 end
    else let val z = loop x in z + a end
  end
fun g (x : int) =
  let
    val a = check x
    val y = if a > 2 then fail x else a + 1
  in
    y * 2
  end
fun h (x : int) = let val _ = fail x in x end
val r = (f 3 + g 2 + h 3) handle E => 0
