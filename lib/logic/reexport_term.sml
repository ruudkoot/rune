(* Binder-free many-sorted first-order terms, positions, equations, and
   substitutions, re-exported from `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature TERM = TERM

(* Many-sorted first-order terms re-exported from `lib/logic/rewrite`.

   Implements: TERM *)
structure Term : TERM =
struct
  open LogicRewriteCoreFriend.Term
end
