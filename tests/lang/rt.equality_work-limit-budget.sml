(* --equality-work's limit at the default level: = of a datatype is there
   a function of its own (docs/ir.md, equality), compiled code that takes
   at most 2^20 steps -- a pair of nodes each -- of a comparison and then
   gives the whole of it to the runtime's walk, whose limit (this test's
   .vmargs) ends the run. Values of 2^21 - 1 pairs of nodes: the budget
   runs out, and the walk's 1,000,000 steps do. rt.equality_work-limit is
   the walk alone, at -O0 (ir-and-optimization M2). *)
datatype tree = Leaf | Node of tree * tree
fun make 0 = Leaf
  | make n = let val t = make (n - 1) in Node (t, t) end
val left = make 21
val right = make 21
val () = print (Bool.toString (left = right) ^ "\n")
