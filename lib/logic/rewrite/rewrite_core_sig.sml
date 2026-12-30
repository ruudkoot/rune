(* Pure lightweight term-rewriting and Knuth-Bendix completion umbrella extracted
   from `lib/logic` into `lib/logic/rewrite` with zero `lib/bdd`, `lib/dot`,
   `lib/pretty`, `SAT`, `FOL`, or `Modal` dependencies.

   Exports `Signature`, `Term`, `TermOrder`, `Unify`, `Rewrite`, and
   `Completion` directly for equational and universal-algebra consumers, while
   `lib/logic` re-exports them without duplication. Dedicated free-monoid and
   group string-rewriting (`KBMAG` / `RWSGroup`) stays specialized over integer
   word vectors inside `lib/math/group`.

   Area: Logic and solvers

   Equivalents: Magma `RewriteSystem`; GAP `KBMAG` (term-rewriting counterpart). *)
signature REWRITE_CORE =
sig
  (* Many-sorted algebraic signature declarations. *)
  structure Signature : SIGNATURE

  (* First-order terms, positions, substitutions, and equations. *)
  structure Term : TERM

  (* Higher-order simply typed lambda terms and pattern unification. *)
  structure HoTerm : HO_TERM

  (* Reduction orderings (KBO, LPO, RPO). *)
  structure TermOrder : TERM_ORDER

  (* Syntactic and AC unification over first-order terms. *)
  structure Unify : UNIFY

  (* Term rewriting, normalization, and confluence checks. *)
  structure Rewrite : REWRITE

  (* Classic, Huet, Ordered, and Peterson-Stickel AC Knuth-Bendix completion. *)
  structure Completion : COMPLETION
end
