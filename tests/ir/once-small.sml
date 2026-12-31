(* dump: --passes=shake,lift,simplify,inline,once --dump-after=simplify *)
(* g is called once, in h, and goes in there; h, small before, is then no
   longer put where it is called as it was, with a call of g, which would
   keep g beside its copy in h. *)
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
