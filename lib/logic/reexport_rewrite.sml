(* First-order and AC-modulo term rewriting systems, verifiable rewrite proof
   chains, critical pairs, and Newman local-confluence checks, re-exported
   from `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature REWRITE = REWRITE

(* Term rewriting systems and confluence checks re-exported from
   `lib/logic/rewrite`.

   Implements: REWRITE *)
structure Rewrite : REWRITE =
struct
  open LogicRewriteCoreFriend.Rewrite
end
