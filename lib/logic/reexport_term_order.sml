(* Reduction and simplification orders (LPO, KBO, MPO) over first-order terms,
   re-exported from `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature TERM_ORDER = TERM_ORDER

(* First-order term reduction orders re-exported from `lib/logic/rewrite`.

   Implements: TERM_ORDER *)
structure TermOrder : TERM_ORDER =
struct
  open LogicRewriteCoreFriend.TermOrder
end
