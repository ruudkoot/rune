(* dump: --passes=shake,workers,simplify,inline,equality --dump-after=simplify *)
(* The budget of the equality functions (docs/ir.md, equality;
   ir-and-optimization M2): a type whose functions call one another
   without end -- tree, through its own fields -- has a worker that takes
   the steps left (2^20 from the wrapper) and gives back what is left, ~1
   where the values differ, or ~2 where none was left, which each caller
   returns as it is; the wrapper, put where `=` is, then gives the whole
   comparison to the runtime's walk (eq_walk, which Simplify makes no call
   of a function of again). A type whose functions end by its shape --
   shape, which the tree's worker compares by its wrapper -- has no
   budget, and its worker gives a bool. *)
datatype shape = Dot | Box of int * string
datatype tree = Leaf | Node of tree * shape * tree
fun sameShape (x : shape, y) = x = y
fun sameTree (x : tree, y) = x = y
val r = (sameShape (Box (1, "a"), Box (1, "a")), sameTree (Node (Leaf, Dot, Leaf), Node (Leaf, Dot, Leaf)))
