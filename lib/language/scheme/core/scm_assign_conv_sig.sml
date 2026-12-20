(* Assignment conversion pass for ScmCore
   (docs/plans/language/scheme.md, M6).

   Boxes only lexical variables that appear as targets of `SetVar` using
   `$box`, `$box-ref`, and `$box-set!`, leaving immutable lexical variables
   as pure SSA bindings.

   Area: Compiler and languages *)
signature SCM_ASSIGN_CONV =
sig
  (* `assignedVars e` returns the set of variable stamps mutated by `SetVar` in `e`. *)
  val assignedVars : ScmCore.core_exp -> IntSet.set

  (* `convertExp e` eliminates every `SetVar` in `e` by boxing mutated locals. *)
  val convertExp : ScmCore.core_exp -> ScmCore.core_exp

  (* `convertProgram p` eliminates every `SetVar` in `p`. *)
  val convertProgram : ScmCore.program -> ScmCore.program
end
