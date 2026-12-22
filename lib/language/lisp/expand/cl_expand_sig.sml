(* Full ANSI Common Lisp macroexpander and compile-time evaluator interface
   (docs/plans/language/lisp.md, M5).

   Expands surface Common Lisp forms into direct-style `ClCore.program` /
   `ClCore.cl_exp`, executing compile-time macroexpanders via `ClInterp`.
   Covers all 25 ANSI special operators, `defmacro`/`macrolet`,
   `symbol-macrolet`/`define-symbol-macro`, `define-compiler-macro`,
   `*macroexpand-hook*`, exact CLHS section 3.2.3.1 `EVAL-WHEN` processing-mode
   transitions, declarations, backquote expansion, and `CL:NIL` duality.

   Area: Compiler and languages *)
signature CL_EXPAND =
sig
  (* ---- Exceptions, modes, and metadata types ---- *)

  (* Raised on syntax, macroexpansion, binding, or declaration errors. *)
  exception ExpandError of ClSource.span * string

  (* `formatError (sp, msg)` formats an expansion error as
     `FILE:LINE:COL: expand error: MSG`. *)
  val formatError : ClSource.span * string -> string

  (* Top-level evaluation and `compile-file` processing mode (CLHS section 3.2.3.1). *)
  datatype processing_mode =
      EvalLoad         (* `eval` / `load` mode: evaluates `:execute` forms *)
    | CompileFileCTT   (* `compile-file` compile-time-too mode *)
    | CompileFileNCT   (* `compile-file` not-compile-time mode *)

  (* Action determined by the CLHS section 3.2.3.1 `EVAL-WHEN` matrix. *)
  datatype eval_when_action =
      ActionCTT        (* process body as top-level forms in `CompileFileCTT` *)
    | ActionNCT        (* process body as top-level forms in `CompileFileNCT` *)
    | ActionEvaluate   (* evaluate body at compile time only; emit `NIL` *)
    | ActionDiscard    (* neither evaluate nor emit *)

  (* Parsed `EVAL-WHEN` situation flags. *)
  type eval_when_situations = {
    compileToplevel : bool,
    loadToplevel : bool,
    execute : bool
  }

  (* Function inlining declaration status (`inline` / `notinline`). *)
  datatype inline_status =
      InlineDefault    (* no explicit `inline` or `notinline` declaration *)
    | InlineYes        (* declared `inline` *)
    | InlineNo         (* declared `notinline`; suppresses compiler macros *)

  (* Compiler optimization priorities (`0..3`) from `optimize` declarations. *)
  type optimize_settings = {
    speed : int,
    safety : int,
    space : int,
    debug : int,
    compilationSpeed : int
  }

  (* Compiled macro transformer entry exported for FASL and `ClIface`. *)
  type exported_macro = {
    name : ClCore.sym_ref,
    core : ClCore.cl_lam
  }

  (* Mutable/persistent expander environment holding lexical/global bindings,
     declarations, package registry, and expand-time `ClInterp.vm` state. *)
  type env

  (* Result of expanding a sequence of top-level forms or source text. *)
  type expand_result = {
    program : ClCore.program,
    macros : exported_macro list,
    env : env,
    maxStamp : int,
    maxLamId : int,
    warnings : string list
  }

  (* ---- Environment construction and queries ---- *)

  (* `initialEnv reg` creates an ANSI Common Lisp expander environment over
     package registry `reg`. *)
  val initialEnv : ClPackage.registry -> env

  (* `initialEnvWithReader cfg` creates an expander environment synchronized
     with reader configuration `cfg` (including `#.` read-time evaluation). *)
  val initialEnvWithReader : ClReader.config -> env

  (* `pkgRegistry e` returns the `ClPackage.registry` associated with `e`. *)
  val pkgRegistry : env -> ClPackage.registry

  (* `currentPackage e` returns the active compile-time package of `e`. *)
  val currentPackage : env -> ClPackage.package

  (* `setCurrentPackage (e, pkg)` sets the active package of `e` (and its
     attached reader config, if any). *)
  val setCurrentPackage : env * ClPackage.package -> env

  (* `interpVm e` returns the compile-time `ClInterp.vm` used by `e`. *)
  val interpVm : env -> ClInterp.vm

  (* `getMacroexpandHook e` returns the current `*macroexpand-hook*` function
     value in `e`. *)
  val getMacroexpandHook : env -> ClInterp.value

  (* `setMacroexpandHook (e, fnVal)` sets `*macroexpand-hook*` in `e`. *)
  val setMacroexpandHook : env * ClInterp.value -> unit

  (* `isSpecialVar (e, sym)` returns `true` iff `sym` is currently special
     (globally proclaimed or lexically declared) in `e`. *)
  val isSpecialVar : env * ClSym.sym -> bool

  (* `inlineStatus (e, fnName)` returns the active `inline`/`notinline`
     declaration for `fnName` in `e`. *)
  val inlineStatus : env * ClCore.fun_name -> inline_status

  (* `varTypeDecl (e, sym)` returns the declared type specifier datum for
     variable `sym` in `e`, if any. *)
  val varTypeDecl : env * ClSym.sym -> ClReader.spanned option

  (* `funFtypeDecl (e, fnName)` returns the declared `ftype` specifier datum
     for `fnName` in `e`, if any. *)
  val funFtypeDecl : env * ClCore.fun_name -> ClReader.spanned option

  (* `isIgnored (e, sym)` returns `true` iff `sym` is declared `ignore` or
     `ignorable` in `e`. *)
  val isIgnored : env * ClSym.sym -> bool

  (* `isDynamicExtent (e, sym)` returns `true` iff `sym` is declared
     `dynamic-extent` in `e`. *)
  val isDynamicExtent : env * ClSym.sym -> bool

  (* `optimizeSettings e` returns the active `optimize` quality levels in `e`. *)
  val optimizeSettings : env -> optimize_settings

  (* `customDeclarations e` returns all custom declaration identifiers
     registered via `declaim`/`proclaim` `(declaration ...)` in `e`. *)
  val customDeclarations : env -> string list

  (* ---- EVAL-WHEN matrix and ANSI introspection ---- *)

  (* `evalWhenTransition (mode, sits)` computes the CLHS section 3.2.3.1 action for
     processing mode `mode` and situations `sits`. *)
  val evalWhenTransition : processing_mode * eval_when_situations -> eval_when_action

  (* `macroFunction (e, sym)` returns the active macro expander function for
     `sym` in `e` (`macrolet` shadowing `flet`/`labels`, else global `defmacro`). *)
  val macroFunction : env * ClSym.sym -> ClInterp.value option

  (* `compilerMacroFunction (e, fnName)` returns the active compiler-macro
     expander for `fnName` in `e` (`NONE` when lexically shadowed). *)
  val compilerMacroFunction : env * ClCore.fun_name -> ClInterp.value option

  (* `macroexpand1 (e, form)` performs one step of macro or symbol-macro
     expansion in `e`, returning `(form', didExpand)`.

     Raises: `ExpandError` if macro execution signals an error or fails. *)
  val macroexpand1 : env * ClReader.spanned -> ClReader.spanned * bool

  (* `macroexpand (e, form)` repeatedly expands `form` via `macroexpand1` until
     no further macro or symbol-macro expansion applies.

     Raises: `ExpandError` on infinite expansion or transformer errors. *)
  val macroexpand : env * ClReader.spanned -> ClReader.spanned * bool

  (* `expandCompilerMacro (e, form)` invokes an applicable compiler macro if
     present and not `notinline`, returning `(form', false)` when declined.

     Raises: `ExpandError` if compiler-macro execution signals an error. *)
  val expandCompilerMacro : env * ClReader.spanned -> ClReader.spanned * bool

  (* `expandBackquote (reg, form)` expands a backquoted datum (`quasiquote`,
     `unquote`, `unquote-splicing`, `unquote-nsplicing`) into standard CL forms.

     Raises: `ExpandError` on invalid backquote/unquote nesting or syntax. *)
  val expandBackquote : ClPackage.registry * ClReader.spanned -> ClReader.spanned

  (* `constantp (e, form)` returns `true` iff `form` is constant in `e`
     (self-evaluating, `quote`, or constant variable). *)
  val constantp : env * ClReader.spanned -> bool

  (* `specialOperatorP sym` returns `true` iff `sym` names one of the 25 ANSI
     Common Lisp special operators. *)
  val specialOperatorP : ClSym.sym -> bool

  (* ---- Expansion and compile-time evaluation ---- *)

  (* `expandTopLevel (e, mode, forms)` expands top-level forms `forms` under
     processing mode `mode`.

     Raises: `ExpandError` on syntax, macro, binding, or declaration errors. *)
  val expandTopLevel : env * processing_mode * ClReader.spanned list -> expand_result

  (* `expand (e, forms)` expands top-level forms `forms` in `EvalLoad` mode.

     Raises: `ExpandError` on syntax, macro, binding, or declaration errors. *)
  val expand : env * ClReader.spanned list -> expand_result

  (* `expandCompileFile (e, forms)` expands top-level forms `forms` starting in
     `CompileFileNCT` mode per CLHS section 3.2.3.1.

     Raises: `ExpandError` on syntax, macro, binding, or declaration errors. *)
  val expandCompileFile : env * ClReader.spanned list -> expand_result

  (* `expandOne (e, form)` expands a single form `form` into a `ClCore.cl_exp`
     and updated environment `e'`.

     Raises: `ExpandError` on syntax, macro, binding, or declaration errors. *)
  val expandOne : env * ClReader.spanned -> ClCore.cl_exp * env

  (* `expandSource (e, file, src)` reads and expands UTF-8 Common Lisp source
     `src` incrementally in `EvalLoad` mode (handling `in-package`/`defpackage`).

     Raises: `ClReader.ReadError` or `ExpandError`. *)
  val expandSource : env * string * string -> expand_result

  (* `expandCompileFileSource (e, file, src)` reads and expands `src`
     incrementally in `CompileFileNCT` mode per CLHS section 3.2.3.1.

     Raises: `ClReader.ReadError` or `ExpandError`. *)
  val expandCompileFileSource : env * string * string -> expand_result

  (* `expandStdlibSource (e, file, src)` reads and expands `src` incrementally in
     `CompileFileCTT` mode.

     Definitions and `(:compile-toplevel :load-toplevel)` blocks both execute at
     expand time and emit into the runtime program.

     Raises: `ClReader.ReadError` or `ExpandError`. *)
  val expandStdlibSource : env * string * string -> expand_result

  (* `evalSource (e, file, src)` reads, expands, and evaluates `src` in `e`'s
     `ClInterp.vm`, returning the final form's values and updated `env`.

     Raises: `ClReader.ReadError` or `ExpandError`. *)
  val evalSource : env * string * string -> ClInterp.value list * env

  (* ---- Runtime eval-bridge integration hooks ---- *)

  (* `setExternalMacroHook fnOpt` installs a fallback global macro lookup
     callback consulted after lexical and local `globalMacros` bindings. *)
  val setExternalMacroHook : (ClSym.sym -> ClInterp.value option) -> unit

  (* `setExternalInlineHook fnOpt` installs a fallback global `inline`/`notinline`
     lookup callback consulted after lexical and local `globalInlines` declarations. *)
  val setExternalInlineHook : (ClCore.fun_name -> inline_status option) -> unit

  (* `setExternalOpaqueStrHook fnOpt` installs a callback extracting the string
     payload of an opaque bridge marker symbol.

     Used so docstrings and string designators remain recognized in syntax forms. *)
  val setExternalOpaqueStrHook : (ClSym.sym -> string option) -> unit

  (* `setExternalOpaqueValHook fnOpt` installs a callback converting an opaque
     bridge marker symbol back into its underlying `ClInterp.value`.

     Consulted when passing macro arguments into Lisp macro functions. *)
  val setExternalOpaqueValHook : (ClSym.sym -> ClInterp.value option) -> unit

  (* `setGlobalInlineKey (e, fnKey, status)` updates the global `inline`/`notinline`
     declaration table of `e` for canonical function key `fnKey`. *)
  val setGlobalInlineKey : env * string * inline_status -> unit

  (* `setInlineStatus (e, fnName, isInline)` sets the global inline status of
     `fnName` in `e` to `InlineYes` when `isInline` is `true`, or `InlineNo`
     when `isInline` is `false`. *)
  val setInlineStatus : env * ClCore.fun_name * bool -> unit

  (* `installLazyMacro (e, sym, thunk)` registers a lazy macro expander `thunk`
     for `sym` in `e`.

     Marks `sym` as a macro; `thunk ()` is forced at most once on first lookup
     and its resulting `ClInterp.value` is cached. *)
  val installLazyMacro : env * ClSym.sym * (unit -> ClInterp.value) -> unit

  (* `setBeforeVmHook (e, hook)` installs `hook` on `e` to run before entering
     the compile-time `ClInterp` VM for arbitrary user evaluation. *)
  val setBeforeVmHook : env * (unit -> unit) -> unit

  (* `setExternalEvalHooks hooksOpt` installs runtime eval, apply, and symbol
     lookup callbacks for compile-time evaluation in a booted Lisp runtime. *)
  val setExternalEvalHooks : {
    evalExp : ClCore.cl_exp -> ClInterp.outcome,
    apply : ClInterp.value * ClInterp.value list -> ClInterp.outcome,
    getMacroexpandHook : unit -> ClInterp.value option,
    getFun : ClCore.fun_name -> ClInterp.value option,
    opaqueToSpanned : exn * ClSource.span -> ClReader.spanned option,
    resolveUninternedSym : int -> ClSym.sym option
  } option -> unit

  (* `lookupUninternedSymById (e, symId)` returns `SOME (valId, sym)` if
     uninterned symbol `symId` is registered in `e`.

     `valId` is its interpreter symbol identifier. *)
  val lookupUninternedSymById : env * int -> (int * ClSym.sym) option

  (* `extractMacroEnv v` extracts the lexical expander environment carried by an
     opaque `&environment` value `v`, or `NONE` if `v` is not a macro environment. *)
  val extractMacroEnv : ClInterp.value -> env option

  (* `wrapMacroEnv e` wraps expander environment `e` as an opaque `&environment`
     `ClInterp.value`. *)
  val wrapMacroEnv : env -> ClInterp.value

  (* `undefGlobalMacro (e, sym)` removes any compile-time global macro entry
     for `sym` in `e`. *)
  val undefGlobalMacro : env * ClSym.sym -> unit

  (* `syncReaderConfig (e, cfg)` refreshes `e`'s attached reader configuration
     and active package from `cfg`. *)
  val syncReaderConfig : env * ClReader.config -> unit
end
