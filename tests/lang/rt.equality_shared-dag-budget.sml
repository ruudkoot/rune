(* = on values that share, at the default level: = of a datatype is there
   a function of its own (docs/ir.md, equality), compiled code that walks
   every path, and so takes at most 2^20 steps of a comparison before it
   gives the whole of it to the runtime's walk, which compares a pair of
   shared values once (rt.equality_shared-dag, the walk alone at -O0).
   Node (t, t) 60 deep is 2^61 - 1 pairs as a tree: each comparison
   below runs out of its budget, equal, unequal at the last leaf of the
   last path, which the compiled steps never reach, and 1000 deep
   (ir-and-optimization M2). *)
datatype tree = Leaf | Leaf' | Node of tree * tree
fun make (0, leaf) = leaf
  | make (n, leaf) = let val t = make (n - 1, leaf) in Node (t, t) end
val left = make (60, Leaf)
fun last (0, _) = Leaf'
  | last (n, Node (l, r)) = Node (l, last (n - 1, r))
  | last (_, t) = t
val () = print (Bool.toString (left = make (60, Leaf)) ^ "\n")
val () = print (Bool.toString (left = last (60, make (60, Leaf))) ^ "\n")
val () = print (Bool.toString (make (1000, Leaf) = make (1000, Leaf)) ^ "\n")
