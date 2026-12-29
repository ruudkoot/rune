(* Simply-typed higher-order signatures and locally nameless lambda terms,
   re-exported from `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature HO_TERM = HO_TERM

(* Simply-typed higher-order terms re-exported from `lib/logic/rewrite`.

   Implements: HO_TERM *)
structure HoTerm : HO_TERM =
struct
  open LogicRewriteCoreFriend.HoTerm
end
