(* Static validator for ClCore programs and expressions
   (docs/plans/language/lisp.md, M6).

   Verifies lexical scope closure (`LexRef`/`LexSet`), `Let` binder
   distinctness, `Lam` parameter stamp uniqueness and left-to-right
   init-form scoping, non-empty `Labels` unique ids, `Block`/`ReturnFrom` id
   scoping, `Tagbody`/`Go` segment id scoping, `LoadTimeValue` null-lexical-env
   closure, valid `PrimOp` names and arities, `Values` arity limit, constant
   datum well-formedness, and post-lowering escape invariants.

   Area: Compiler and languages *)
signature CL_CORE_LINT =
sig
  (* Raised when a `ClCore` AST violates structural or phase invariants. *)
  exception LintError of string

  (* Lowering phase whose invariants are enforced. *)
  datatype phase =
      Raw        (* any well-formed ClCore program *)
    | PostLower  (* additionally enforces `escapes = true` on non-local exits crossing closures or unwind boundaries *)

  (* `check prog` validates `prog` under `Raw` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val check : ClCore.program -> unit

  (* `checkPhase ph prog` validates `prog` under phase `ph`.

     Raises: `LintError` on the first violated invariant. *)
  val checkPhase : phase -> ClCore.program -> unit

  (* `checkExp e` validates a standalone closed expression `e` under `Raw` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val checkExp : ClCore.cl_exp -> unit

  (* `checkExpPhase ph e` validates a standalone closed expression `e` under phase `ph`.

     Raises: `LintError` on the first violated invariant. *)
  val checkExpPhase : phase -> ClCore.cl_exp -> unit
end
