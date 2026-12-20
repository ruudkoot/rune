(* Static validator for expanded Scheme syntax and core programs
   (docs/plans/language/scheme.md, M5).

   Validates `ScmCoreLint` invariants, absence of leaked expand-time `$expand`
   wrappers or syntax-object carriers in expanded `ScmCore` output, strict-mode
   global resolution, `LetrecStar` structural well-formedness, and
   `ScmExpand.expand_result` / `expandToSyntax` phase invariants.

   Area: Compiler and languages *)
signature SCM_EXPAND_LINT =
sig
  (* ---- Exceptions and options ---- *)

  (* Raised when an expanded program, export entry, or syntax form violates
     an expander invariant. *)
  exception LintError of string

  (* Configuration options controlling strictness and permitted runtime globals. *)
  type lint_options = {
    strict : bool,
    allowedGlobals : ScmCore.lib_ref list option
  }

  (* Default options: `strict = true`, `allowedGlobals = NONE`. *)
  val defaultOptions : lint_options

  (* ---- Validators ---- *)

  (* `checkCore (opts, prog)` validates expanded `ScmCore.program` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val checkCore : lint_options * ScmCore.program -> unit

  (* `checkExpandResult (opts, res)` validates both `#program res` and `#exports res`.

     Raises: `LintError` on the first violated invariant. *)
  val checkExpandResult : lint_options * ScmExpand.expand_result -> unit

  (* `checkExpandedSyntax (env, stx)` validates an expanded syntax tree from
     `ScmExpand.expandToSyntax` (no leaked macro keywords or stray wrappers).

     Raises: `LintError` on the first violated invariant. *)
  val checkExpandedSyntax : ScmExpand.env * ScmSyntaxObj.stx -> unit
end
