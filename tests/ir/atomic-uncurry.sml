(* dump: --allow-prim --passes=shake,workers,simplify,uncurry --dump-after=uncurry *)
(* An atomic operation is not put off, nor done again (docs/ir.md, What
   fibers share): since reads c once, where it is given c, and makes a
   function that may be called any number of times, so it gets no twin of
   two parameters and no worker, while plus, which reads its ref once it
   has both, does: both, which gives a function its two arguments at once,
   gets a function of two parameters of plus, and since itself. And a ticket for a pair is not the pair: moved, whose
   parameter k is one, takes no fields of it in its place, and gives the
   swap the ticket it was given, while the pair p comes as two values. *)
type pair = int * int
fun since (c : int ref) = let val was = (_prim "atomic_get" : int ref -> int) c in fn (n : int) => n - was end
fun plus (c : int ref) (n : int) = !c + n
fun both (f : int ref -> int -> int, c : int ref) = f c 1 + f c 2
fun moved (c : pair ref, k : pair _prim "ticket", p : pair, n : int) =
  if n = 0 then (_prim "atomic_swap" : pair ref * pair _prim "ticket" * pair -> bool) (c, k, (#2 p, #1 p))
  else moved (c, k, (#2 p, #1 p + n), n - 1)
val c = ref 1
val r = both (since, c) + both (plus, c)
val d = ref (1, 2)
val s = moved (d, (_prim "atomic_ticket" : pair ref -> pair _prim "ticket") d, (3, 4), 5)
