(* dump: --passes=shake,simplify,cse --dump-after=simplify *)
(* Simplify's CSE (the part cse; ir-and-optimization M4, D10 B). In f, the
   second a * b and a div b -- pure but for raising Overflow and Div -- are
   the first's variables, and so is the second #1 p, a field, and so the
   second sum is the first's; the second call of sq, whose summary is pure
   but for raising (Effects), is the first's value; and first (a, b), a
   call of a function that returns, raises nothing and changes nothing,
   whose value nothing uses, goes. In g, the second !a is the first's:
   nothing between writes a ref. In t, the second tuple (a, b) is the
   first: two equal immutable objects may be one (Runtime.same, R39). *)
fun sq (x : int) = x * x
fun first (x : int, _ : int) = x
fun f (a : int, b : int, p : int * int) =
  let
    val x = a * b + a div b + #1 p
    val y = a * b + a div b + #1 p
    val s = sq a + sq a
    val _ = first (a, b)
  in
    x + y + s
  end
fun g (a : int ref) = !a + !a
fun t (a : int, b : int) = let val p = (a, b) val q = (a, b) in (p, q) end
val r = f (3, 4, (5, 6)) + g (ref 7)
val u = t (8, 9)
