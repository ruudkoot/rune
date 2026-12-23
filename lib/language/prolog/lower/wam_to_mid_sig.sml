(* Direct WAM-lite to Rune `Mid.program` lowering with hybrid 2-continuation
   CPS, shift-free direct-style specialization, delimited control (`reset`/`shift`),
   and frozen SML support-layer linking (`docs/plans/language/prolog.md`,
   D3, D4, D12, D20-D22, M9b, and M18).

   `WamToMid` constructs `Mid.program` values directly in SML without passing
   through `MidText` parsing, registers `attr_entry`, `binding`, and `term` in
   `Ty` with exact alphabetical constructor tags matching `PlTerm`, and
   supports both whole-program standalone compilation and separate compilation
   into `Link.unitCode` units linked against `SupportAbi` layers.

   Area: Compiler and languages *)
signature WAM_TO_MID =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised when a WAM-lite program cannot be lowered (for example, an
     undefined procedure or missing support symbol). *)
  exception LowerError of string

  (* Registered `Ty` stamps and type handles for the shared `PlTerm` datatypes. *)
  type term_types = {
    attrEntryStamp : int, (* `Ty` stamp for `attr_entry` *)
    bindingStamp : int,   (* `Ty` stamp for `binding` *)
    termStamp : int,      (* `Ty` stamp for `term` *)
    attrEntryTy : Ty.ty,  (* `Mid` type `attr_entry` *)
    bindingTy : Ty.ty,    (* `Mid` type `binding` *)
    termTy : Ty.ty        (* `Mid` type `term` *)
  }

  (* Calling convention for an imported SML support function bound to a
     `Wam.Builtin` instruction. *)
  datatype builtin_conv =
      ConvTermToTerm   (* takes `term` argument(s) and returns `term` *)
    | ConvTermToBool   (* takes `term` argument(s) and returns `bool`; `false` fails *)
    | ConvTermToUnit   (* takes `term` argument(s) and returns `unit` *)
    | ConvUnitToTerm   (* takes `unit` and returns `term` *)
    | ConvUnitToUnit   (* takes `unit` and returns `unit` *)

  (* Explicit mapping from a `Wam.Builtin` name to an exported SML support
     symbol and its calling convention. *)
  type builtin_binding = {
    builtin : string,     (* `Wam.Builtin` instruction name *)
    symbol : string,      (* exported SML label in `SupportAbi.layer` *)
    conv : builtin_conv   (* ABI calling convention *)
  }

  (* Top-level execution mode emitted in the program's final `Mid.Do`. *)
  datatype entry_mode =
      EntryNone                       (* inert unit: return unit immediately *)
    | EntryLibrary                    (* library unit: intern atoms/functors, register preds, run `#init prog` *)
    | EntryInit                       (* execute `#init prog` goals in order *)
    | EntryFirst of Wam.pi            (* execute zero-arity `pi` for its first solution *)
    | EntryAll of Wam.pi * int option (* execute zero-arity `pi` for all solutions, with optional cap *)

  (* Procedure imported from an earlier compiled Prolog unit during separate
     compilation. *)
  type imported_proc = {
    pi : Wam.pi,              (* qualified predicate indicator *)
    cpsKey : Link.key,        (* link key of the 2-continuation CPS entry *)
    directKey : Link.key option, (* optional link key of the direct-style twin *)
    det : Wam.det             (* determinism classification of the imported procedure *)
  }

  (* Exported link keys for a compiled Prolog procedure. *)
  type exported_proc = {
    pi : Wam.pi,              (* qualified predicate indicator *)
    cpsKey : Link.key,        (* link key of the 2-continuation CPS entry *)
    directKey : Link.key option, (* optional link key of the direct-style twin *)
    det : Wam.det             (* determinism classification of the procedure *)
  }

  (* Options controlling WAM-lite to `Mid` lowering. *)
  type options = {
    standalone : bool,                  (* emit self-contained Mid runtime helpers *)
    support : SupportAbi.layer option,  (* optional frozen SML support layer *)
    builtins : builtin_binding list,    (* explicit builtin-to-support bindings *)
    importedProcs : imported_proc list, (* procedures imported from earlier Prolog units *)
    occursCheck : PlTerm.occurs_check,  (* initial ISO `occurs_check` flag mode *)
    swiMode : bool,                     (* initialize `PlSupport` with SWI extensions when `true` *)
    entry : entry_mode,                 (* top-level entry execution mode *)
    reportOutcome : bool,               (* print `SUCCESS`/`FAILURE`/`UNCAUGHT` summary on exit *)
    wakeupHook : Wam.pi option          (* optional wakeup predicate `hook(Mod, Attr, Val)` *)
  }

  (* Default standalone options (`standalone = true`, `EntryInit`,
     `PlTerm.OccursFalse`, `reportOutcome = false`). *)
  val defaultOptions : options

  (* Result of lowering a `Wam.program` directly to `Mid.program`. *)
  type lowered = {
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    procExports : {pi : Wam.pi, cpsName : string, directName : string option, det : Wam.det} list,
    termTypes : term_types
  }

  (* Options for separate compilation into a `Link.unitCode`. *)
  type unit_options = {
    identity : string, (* unique unit identity used in `Link.key` *)
    lower : options    (* lowering options *)
  }

  (* Imported module predicate alias registered at unit initialization. *)
  type meta_alias = {
    aliasMod : string,  (* importing module name *)
    aliasName : string, (* local predicate name in `aliasMod` *)
    arity : int,        (* predicate arity *)
    tgtMod : string,    (* defining module name *)
    tgtName : string,   (* defining predicate name in `tgtMod` *)
    exported : bool     (* whether `aliasMod` re-exports this predicate *)
  }

  (* Per-unit metadata controlling runtime initialization and cross-unit meta-call registration. *)
  type unit_meta = {
    initRuntime : bool,        (* call `PlSupport.rt_init*`/`rt_set_*` vs per-unit interning *)
    bootIso : bool,            (* mark `user` predicates as ISO boot fallbacks *)
    autoExt : bool,            (* mark exported predicates as auto-extension fallbacks *)
    exportedPis : Wam.pi list, (* module-exported predicates for ISO encapsulation *)
    aliases : meta_alias list, (* imported predicate aliases to register at startup *)
    synthesizeMetaCall : bool  (* synthesize decoupled `system:$meta_call*`, `$repeat`, `$call_compiled` *)
  }

  (* Default unit metadata matching whole-unit `compileUnit` (`initRuntime = true`, no registration). *)
  val emptyUnitMeta : unit_meta

  (* Runtime configuration payload applied non-destructively by a `rprolog:config` unit. *)
  type config_spec = {
    swiMode : bool,
    quintusMode : bool,
    unknownFail : bool,
    occursCheck : PlTerm.occurs_check,
    entryModule : string,
    extensions : string list
  }

  (* ---- Lowering and compilation ---- *)

  (* `registerTermTypes ()` allocates fresh `Ty` stamps for `attr_entry`,
     `binding`, and `term` and registers them via `Ty.bindDatatypeDirect` with
     alphabetical constructor tags matching `PlTerm`. *)
  val registerTermTypes : unit -> term_types

  (* `exportNumber name` computes a deterministic link-table export number
     above `65536` from export label `name`. *)
  val exportNumber : string -> int

  (* `lower (opts, prog)` lowers `prog` directly into a `Mid.program` and its
     import/export tables without invoking `MidText`.

     Raises: `LowerError` if `prog` references an undefined procedure or
     support symbol. *)
  val lower : options * Wam.program -> lowered

  (* `compileWhole (opts, prog)` lowers `prog` in whole-program mode through
     `MidPipeline` into a runnable `Code.program` for the current
     `CompilerSettings.target`.

     Raises: `LowerError` if lowering fails. *)
  val compileWhole : options * Wam.program -> Code.program

  (* `compileUnit (uopts, prog)` lowers `prog` in separate-compilation mode
     (`Pass.whole := false`), compiles it through `MidPipeline` with
     `Lower.knownBefore` and `MidLint.importedScheme`, and returns the
     resulting `Link.unitCode` alongside its exported procedure keys.

     Raises: `LowerError` if lowering fails or two exports collide on link
     number. *)
  val compileUnit : unit_options * Wam.program -> Link.unitCode * exported_proc list

  (* `lowerWithMeta (opts, umeta, prog)` lowers `prog` using `umeta` for decoupled registry init. *)
  val lowerWithMeta : options * unit_meta * Wam.program -> lowered

  (* `compileUnitWithMeta (uopts, umeta, prog)` compiles a unit using `umeta` metadata. *)
  val compileUnitWithMeta : unit_options * unit_meta * Wam.program -> Link.unitCode * exported_proc list

  (* `compileConfigUnit {identity, support, config}` builds a config unit calling `rt_configure`. *)
  val compileConfigUnit : {identity : string, support : SupportAbi.layer, config : config_spec} -> Link.unitCode

  (* `compileWholeWithSupport ({identity, lower, config}, prog)` compiles a
     merged whole `Wam.program` linked against `SupportAbi` as a single closed
     unit (`exports = []`), applying `rt_configure` before `#init prog`. *)
  val compileWholeWithSupport : {identity : string, lower : options, config : config_spec} * Wam.program -> Link.unitCode
end
