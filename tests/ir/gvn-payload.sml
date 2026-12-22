(* dump: --passes=trees,shake,gvn --dump-after=gvn *)
(* What the value numbering on Low (gvn; ir-and-optimization M4, D10 B)
   does not share: an exception's payload, whose type Low's exnarg does
   not say. In same, where x is A's and y is not, x is tested again, for
   B, and its payload taken again, at B's type: the same bits as A's, but
   a value of datatype u, not t, which the shapes' lint holds each use to
   (ClInterp.isEq of lib/language/lisp, which it refused). The exception's
   constructor, read for each test, is shared. *)
datatype t = T of int * int
datatype u = U of int * int
exception A of t and B of u
fun left (T (a, _)) = a
fun right (U (_, b)) = b
fun same (x : exn, y : exn) =
  case (x, y) of
    (A p, A q) => left p + left q
  | (B p, B q) => right p + right q
  | _ => 0
val r = same (A (T (1, 2)), B (U (3, 4))) + same (B (U (5, 6)), B (U (7, 8)))
