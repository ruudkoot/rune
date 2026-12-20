(* R6RS `(library ...)` and top-level program support for `ScmLibrary`
   (docs/plans/language/scheme.md, D6, D10, M18).

   Implements R6RS sec. 7.1 library syntax and version/sub-version reference
   matching, R6RS `(export (rename (internal external) ...))` and
   `(import (for ... run | expand | (meta N)))` specifications, strict
   `<definition> ... <expression> ...` library body ordering, prohibition
   on mutating (`set!`) imported or exported bindings, built-in `(rnrs ...)`
   fallback exports, and expand-time VM dependency initialization.

   Area: Compiler and languages *)
signature SCM_R6RS_LIB =
sig
  (* ---- Exceptions and IR types ---- *)

  (* Raised on malformed R6RS library syntax, version mismatches, immutability
     violations, or invalid library body definition ordering. *)
  exception LibraryError of ScmSource.span * string

  (* Canonical library name components, e.g. `["rnrs", "base"]`. *)
  type lib_name = string list

  (* Exact non-negative integer library version components, e.g. `[6]`. *)
  type version = int list

  (* Sub-version constraint predicate for R6RS version references. *)
  datatype sub_ver_ref =
      SubVerExact of int
    | SubVerGe of int
    | SubVerLe of int
    | SubVerAnd of sub_ver_ref list
    | SubVerOr of sub_ver_ref list
    | SubVerNot of sub_ver_ref

  (* Library version constraint (`VerAny` when omitted; R6RS predicates otherwise). *)
  datatype version_ref =
      VerAny
    | VerExact of int list
    | VerSub of sub_ver_ref list
    | VerAnd of version_ref list
    | VerOr of version_ref list
    | VerNot of version_ref

  (* Export declaration item (`id` or `(rename internal external)`). *)
  datatype export_spec =
      ExportId of {name : string, span : ScmSource.span}
    | ExportRename of {internal : string, external : string, span : ScmSource.span}

  (* Composable phased import set shared with `ScmLibrary`. *)
  datatype import_set =
      ImpLib of {name : lib_name, verRef : version_ref, span : ScmSource.span}
    | ImpOnly of import_set * string list * ScmSource.span
    | ImpExcept of import_set * string list * ScmSource.span
    | ImpPrefix of import_set * string * ScmSource.span
    | ImpRename of import_set * (string * string) list * ScmSource.span
    | ImpFor of import_set * int list * ScmSource.span

  (* Parsed library definition IR shared by R7RS and R6RS. *)
  type library_def = {
    name : lib_name,
    version : version option,
    exports : export_spec list,
    imports : import_set list,
    body : ScmSyntaxObj.stx list,
    isR6rs : bool,
    sourceFile : string,
    span : ScmSource.span
  }

  (* Built-in/pre-registered library descriptor. *)
  type builtin_lib = {
    name : lib_name,
    version : version option,
    exports : ScmExpand.exported_binding list
  }

  (* ---- Formatting and path helpers ---- *)

  (* `validPathPart s` returns `true` iff `s` is safe as a single library path segment. *)
  val validPathPart : string -> bool

  (* `libNameToString name` formats `name` as `"(a b ...)"`. *)
  val libNameToString : lib_name -> string

  (* `libNameEq (a, b)` returns `true` iff `a` and `b` denote the same library name. *)
  val libNameEq : lib_name * lib_name -> bool

  (* `libNameKey name` returns a collision-free canonical string key for `name`. *)
  val libNameKey : lib_name -> string

  (* `versionToString ver` formats `ver` as `"(1 2 ...)"`. *)
  val versionToString : version -> string

  (* ---- Version parsing and matching ---- *)

  (* `parseSubVerRef stx` parses an R6RS `<sub-version reference>`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseSubVerRef : ScmSyntaxObj.stx -> sub_ver_ref

  (* `parseVersionRef stx` parses an R6RS `<version reference>`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseVersionRef : ScmSyntaxObj.stx -> version_ref

  (* `versionMatches (verOpt, verRef)` returns `true` iff `verOpt` satisfies `verRef`,
     treating `NONE` identically to `SOME []` per R6RS sec. 7.1. *)
  val versionMatches : version option * version_ref -> bool

  (* ---- Library names, export specs, and import specs ---- *)

  (* `parseLibName stx` parses a library name without a trailing version.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseLibName : ScmSyntaxObj.stx -> lib_name

  (* `parseLibNameAndVersion (allowVer, stx)` parses `(name ... [(ver)])`.

     Raises: `LibraryError` if `stx` is malformed or includes a version when `allowVer = false`. *)
  val parseLibNameAndVersion : bool * ScmSyntaxObj.stx -> lib_name * version option

  (* `parseLibRefWithVer (allowVer, stx)` parses `<library reference>` `(name ... [(ver-ref)])`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseLibRefWithVer : bool * ScmSyntaxObj.stx -> lib_name * version_ref

  (* `parseImportLevel stx` parses an R6RS `<import level>` (`run`, `expand`, or `(meta N)`).

     Raises: `LibraryError` if `stx` is invalid. *)
  val parseImportLevel : ScmSyntaxObj.stx -> int

  (* `parseR6rsImportSpec (cfg, stx)` parses an R6RS `<import spec>` enforcing that
     `(for ...)` appears only at the outer level.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseR6rsImportSpec : ScmDialect.config * ScmSyntaxObj.stx -> import_set

  (* `parseR6rsExportSpecs args` parses R6RS `<export spec>` items (`id` or
     `(rename (internal external) ...)`).

     Raises: `LibraryError` if any spec is malformed. *)
  val parseR6rsExportSpecs : ScmSyntaxObj.stx list -> export_spec list

  (* ---- R6RS library parsing and semantic checks ---- *)

  (* `scanR6rsLibraryName stx` returns `SOME name` if `stx` is an R6RS `(library ...)` form. *)
  val scanR6rsLibraryName : ScmSyntaxObj.stx -> lib_name option

  (* `parseR6rsLibrary (cfg, checkAllowed, sourceFile, stx)` parses an R6RS
     `(library (name ... [(ver)]) (export ...) (import ...) body ...)`.

     Raises: `LibraryError` on malformed syntax or standard segregation violations. *)
  val parseR6rsLibrary :
    ScmDialect.config *
    (ScmSource.span * ScmDialect.config * lib_name -> unit) *
    string *
    ScmSyntaxObj.stx -> library_def

  (* `checkR6rsLibraryBodyOrder (env, pubBindings, bodyForms, rawProg)` verifies
     R6RS sec. 7.1 `<definition> ... <expression> ...` ordering for a library body.

     Raises: `LibraryError` if a definition follows an expression. *)
  val checkR6rsLibraryBodyOrder :
    ScmExpand.env *
    (ScmExpand.exported_binding * int) list *
    ScmSyntaxObj.stx list *
    ScmCore.program -> unit

  (* `checkR6rsImmutability args` verifies that no `set!` mutates an imported
     binding (library or top-level program) or an exported binding (library).

     Raises: `LibraryError` on any mutation of an immutable binding. *)
  val checkR6rsImmutability : {
    isLibrary : bool,
    libName : lib_name,
    span : ScmSource.span,
    exportedStamps : (int * string) list,
    rawProg : ScmCore.program,
    exports : ScmExpand.exported_binding list
  } -> unit

  (* ---- Built-in R6RS libraries and expand-time VM initialization ---- *)

  (* `r6rsBuiltinLibs ()` returns fallback `(rnrs ... (6))` and `(rscheme core)`
     descriptors used when on-disk `.sls` files are absent. *)
  val r6rsBuiltinLibs : unit -> builtin_lib list

  (* `initUnitInExpandEnv (prog, env)` initializes compiled library unit `prog`
     into `env`'s expand-time `ScmInterp` VM. *)
  val initUnitInExpandEnv : ScmCore.program * ScmExpand.env -> ScmExpand.env
end
