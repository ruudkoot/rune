(* Many-sorted first-order signatures with algebraic theory properties and
   general mixfix operator syntax declarations, re-exported from
   `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature SIGNATURE = SIGNATURE

(* Many-sorted first-order signatures re-exported from `lib/logic/rewrite`.

   Implements: SIGNATURE *)
structure Signature : SIGNATURE =
struct
  open LogicRewriteCoreFriend.Signature
end
