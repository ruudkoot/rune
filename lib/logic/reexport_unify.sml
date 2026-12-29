(* Syntactic unification, matching, anti-unification, E-unification modulo C,
   AC, AC1, and Boolean rings, and higher-order pattern unification,
   re-exported from `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature UNIFY = UNIFY

(* First-order, E-, and higher-order unification re-exported from
   `lib/logic/rewrite`.

   Implements: UNIFY *)
structure Unify : UNIFY =
struct
  open LogicRewriteCoreFriend.Unify
end
