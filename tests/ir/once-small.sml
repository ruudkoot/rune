(* dump: --passes=shake,lift,simplify,inline,once --dump-after=simplify *)
(* g is called once, in h, and goes in there. h was small before, and what it
   was is put where it is called all the same, with a call of g: the short way
   of a function in line, and the long way that it seldom goes a call. *)
fun keep (x : int) : int = if x = 0 then keep x else x
fun g x =
  let
    val a = x + 1 val b = a * 3 val c = b - 2 val d = c + a val e = d * 5
    val f = e - b val h = f + c val i = h * 7 val j = i - d
    val k = j + e val l = k * 9 val m = l - f
  in m + x end
fun h x = g (x + 1)
val r = h (keep 1)
val s = h (keep 2)
