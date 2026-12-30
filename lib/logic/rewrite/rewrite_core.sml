(* Pure lightweight term-rewriting and Knuth-Bendix completion umbrella
   (docs/plans/math/magma.md, P0.M2). *)

(* Term-rewriting and completion umbrella structure bundling `Signature`,
   `Term`, `TermOrder`, `Unify`, `Rewrite`, and `Completion`.

   Implements: REWRITE_CORE *)
structure RewriteCore : REWRITE_CORE =
struct
  structure Signature = Signature
  structure Term = Term
  structure HoTerm = HoTerm
  structure TermOrder = TermOrder
  structure Unify = Unify
  structure Rewrite = Rewrite
  structure Completion = Completion
end
