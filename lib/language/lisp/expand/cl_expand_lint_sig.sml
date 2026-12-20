(* Static invariant validator for Common Lisp macroexpansion, lambda lists,
   `EVAL-WHEN` modes, and expanded `ClCore` programs
   (docs/plans/language/lisp.md, M5).

   Checks lexical/dynamic scope integrity, non-constant `SpecBind`/`SpecSet`
   targets, `CLHS section 3.4` lambda-list kind rules, `CLHS section 3.2.3.1` `EVAL-WHEN`
   processing-mode consistency, duplicate binders, and delegates `ClCore`
   structural checks to `ClCoreLint`.

   Area: Compiler and languages *)
signature CL_EXPAND_LINT =
sig
  (* ---- Exceptions and options ---- *)

  (* Raised when an expanded program, lambda list, or `EVAL-WHEN` state
     violates an expander invariant. *)
  exception LintError of string

  (* Configuration options controlling core lowering phase and dynamic checks. *)
  type lint_options = {
    phase : ClCoreLint.phase,
    checkSpecials : bool
  }

  (* Default lint options: `phase = ClCoreLint.PostLower`, `checkSpecials = true`. *)
  val defaultOptions : lint_options

  (* ---- Validators ---- *)

  (* `checkCore (opts, prog)` validates expanded `ClCore.program` invariants and
     runs `ClCoreLint.checkPhase`.

     Raises: `LintError` on the first violated invariant. *)
  val checkCore : lint_options * ClCore.program -> unit

  (* `checkExpandResult (opts, res)` validates `#program res`, `#macros res`, and
     stamp/lambda-id bounds of `res`.

     Raises: `LintError` on the first violated invariant. *)
  val checkExpandResult : lint_options * ClExpand.expand_result -> unit

  (* `checkLambdaList (kind, parsed)` validates that `parsed` obeys all
     `CLHS section 3.4` structural and binder rules for `kind`.

     Raises: `LintError` on the first violated invariant. *)
  val checkLambdaList : ClLambdaList.kind * ClLambdaList.parsed -> unit

  (* `checkEvalWhen (mode, sits, action)` validates that `action` matches the
     exact `CLHS section 3.2.3.1` processing-mode transition for `(mode, sits)`.

     Raises: `LintError` if `action` disagrees with `CLHS section 3.2.3.1`. *)
  val checkEvalWhen :
    ClExpand.processing_mode * ClExpand.eval_when_situations * ClExpand.eval_when_action -> unit
end
