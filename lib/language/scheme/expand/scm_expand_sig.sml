(* Flatt sets-of-scopes hygienic macro expander interface
   (docs/plans/language/scheme.md, D5, D6, and M5).

   Supports R4RS (`--ext=r4rs-macros`), R5RS, and R7RS-small `syntax-rules`
   (including custom ellipsis, `_` wildcard, and `syntax-error`), and full R6RS
   `syntax-case` (`syntax`, `quasisyntax`, `unsyntax`, `unsyntax-splicing`,
   `with-syntax`, `datum->syntax`, `syntax->datum`, `bound-identifier=?`,
   `free-identifier=?`, `generate-temporaries`, `identifier-syntax`,
   `make-variable-transformer`, `syntax-violation`), with phase-indexed
   binding tables, explicit/implicit phasing, internal definition splicing with
   use-site scopes, expand-time `ScmInterp` execution guarded against `call/cc`
   escape, single-step `expand1`, and export metadata for `ScmIface`.

   Area: Compiler and languages *)
signature SCM_EXPAND =
sig
  (* ---- Exceptions and diagnostics ---- *)

  (* Raised on hygiene, phasing, pattern, template, or syntax errors during expansion. *)
  exception ExpandError of ScmSource.span * string

  (* `formatError (sp, msg)` formats an expansion error as `FILE:LINE:COL: syntax error: MSG`. *)
  val formatError : ScmSource.span * string -> string

  (* ---- Export metadata for separate compilation (`ScmIface`) ---- *)

  (* Target denoted by an exported binding at a given phase and scope set. *)
  datatype exported_target =
      ExpGlobal of ScmCore.lib_ref * int * string  (* runtime library global `(lib, slot, origName)` *)
    | ExpPrim of string * ScmCore.prim_arity       (* inline `ScmCore.PrimOp` primitive *)
    | ExpCore of string                            (* built-in core syntactic keyword *)
    | ExpMacro of {
        (* Unique transformer identifier. *)
        id : int,
        (* Whether the transformer is a variable transformer. *)
        isVarTrans : bool,
        (* Compiled transformer program. *)
        transformer : ScmCore.program,
        (* Scope sets referenced by the transformer. *)
        scopesUsed : ScmScopes.t list
      }  (* compiled hygienic syntax transformer *)

  (* Single phase-indexed export row serialized in `ScmIface` (M24). *)
  type exported_binding = {
    name : string,
    phase : int,
    scopes : ScmScopes.t,
    target : exported_target
  }

  (* ---- Expansion environments and results ---- *)

  (* Mutable/persistent expander environment holding phase-indexed bindings,
     dialect configuration, scope/stamp generators, and expand-time `ScmInterp` state. *)
  type env

  (* Output of expanding a sequence of top-level forms or a program. *)
  type expand_result = {
    program : ScmCore.program,
    exports : exported_binding list,
    env : env,
    maxStamp : int,
    maxLamId : int
  }

  (* `emptyEnv cfg` creates a minimal expander environment with no user or
     standard bindings (for building custom library environments). *)
  val emptyEnv : ScmDialect.config -> env

  (* `initialEnv cfg` creates the standard top-level expander environment for
     dialect configuration `cfg`. *)
  val initialEnv : ScmDialect.config -> env

  (* `r6rsBaseOnlyEnv phasing` creates an R6RS `(rnrs base)` environment.

     Includes phase-0 runtime forms and phase-1 `syntax-rules` and
     `identifier-syntax` for testing explicit vs. implicit phasing. *)
  val r6rsBaseOnlyEnv : ScmDialect.phasing -> env

  (* `r6rsCoreExports ()` returns export rows for `(rnrs base)` runtime forms
     at phase 0 (useful for explicit `(for ... expand)` and `(meta -1)` tests). *)
  val r6rsCoreExports : unit -> exported_binding list

  (* `r6rsSyntaxCaseExports ()` returns export rows for `(rnrs syntax-case)`
     at phase 0 (shifted by `+1` when imported `(for (rnrs syntax-case) expand)`). *)
  val r6rsSyntaxCaseExports : unit -> exported_binding list

  (* `importBindings (e, bs, phaseShift)` returns an environment extending `e`
     with exported bindings `bs` shifted by `phaseShift` phases. *)
  val importBindings : env * exported_binding list * int -> env

  (* `bindGlobal (e, name, phase, scopes, lib, slot)` binds `name` at `(phase, scopes)`
     to runtime global `(lib, slot)`. *)
  val bindGlobal : env * string * int * ScmScopes.t * ScmCore.lib_ref * int -> env

  (* `exportBindings (e, names)` extracts phase-indexed export metadata for `names`
     visible in `e`. *)
  val exportBindings : env * string list -> exported_binding list

  (* `shiftExports (bs, scopeDelta)` shifts all scope identifiers in `bs` by
     `scopeDelta` to avoid cross-unit scope collisions on import. *)
  val shiftExports : exported_binding list * int -> exported_binding list

  (* `maxScope e` returns the highest scope identifier allocated or imported in `e`. *)
  val maxScope : env -> ScmScopes.scope

  (* `freeIdentifierEq (e, phase, a, b)` tests R6RS `free-identifier=?` at
     `phase` in environment `e`. *)
  val freeIdentifierEq : env * int * ScmSyntaxObj.stx * ScmSyntaxObj.stx -> bool

  (* ---- Expansion entry points ---- *)

  (* `setHasLibraryHook f` registers the `(library ...)` predicate for `cond-expand`.

     Defaults to returning `false`; `ScmLibrary` sets this to query built-in,
     already-loaded, and discoverable `.sld`/`.sls` libraries. *)
  val setHasLibraryHook : (string list -> bool) -> unit

  (* `expand (e, forms)` expands top-level syntax forms `forms` in `e` into a
     validated `ScmCore.program` and export metadata.

     Raises: `ExpandError` on syntax, hygiene, phasing, or transformer errors. *)
  val expand : env * ScmSyntaxObj.stx list -> expand_result

  (* `expandOne (e, form)` expands a single syntax form `form` to a `ScmCore.core_exp`
     and updated environment `e'`.

     Raises: `ExpandError` on syntax, hygiene, phasing, or transformer errors. *)
  val expandOne : env * ScmSyntaxObj.stx -> ScmCore.core_exp * env

  (* `expand1 (e, form)` performs a single outermost macro or derived-form
     expansion step for REPL `,expand1`, returning `(form', didExpand)`.

     Raises: `ExpandError` on malformed macro syntax or transformer failure. *)
  val expand1 : env * ScmSyntaxObj.stx -> ScmSyntaxObj.stx * bool

  (* `expandToSyntax (e, form)` fully macro-expands `form` to core Scheme syntax
     forms for REPL `,expand` and `ScmExpandLint`.

     Raises: `ExpandError` on syntax, hygiene, phasing, or transformer errors. *)
  val expandToSyntax : env * ScmSyntaxObj.stx -> ScmSyntaxObj.stx

  (* `expandDatum (cfg, spannedList)` wraps `spannedList` as syntax objects and
     expands them in `initialEnv cfg`.

     Raises: `ExpandError` on syntax, hygiene, phasing, or transformer errors. *)
  val expandDatum : ScmDialect.config * ScmDatum.spanned list -> expand_result

  (* `expandSource (cfg, file, src)` reads UTF-8 Scheme source `src` under `cfg`
     and expands it into `expand_result`.

     Raises: `ScmReader.ReadError` or `ExpandError`. *)
  val expandSource : ScmDialect.config * string * string -> expand_result
end
