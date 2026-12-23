(* dump: --with-passes=hoist --dump-after=hoist *)
(* What stays where it is (hoist): a field of one of two constructors, read
   under the test of its tag, which a value of the other has not (weight);
   those the loop may end before it reads, and after (find); one alone,
   after the loop's test, which a loop that ends at once never read (one);
   and those of a value that changes (swap). *)
datatype tree = Leaf | Node of int * int
fun weight (t, i, s) = if i = 0 then s else case t of Leaf => weight (t, i - 1, s) | Node (a, b) => weight (t, i - 1, s + a + b)
fun find (m : int * int, i) = if i = 0 then false else if #1 m + #2 m = i then true else find (m, i - 1)
fun one (m : int * int, i, s) = if i = 0 then s else one (m, i - 1, s + #1 m)
fun swap (m : int * int, i, s) = if i = 0 then s else swap (if i = 5 then (#2 m, #1 m) else m, i - 1, s + #1 m)
val r = (weight (Leaf, 3, 0), weight (Node (1, 2), 3, 0), find ((1, 2), 9), one ((1, 2), 3, 0), swap ((1, 2), 3, 0))
