(* Private friend bridge for `lib/logic` re-exports so demand loading resolves
   all signatures and structures cleanly without internal cycles (not exported). *)
structure LogicRewriteCoreFriend =
struct
  structure Signature : SIGNATURE = Signature
  structure Term : TERM = Term
  structure HoTerm : HO_TERM = HoTerm
  structure TermOrder : TERM_ORDER = TermOrder
  structure Unify : UNIFY = Unify
  structure Rewrite : REWRITE = Rewrite
  structure Completion : COMPLETION = Completion
end
