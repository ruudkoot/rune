(* Structural and semantic validator for WAM-lite programs
   (docs/plans/language/prolog.md, M7).

   Each rule has a short identifier prefixed in brackets to every error
   message, such as `[reg] in user:append/3 block 0: ...`.

   Area: Compiler and languages *)
signature WAM_LINT =
sig
  (* Raised when a WAM-lite program violates a validation rule; the message
     begins with `[RULE]`. *)
  exception LintError of string

  (* The list of validation rule names and one-line summaries checked by
     `check`, in deterministic order. *)
  val rules : (string * string) list

  (* `check prog` validates `prog` against every WAM-lite rule and returns
     `()` when valid.

     Raises: `LintError` at the first violation found. *)
  val check : Wam.program -> unit
end
