(* = on values that share: Node (t, t) 60 deep is 61 objects in the heap
   and 2^61 - 1 pairs as a tree. The walk remembers the pairs it compares
   past its first 2^20 steps (union-find, docs/bytecode.md), so it answers
   in time near the objects', equal and unequal at the last leaf, where a
   walk of every pair would take centuries. Compiled at -O0: from -O1 = of
   a datatype is a function of its own, which walks every pair (docs/ir.md,
   equality; ir-and-optimization M2). *)
datatype tree = Leaf | Leaf' | Node of tree * tree
fun make (0, leaf) = leaf
  | make (n, leaf) = let val t = make (n - 1, leaf) in Node (t, t) end
val left = make (60, Leaf)
(* the same but at the last leaf of its last path *)
fun last (0, _) = Leaf'
  | last (n, Node (l, r)) = Node (l, last (n - 1, r))
  | last (_, t) = t
val () = print (Bool.toString (left = make (60, Leaf)) ^ "\n")
val () = print (Bool.toString (left = last (60, make (60, Leaf))) ^ "\n")
val () = print (Bool.toString (make (1000, Leaf) = make (1000, Leaf)) ^ "\n")
