(* dump: --or-patterns --dump-after=mid *)
(* A rule whose or-patterns have 2^11 choices of their alternatives, more
   than a decision tree is made for (MatchComp.mostRows): matched rule by
   rule, a test for each alternative, and what follows an or-pattern a join
   point of what it binds. As a tree it had a leaf for each choice. *)
datatype bit = Z | O | N of int
fun f (a, b, c, d, e, g, h, i, j, k, l) =
  case (a, b, c, d, e, g, h, i, j, k, l) of
    ((Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O)) => 1
  | (N x, _, _, _, _, _, _, _, _, _, _) => x
  | _ => 0
