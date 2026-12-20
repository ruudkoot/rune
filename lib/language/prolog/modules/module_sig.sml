(* Unified module IR and resolver for ISO/IEC 13211-2:2000 and Quintus/SWI
   Prolog modules.

   Supports strict ISO/IEC 13211-2:2000 (`module/1`..`end_module/1`,
   `body/1`..`end_body/1`, strict `M:Goal` encapsulation) as the default mode
   and Quintus/SWI file-scoped modules (`module/2`, `use_module/1,2`,
   `reexport/1,2`, operator exports, DCG exports, `except`/`as`, `library/1`
   search paths) behind `Quintus` (`--modules=quintus`).

   Area: Compiler and languages *)
signature PL_MODULE =
sig
  (* Active module system semantics. *)
  datatype module_mode =
      Iso13211_2  (* strict ISO/IEC 13211-2:2000 modules (default) *)
    | Quintus     (* Quintus/SWI file-scoped modules (`--modules=quintus`) *)

  (* Unqualified predicate indicator `name/arity`. *)
  type pi = {name : string, arity : int}

  (* Module-qualified predicate indicator `module:name/arity`. *)
  type qual_pi = {module : string, name : string, arity : int}

  (* Meta-predicate argument annotation from `:- meta_predicate/1`. *)
  datatype meta_arg =
      MetaGoal of int  (* goal extended with `0..9` extra arguments *)
    | MetaColon        (* module-sensitive term (`:`) *)
    | MetaDcg          (* DCG grammar-body argument (`//`) *)
    | MetaExistential  (* existential goal (`^`) *)
    | MetaNormal       (* non-meta argument (`+`, `-`, `?`, `*`, `_`) *)

  (* Parsed `:- meta_predicate/1` declaration for a single predicate. *)
  type meta_spec = {
    name : string,
    arity : int,
    args : meta_arg list,
    span : PlSource.span
  }

  (* Exported predicate metadata in a module interface or export list. *)
  type export_pred_info = {
    name : string,
    arity : int,
    isDcg : bool,
    span : PlSource.span
  }

  (* Exported operator metadata in a module interface or export list. *)
  type export_op_info = {
    priority : int,
    fixity : PlOp.fixity,
    name : string,
    span : PlSource.span
  }

  (* Entity exported by a module. *)
  datatype export_spec =
      ExportPred of export_pred_info  (* exported predicate or DCG nonterminal *)
    | ExportOp of export_op_info      (* exported operator *)

  (* Imported predicate binding in a module. *)
  type import_pred_info = {
    fromModule : string,
    origName : string,
    localName : string,
    arity : int,
    origin : qual_pi,
    span : PlSource.span
  }

  (* Imported operator binding in a module. *)
  type import_op_info = {
    fromModule : string,
    priority : int,
    fixity : PlOp.fixity,
    name : string,
    span : PlSource.span
  }

  (* Entity imported into a module. *)
  datatype import_spec =
      ImportPred of import_pred_info  (* imported predicate with optional alias *)
    | ImportOp of import_op_info      (* imported operator *)

  (* Recorded `:- op/3` directive metadata on a module. *)
  type dir_op_info = {
    priority : int,
    fixity : PlOp.fixity,
    name : string,
    exported : bool,
    span : PlSource.span
  }

  (* Categorized directives preserved on a resolved module. *)
  datatype mod_directive =
      DirInit of PlAst.term * PlSource.span                  (* `:- initialization/1` *)
    | DirDynamic of pi * PlAst.term option * PlSource.span   (* `:- dynamic/1` with raw term if annotated *)
    | DirMultifile of pi * PlSource.span                     (* `:- multifile/1` *)
    | DirDiscontiguous of pi * PlSource.span                 (* `:- discontiguous/1` *)
    | DirTable of PlAst.term * PlSource.span                 (* `:- table/1` *)
    | DirChrConstraint of PlAst.term * PlSource.span         (* `:- chr_constraint/1` *)
    | DirChrType of PlAst.term * PlSource.span               (* `:- chr_type/1` *)
    | DirChrOption of PlAst.term * PlAst.term * PlSource.span (* `:- chr_option/2` *)
    | DirOp of dir_op_info                                   (* `:- op/3` *)
    | DirTransparent of pi * PlSource.span                   (* `:- module_transparent/1` *)
    | DirFlag of string * PlAst.term * PlSource.span         (* `:- set_prolog_flag/2` *)
    | DirOther of PlAst.term * PlSource.span                 (* any other directive *)

  (* Resolved definition metadata for one predicate in a module. *)
  type pred_def = {
    pi : pi,
    qualified : qual_pi,
    exported : bool,
    importedFrom : qual_pi option,
    isDynamic : bool,
    isMultifile : bool,
    isDiscontiguous : bool,
    isTransparent : bool,
    meta : meta_spec option,
    clauses : (PlAst.term * PlSource.span) list
  }

  (* Compact interface summary for separate compilation (`PlIface`). *)
  type iface = {
    name : string,
    mode : module_mode,
    exportedPreds : (pi * qual_pi) list,
    exportedOps : PlOp.entry list,
    exportedMeta : meta_spec list,
    dependencies : string list
  }

  (* A fully resolved Prolog module with qualified clauses and metadata. *)
  type resolved_module = {
    name : string,
    file : string,
    exports : export_spec list,
    imports : import_spec list,
    ops : PlOp.table,
    exportedOps : PlOp.entry list,
    metaPreds : meta_spec list,
    directives : mod_directive list,
    preds : pred_def list,
    clauses : (PlAst.term * PlSource.span) list,
    iface : iface
  }

  (* A fully resolved multi-module Prolog program. *)
  type resolved_program = {
    mode : module_mode,
    entryModule : string,
    modules : resolved_module list,
    allClauses : (PlAst.term * PlSource.span) list,
    initGoals : (string * PlAst.term * PlSource.span) list
  }

  (* Module resolver configuration including mode, parser state, and loader. *)
  type config = {
    mode : module_mode,
    parserState : PlParser.state,
    libraryPaths : string list,
    loadFile : string -> string option
  }

  (* Feature flags gating non-ISO extension directives during module
     resolution. *)
  type ext_flags = {
    allowTabling : bool,  (* allow `:- table/1` directives *)
    allowChr : bool       (* allow `:- chr_constraint/1`, `:- chr_type/1`, and `:- chr_option/2` *)
  }

  (* Raised on any ISO 13211-2 or Quintus module resolution error. *)
  exception ModuleError of {span : PlSource.span, kind : string, message : string}

  (* Default strict ISO/IEC 13211-2:2000 configuration with an empty loader. *)
  val strictIsoConfig : config

  (* Default Quintus/SWI configuration searching `share/rprolog/ext` and
     `share/rprolog/iso`. *)
  val quintusConfig : config

  (* Strict ISO extension flags with tabling and CHR directives disabled. *)
  val strictIsoExtFlags : ext_flags

  (* Extension flags with tabling and CHR directives enabled. *)
  val allExtFlags : ext_flags

  (* `resolveSource (cfg, file, src)` parses and resolves `src` under `cfg`.

     Applies per-module operator scoping while reading terms, loads referenced
     files via `cfg`, enforces export and encapsulation rules, and qualifies
     all clauses and meta-predicate arguments.

     Raises: `ModuleError` on module violations or `PlSource.SyntaxError` on
     parse errors. *)
  val resolveSource : config * string * string -> resolved_program

  (* `resolveSourceWith (cfg, ext, file, src)` parses and resolves `src` under
     `cfg` with explicit extension directive flags `ext`.

     Raises: `ModuleError` on module or disabled-extension violations or
     `PlSource.SyntaxError` on parse errors. *)
  val resolveSourceWith : config * ext_flags * string * string -> resolved_program

  (* `resolveItems (cfg, file, items)` resolves pre-parsed `items` under `cfg`.

     Raises: `ModuleError` on module violations. *)
  val resolveItems : config * string * PlAst.program_item list -> resolved_program

  (* `resolveItemsWith (cfg, ext, file, items)` resolves pre-parsed `items`
     under `cfg` with explicit extension directive flags `ext`.

     Raises: `ModuleError` on module or disabled-extension violations. *)
  val resolveItemsWith : config * ext_flags * string * PlAst.program_item list -> resolved_program

  (* `findModule (prog, name)` looks up a resolved module named `name`. *)
  val findModule : resolved_program * string -> resolved_module option

  (* `isExported (m, pi)` is `true` when `m` exports predicate `pi`. *)
  val isExported : resolved_module * pi -> bool

  (* `resolveFileSpec (cfg, fromFile, spec, sp)` resolves a file specification.

     Supports plain atom paths, slash-separated paths, and `library(Name)`
     searched across `libraryPaths` in `cfg`.

     Raises: `ModuleError` if `spec` is not a valid file specification. *)
  val resolveFileSpec : config * string * PlAst.term * PlSource.span -> (string * string) option

  (* `formatError {span, kind, message}` formats a module error diagnostic. *)
  val formatError : {span : PlSource.span, kind : string, message : string} -> string
end
