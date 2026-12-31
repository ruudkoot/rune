(* dump: --allow-prim --fuel=0 --dump-after=uncurry *)
(* Uncurry counts its rewrites as every pass of Mid does (Pass.spend): with
   no fuel a curried function has no twin, and two calls in a row through a
   closure stay two (uncurry.sml has both made). *)
fun f x = fn y => (x, y)
val given = (_prim "ref_new" : (int -> int -> int * int) -> (int -> int -> int * int) ref) f
fun g (h : int -> int -> int * int) = case h 1 2 of (a, _) => a
val r = g ((_prim "ref_get" : (int -> int -> int * int) ref -> int -> int -> int * int) given)
