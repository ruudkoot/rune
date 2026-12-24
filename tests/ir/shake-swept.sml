(* dump: --passes=shake,lift,simplify,inline,once --dump-after=lift *)
(* What shake takes right after simplify (Shake.sweep; ir-and-optimization
   M4): step, called once, goes in loop, and halve, small, where it is
   called. The second lift, whose dump is the second, is given neither, nor
   does any pass after it work on them; the first has both. *)
fun halve (x : int) = x div 2
fun step (s : int, i : int) =
  let
    val a = s * 3 + i
    val b = a * a - s
    val c = halve b + a * 7
  in
    if c > 1000 then c mod 1000 else c - i
  end
fun loop (0, s) = s
  | loop (i, s) = loop (i - 1, step (s, i))
val r = loop (10, 1)
