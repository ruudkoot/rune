(* dump: --passes=trees --dump-after=translate *)
(* A column of many int constants (big-adts M9): split by every one at
   once, as strings are -- the rows of none a join point (j1), which
   leaves reach, each constant's rows a branch, its body in the one leaf
   that reaches it (M6) -- and the value found among them, sorted, by
   halving with int_lt down to three tests, each of a constant (poly_eq)
   or of a dense run of 32 or more (a switch: SWITCHINT and its table,
   whose default is the test after it). Here 0 to 33 but 7 are a run, its
   hole the default's, and ~1000, 1000, 2000 and 3000 constants of their
   own: below 1000, ~1000 and the run; from it, the three. *)
fun f x =
  case x of
    0 => 0 | 1 => 1 | 2 => 2 | 3 => 3 | 4 => 4 | 5 => 5 | 6 => 6 | 8 => 8 | 9 => 9
  | 10 => 10 | 11 => 11 | 12 => 12 | 13 => 13 | 14 => 14 | 15 => 15 | 16 => 16 | 17 => 17
  | 18 => 18 | 19 => 19 | 20 => 20 | 21 => 21 | 22 => 22 | 23 => 23 | 24 => 24 | 25 => 25
  | 26 => 26 | 27 => 27 | 28 => 28 | 29 => 29 | 30 => 30 | 31 => 31 | 32 => 32 | 33 => 33
  | 1000 => 1 | 2000 => 2 | 3000 => 3 | ~1000 => 4 | _ => 5
val r = f 7
