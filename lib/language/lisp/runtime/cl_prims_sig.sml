(* Shared Common Lisp primitive table and direct-style execution for `ClSupport`
   and `ClEvalBridge` (docs/plans/language/lisp.md, M7, M10).

   Area: Compiler and languages *)
signature CL_PRIMS =
sig
  (* `hasPrim name` returns `true` iff `name` is registered in the shared primitive table. *)
  val hasPrim : string -> bool

  (* `primNames ()` returns all registered primitive names in sorted order. *)
  val primNames : unit -> string list

  (* `callPrim (name, args)` executes primitive `name` on `args` in direct style.

     Updates `ClControl.mvCount` / `ClControl.mvBuf` for multi-value primitives
     and signals Common Lisp conditions via `ClControl.error` on errors. *)
  val callPrim : string * ClVal.cl_val list -> ClVal.cl_val

  (* `numErrToCondition (opName, err, msg)` signals the ANSI condition matching `err`. *)
  val numErrToCondition : string * ClNum.num_err * string -> 'a

  (* `registerRuntimeMacro (sym, fnVal)` records compiled macro transformer
     `fnVal` for `sym` in the shared runtime macro registry. *)
  val registerRuntimeMacro : ClSym.sym * ClVal.cl_val -> unit

  (* `unregisterRuntimeMacro sym` removes any runtime macro transformer
     registered for `sym`. *)
  val unregisterRuntimeMacro : ClSym.sym -> unit

  (* `lookupRuntimeMacro sym` returns the compiled macro transformer for `sym`
     if registered, or `NONE`. *)
  val lookupRuntimeMacro : ClSym.sym -> ClVal.cl_val option

  (* `registerRuntimeInline (fnKey, isInline)` records a global `inline`
     or `notinline` declaration for canonical key `fnKey`.

     `true` records `inline`; `false` records `notinline` in the runtime table. *)
  val registerRuntimeInline : string * bool -> unit

  (* `lookupRuntimeInline fnKey` returns `SOME true` (`inline`), `SOME false`
     (`notinline`), or `NONE` (default) for canonical function key `fnKey`. *)
  val lookupRuntimeInline : string -> bool option

  (* `setRuntimeInlineHook hookOpt` installs a notification callback invoked
     whenever `registerRuntimeInline` updates the runtime inline table. *)
  val setRuntimeInlineHook : (string * bool -> unit) option -> unit

  (* `setRuntimeMacroHooks hooksOpt` installs runtime callbacks synchronized
     with the expander's global macro table for `$fboundp` and `$fmakunbound`. *)
  val setRuntimeMacroHooks : {
    hasMacro : ClSym.sym -> bool,
    undefMacro : ClSym.sym -> unit
  } option -> unit

  (* `parseTypeSpec spec` converts a CL type specifier string (atom or parenthesized
     compound specifier) into its runtime `ClVal.cl_val` representation. *)
  val parseTypeSpec : string -> ClVal.cl_val
end
