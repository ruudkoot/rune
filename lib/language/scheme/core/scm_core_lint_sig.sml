(* Static validator for ScmCore programs and expressions
   (docs/plans/language/scheme.md, M6).

   Verifies lexical scope closure, `Lam` arity and parameter distinctness,
   `Let`/`LetrecStar` binder distinctness, valid `PrimOp` names and arities,
   valid `Global`/`SetGlobal` slot references, constant datum well-formedness
   (including `CGraph` bounds and Unicode scalar ranges), and post-pass
   invariants (`PostLetrec`, `PostAssignConv`, `PostLower`).

   Area: Compiler and languages *)
signature SCM_CORE_LINT =
sig
  (* Raised when a `ScmCore` AST violates structural or phase invariants. *)
  exception LintError of string

  (* Lowering phase whose invariants are enforced. *)
  datatype phase =
      Raw             (* any well-formed ScmCore program *)
    | PostLetrec      (* every `LetrecStar` binds only `Lam` expressions *)
    | PostAssignConv  (* zero `SetVar` nodes remain *)
    | PostLower       (* both `PostLetrec` and `PostAssignConv` hold *)

  (* `check prog` validates `prog` under `Raw` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val check : ScmCore.program -> unit

  (* `checkPhase ph prog` validates `prog` under phase `ph`.

     Raises: `LintError` on the first violated invariant. *)
  val checkPhase : phase -> ScmCore.program -> unit

  (* `checkExp e` validates a standalone closed expression `e` (with no globals)
     under `Raw` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val checkExp : ScmCore.core_exp -> unit

  (* `checkExpPhase ph e` validates a standalone closed expression `e` under
     phase `ph`.

     Raises: `LintError` on the first violated invariant. *)
  val checkExpPhase : phase -> ScmCore.core_exp -> unit
end
