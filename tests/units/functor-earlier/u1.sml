(* the second unit: its own functor applied to the first unit's
   structure, and to one that opens it, and the first unit's functor
   applied to it -- each expanded here, where the argument's functions are
   cast to any at unit's types and back at int's, which the expansion folds
   by the function's scheme: mk's its copy's, last's in the first unit's
   basis (generated functor programs, earlier_unit_arg; the lint refused
   it). mk was the one function here until a unit copied an earlier one's
   small ones (5b1abafa40), and the compiler mutant M19 went unseen *)
functor F (X : sig val mk : int -> int val last : int * int -> int end) = struct
  fun mk n = X.mk n
  fun last (n, m) = X.last (n, m)
end
structure S = F (A)
structure B = struct open A end
structure T = F (B)
structure U = G (A)
val () = print (Int.toString (S.mk 1 + 10 * T.mk 2 + 100 * U.mk 3) ^ "\n")
val () = print (Int.toString (S.last (4, 0) + 10 * T.last (5, 0) + 100 * U.last (6, 0)) ^ "\n")
