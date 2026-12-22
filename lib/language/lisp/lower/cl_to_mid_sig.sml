(* Direct-style `ClCore` to Rune `Mid.program` lowering with local `Join`/`Jump`
   and `Fun` loops, escaping `Handle`/`Raise` control transfers, shallow
   `SPECIAL` binding, and multiple-value return protocol (D19-D22, M8).

   Constructs `Mid.program` values directly in SML without passing through
   `MidText` parsing, registers `cl_val`, `cl_real`, `cl_fun`, and `cl_opaque`
   via `ClSupportAbi.registerClTypes`, and supports both standalone
   whole-program compilation and per-unit `.rbu` compilation linked against
   `ClSupportAbi` layers via `Link.unitCode` and `ClSupportAbi.linkWithSupport`.

   Area: Compiler and languages *)
signature CL_TO_MID =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised when a `ClCore` program cannot be lowered (for example, an
     invalid unit identity or missing support symbol). *)
  exception LowerError of string

  (* Registered `Ty` stamps and type handles matching `ClVal`. *)
  type cl_types = {
    clOpaqueTy : Ty.ty, (* `Mid` type `cl_opaque` *)
    clRealTy : Ty.ty,   (* `Mid` type `cl_real` *)
    clFunTy : Ty.ty,    (* `Mid` type `cl_fun` *)
    clTy : Ty.ty        (* `Mid` type `cl_val` *)
  }

  (* Function imported from an earlier compiled Lisp unit during separate
     compilation. *)
  type imported_fun = {
    name : ClCore.fun_name,
    key : Link.key,
    arity : int option,
    touchesMV : bool
  }

  (* Function exported by a compiled Lisp unit for downstream units. *)
  type exported_fun = {
    name : ClCore.fun_name,
    key : Link.key,
    arity : int option,
    touchesMV : bool
  }

  (* Top-level execution mode emitted in the program's final `Mid.Do`. *)
  datatype entry_mode =
      EntryRun      (* initialize runtime/LTV cells, run body, flush streams *)
    | EntryPrint    (* run body, print returned value(s) via `rt_print_val`, flush *)
    | EntryLibrary  (* initialize unit without printing and chain to next unit *)

  (* Options controlling `ClCore` to `Mid` lowering. *)
  type options = {
    support : ClSupportAbi.layer option,     (* frozen `bin/rlisp.support.layer` *)
    evalSupport : ClSupportAbi.layer option, (* optional `bin/rlisp.eval.layer` *)
    optOptions : ClOpt.options,              (* `ClOpt` pass configuration *)
    importedFuns : imported_fun list,        (* functions imported from earlier units *)
    entry : entry_mode,                      (* top-level entry execution mode *)
    initRuntime : bool                       (* call `ClSupport.rt_init ()` at entry *)
  }

  (* Default lowering options (`EntryRun`, `initRuntime = true`, `ClOpt.defaultOptions`). *)
  val defaultOptions : options

  (* Feature toggle enabling `Mid.JoinRec` loop lowering with unboxed accumulators
     (default `true`). *)
  val joinRecLoops : bool ref

  (* Result of lowering a `ClCore.program` directly to `Mid.program`. *)
  type lowered = {
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    funExports : {
      name : ClCore.fun_name,
      exportName : string,
      arity : int option,
      touchesMV : bool
    } list,
    evalReachable : bool,
    clTypes : cl_types
  }

  (* Options for separate compilation into a `.rbu` `Link.unitCode`. *)
  type unit_options = {
    identity : string, (* unique unit identity used in `Link.key` *)
    lower : options    (* lowering options *)
  }

  (* ---- Lowering and compilation ---- *)

  (* `exportNumber name` computes a deterministic link-table export number
     above `65536` from export label `name`. *)
  val exportNumber : string -> int

  (* `lower (opts, prog)` optimizes `prog` via `ClOpt` and lowers it directly
     in direct style into a `Mid.program` and its import/export tables without
     `MidText`.

     Raises: `LowerError` if `prog` references a missing support symbol or
     unsupported form. *)
  val lower : options * ClCore.program -> lowered

  (* `lowerWhole {lower, stdlib, user}` optimizes merged `stdlib` + `user` via
     `ClOpt.optimizeWholeMerged` and lowers the unified program while
     preserving subsystem initialization between `stdlib` and `user`.

     Raises: `LowerError` if `stdlib` or `user` references a missing support
     symbol or unsupported form. *)
  val lowerWhole : {
    lower : options,
    stdlib : ClCore.program,
    user : ClCore.program
  } -> lowered

  (* `compileMidUnit {identity, lower, lowered}` compiles an already-lowered
     `Mid.program` through `MidPipeline` for `CompilerSettings.target`,
     returning its `Link.unitCode` and exported function metadata.

     Raises: `LowerError` if `identity` is empty or compilation fails. *)
  val compileMidUnit : {
    identity : string,
    lower : options,
    lowered : lowered
  } -> {
    unit : Link.unitCode,
    funs : exported_fun list,
    evalReachable : bool
  }

  (* `compileUnit (uopts, prog)` optimizes, lowers, and compiles `prog` in
     separate-compilation mode into a `.rbu` `Link.unitCode`.

     Raises: `LowerError` if lowering fails or `identity` is empty. *)
  val compileUnit : unit_options * ClCore.program -> {
    unit : Link.unitCode,
    funs : exported_fun list,
    evalReachable : bool
  }

  (* `flushMidCaches ()` clears retained `MidPipeline` pass tables using a
     trivial dummy unit so whole-program linking does not keep dead IR live. *)
  val flushMidCaches : unit -> unit

  (* `compileWholeUnit {identity, lower, stdlib, user}` optimizes merged
     `stdlib` + `user` via `ClOpt.optimizeWholeMerged` and compiles the unified
     program into a single `.rbu` `Link.unitCode`.

     Raises: `LowerError` if lowering fails or `identity` is empty. *)
  val compileWholeUnit : {
    identity : string,
    lower : options,
    stdlib : ClCore.program,
    user : ClCore.program
  } -> {
    unit : Link.unitCode,
    funs : exported_fun list,
    evalReachable : bool
  }

  (* `compileAndLinkWhole (opts, prog, outPath)` compiles `prog` as a unit,
     links it with `support` (and `evalSupport` when `evalReachable` is `true`),
     and writes the executable `.rbc` file to `outPath`.

     Raises: `LowerError` if lowering or linking fails. *)
  val compileAndLinkWhole : options * ClCore.program * string -> unit
end
