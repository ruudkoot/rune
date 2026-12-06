(* dump: --passes=trees --dump-after=translate *)
(* A column of int constants as a decision tree, one constant at a time:
   the first row's, 1 -- where the value is 1, the rows of 1 and the wild
   ones; where it is not, the rest --, then 2, whose rows are the second
   and the fourth, after a wild one. The first row left then tests the
   pair's second field, so the rest is a tree of its own, which tests the
   first field again for 3. Each constant's rows are found in one walk
   over the column (big-adts M4). *)
fun f (1, _) = 0
  | f (2, 0) = 1
  | f (_, 7) = 2
  | f (2, 9) = 3
  | f (3, _) = 4
  | f _ = 5
val r = f (2, 9)
