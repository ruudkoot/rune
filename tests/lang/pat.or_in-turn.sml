(* A match whose or-patterns have more choices of their alternatives than a
   decision tree is made for (2^11 and more) is made rule by rule: the
   first alternative that matches binds the variables, what follows it is
   there once, and where that fails the next rule is tried *)
datatype t = A | B of int | C of int * t
fun f (a, b, c, d, e, g, h, i, j, k, l) =
  case (a, b, c, d, e, g, h, i, j, k, l) of
    ((A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (B x | C (x, _))) => x
  | ((B x | C (x, _)), _, _, _, _, _, _, _, _, _, (A | B _ | C (_, A))) => 100 + x
  | (_, (C (_, (B x | C (_, B x))) | B x), _, _, _, _, _, _, _, _, _) => 200 + x
  | _ => ~1
fun say (x : int) = print (Int.toString x ^ " ")
val () = say (f (A, B 1, A, B 1, A, B 1, A, B 1, A, B 1, B 7))
val () = say (f (A, B 1, A, B 1, A, B 1, A, B 1, A, B 1, C (8, A)))
val () = say (f (B 2, A, A, A, A, A, A, A, A, A, A))
val () = say (f (C (3, A), A, A, A, A, A, A, A, A, A, C (9, A)))
val () = say (f (C (3, A), B 4, A, A, A, A, A, A, A, A, C (9, B 1)))
val () = say (f (A, C (0, B 5), A, A, A, A, A, A, A, A, A))
val () = say (f (A, C (0, C (0, B 6)), A, A, A, A, A, A, A, A, A))
val () = say (f (A, C (0, A), A, A, A, A, A, A, A, A, A))
(* the variables of the top level *)
val ((A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (A | B _), (B top | C (top, _))) =
  (A, A, A, A, A, A, A, A, A, A, C (11, A))
val () = print (Int.toString top ^ "\n")
