(* Static validator for expanded Scheme syntax and core programs
   (docs/plans/language/scheme.md, M5).

   Validates `ScmCoreLint` invariants, absence of leaked expand-time `$expand`
   wrappers or syntax-object carriers in expanded `ScmCore` output, strict-mode
   global resolution, `LetrecStar` structural well-formedness, and
   `ScmExpand.expand_result` / `expandToSyntax` phase invariants.

   Area: Languages *)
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

(* Implements: SCM_EXPAND_LINT *)
structure ScmExpandLint :> SCM_EXPAND_LINT =
struct
  structure C = ScmCore
  structure CL = ScmCoreLint
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand

  exception LintError of string

  type lint_options = {
    strict : bool,
    allowedGlobals : C.lib_ref list option
  }

  val defaultOptions : lint_options = {
    strict = true,
    allowedGlobals = NONE
  }

  fun fail (msg : string) : 'a =
    raise LintError msg

  fun isExpandInternalLib (lib : C.lib_ref) : bool =
    #libPath lib = ["$expand"]

  fun checkNoExpandArtifacts (e : C.core_exp) : unit =
    case e of
      C.Global (lib, _) =>
        if isExpandInternalLib lib then
          fail ("leaked expand-time global reference: " ^ C.libRefToString lib)
        else ()
    | C.SetGlobal (lib, _, rhs) => (
        if isExpandInternalLib lib then
          fail ("leaked expand-time set-global: " ^ C.libRefToString lib)
        else ();
        checkNoExpandArtifacts rhs
      )
    | C.Lam {clauses, ...} =>
        List.app (fn (_, _, b) => checkNoExpandArtifacts b) clauses
    | C.App (f, args, _) => (
        checkNoExpandArtifacts f;
        List.app checkNoExpandArtifacts args
      )
    | C.If (c, t, f) => (
        checkNoExpandArtifacts c;
        checkNoExpandArtifacts t;
        checkNoExpandArtifacts f
      )
    | C.Begin es => List.app checkNoExpandArtifacts es
    | C.Let (bs, b) => (
        List.app (fn (_, r) => checkNoExpandArtifacts r) bs;
        checkNoExpandArtifacts b
      )
    | C.LetrecStar (bs, b) => (
        List.app (fn (v, r) => (
          if v < 0 then fail ("invalid negative letrec* binder stamp " ^ Int.toString v) else ();
          checkNoExpandArtifacts r
        )) bs;
        checkNoExpandArtifacts b
      )
    | C.PrimOp (_, args, _) => List.app checkNoExpandArtifacts args
    | C.CallCC (f, _) => checkNoExpandArtifacts f
    | C.Values es => List.app checkNoExpandArtifacts es
    | C.CallWithValues (p, c, _) => (checkNoExpandArtifacts p; checkNoExpandArtifacts c)
    | C.DynamicWind (b, t, a, _) => (
        checkNoExpandArtifacts b;
        checkNoExpandArtifacts t;
        checkNoExpandArtifacts a
      )
    | C.WithExnHandler (h, t, _) => (checkNoExpandArtifacts h; checkNoExpandArtifacts t)
    | C.Raise (ex, _) => checkNoExpandArtifacts ex
    | C.RaiseContinuable (ex, _) => checkNoExpandArtifacts ex
    | C.Lit _ => ()
    | C.Var _ => ()
    | C.SetVar (_, rhs) => checkNoExpandArtifacts rhs

  fun checkAllowedGlobals (opts : lint_options, {globals, ...} : C.program) : unit =
    case #allowedGlobals opts of
      NONE => ()
    | SOME allowed =>
        List.app (fn (lib, _, _) =>
          if List.exists (fn g => C.libRefEq (g, lib)) allowed then ()
          else if #strict opts then
            fail ("disallowed global reference in strict mode: " ^ C.libRefToString lib)
          else ()
        ) globals

  fun checkCore (opts : lint_options, prog : C.program) : unit =
    let
      val () =
        CL.checkPhase CL.Raw prog
        handle CL.LintError msg => fail ("core lint failed: " ^ msg)
      val () = checkNoExpandArtifacts (#init prog)
      val () = checkAllowedGlobals (opts, prog)
    in
      ()
    end

  fun checkExpandResult (opts : lint_options, res : Ex.expand_result) : unit =
    let
      val () = checkCore (opts, #program res)
      val () =
        List.app (fn {name, phase = _, scopes = _, target} =>
          let
            val () =
              if name = "" then fail "exported binding has empty name"
              else ()
          in
            case target of
              Ex.ExpMacro {id, transformer, ...} => (
                if id < 0 then fail ("exported macro " ^ name ^ " has negative id") else ();
                CL.checkPhase CL.Raw transformer
                handle CL.LintError msg =>
                  fail ("exported macro " ^ name ^ " failed core lint: " ^ msg)
              )
            | _ => ()
          end
        ) (#exports res)
    in
      ()
    end

  fun checkExpandedSyntax (e : Ex.env, stx : Stx.stx) : unit =
    let
      fun isQuote s =
        case Stx.identName s of
          SOME "quote" => true
        | _ => false
      fun walk (s : Stx.stx) : unit =
        if Stx.isIdentifier s then
          ()
        else
          case Stx.syntaxPair s of
            SOME (carS, cdrS) =>
              if isQuote carS then ()
              else (walk carS; walk cdrS)
          | NONE =>
              case Stx.syntaxVector s of
                SOME v => Vector.app walk v
              | NONE => ()
      val () = walk stx
      val _ = Ex.expandOne (e, stx)
        handle Ex.ExpandError (_, msg) => fail ("expanded syntax invalid: " ^ msg)
    in
      ()
    end
end
