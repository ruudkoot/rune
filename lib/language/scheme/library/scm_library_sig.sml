(* Unified Scheme library system IR, R7RS-small `(define-library ...)`
   loader, `cond-expand`, `include`/`include-ci`/`include-library-declarations`,
   and unit linker (docs/plans/language/scheme.md, D10, D12, M14, M18).

   Provides the shared `ScmLibrary` intermediate representation used by both
   R7RS-small (`define-library`, `.sld`) and R6RS (`library`, `.sls`, M18),
   enforcing strict `--language` segregation (`(rnrs ...)` invisible in R7RS;
   `(scheme ...)` invisible in R6RS), opt-in SRFI gating (`--ext=srfi*`),
   circular import detection, and `ScmIface`-ready per-library compilation
   units (`M24`).

   Area: Compiler and languages *)
signature SCM_LIBRARY =
sig
  (* ---- Exceptions and diagnostics ---- *)

  (* Raised on malformed library syntax, missing or circular imports,
     unsatisfied `cond-expand`, missing `include` files, or standard
     segregation violations. *)
  exception LibraryError of ScmSource.span * string

  (* `formatError (sp, msg)` formats a library error as
     `FILE:LINE:COL: library error: MSG`. *)
  val formatError : ScmSource.span * string -> string

  (* ---- Library names, versions, and keys ---- *)

  (* Canonical library name components, e.g. `["scheme", "base"]` or
     `["srfi", "1"]`. *)
  type lib_name = string list

  (* Exact non-negative integer library version components, e.g. `[6]` or
     `[1, 2, 0]`. *)
  type version = int list

  (* Sub-version constraint predicate (for R6RS version references, M18). *)
  datatype sub_ver_ref =
      SubVerExact of int
    | SubVerGe of int
    | SubVerLe of int
    | SubVerAnd of sub_ver_ref list
    | SubVerOr of sub_ver_ref list
    | SubVerNot of sub_ver_ref

  (* Library version constraint (`VerAny` for R7RS; full predicates for R6RS). *)
  datatype version_ref =
      VerAny
    | VerExact of int list
    | VerSub of sub_ver_ref list
    | VerAnd of version_ref list
    | VerOr of version_ref list
    | VerNot of version_ref

  (* `libNameToString name` formats `name` as `"(a b ...)"`. *)
  val libNameToString : lib_name -> string

  (* `libNameEq (a, b)` returns `true` iff `a` and `b` denote the same library name. *)
  val libNameEq : lib_name * lib_name -> bool

  (* `libNameCompare (a, b)` defines a deterministic total order on library names. *)
  val libNameCompare : lib_name * lib_name -> order

  (* `libNameKey name` returns a collision-free canonical string key for `name`. *)
  val libNameKey : lib_name -> string

  (* `versionToString ver` formats `ver` as `"(1 2 ...)"`. *)
  val versionToString : version -> string

  (* `versionMatches (verOpt, verRef)` returns `true` iff `verOpt` satisfies `verRef`. *)
  val versionMatches : version option * version_ref -> bool

  (* ---- Unified library IR (`M14` & `M18`) ---- *)

  (* Export declaration item (`id` or `(rename internal external)`). *)
  datatype export_spec =
      ExportId of {name : string, span : ScmSource.span}
    | ExportRename of {internal : string, external : string, span : ScmSource.span}

  (* Composable phased import set supporting R7RS (`only`, `except`, `prefix`,
     `rename`) and R6RS (`library`, `(for ... (meta N))`). *)
  datatype import_set =
      ImpLib of {name : lib_name, verRef : version_ref, span : ScmSource.span}
    | ImpOnly of import_set * string list * ScmSource.span
    | ImpExcept of import_set * string list * ScmSource.span
    | ImpPrefix of import_set * string * ScmSource.span
    | ImpRename of import_set * (string * string) list * ScmSource.span
    | ImpFor of import_set * int list * ScmSource.span

  (* R7RS `cond-expand` feature requirement AST. *)
  datatype feature_req =
      FeatId of string
    | FeatLib of lib_name
    | FeatAnd of feature_req list
    | FeatOr of feature_req list
    | FeatNot of feature_req
    | FeatElse

  (* Parsed library definition IR shared by R7RS `(define-library ...)` and
     R6RS `(library ...)`. *)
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

  (* Parsed top-level Scheme program IR (inline libraries, imports, and body forms). *)
  type program_def = {
    libraries : library_def list,
    imports : import_set list,
    body : ScmSyntaxObj.stx list,
    hasExplicitImports : bool,
    isR6rs : bool,
    sourceFile : string,
    span : ScmSource.span
  }

  (* Exported global slot metadata for `ScmIface` (M24) and `ScmToMid`. *)
  type exported_global_info = {
    lib : ScmCore.lib_ref,
    slot : int,
    internalName : string,
    externalName : string
  }

  (* Exported interface metadata for a compiled library unit (`M24` `ScmIface` ready). *)
  type lib_iface = {
    name : lib_name,
    version : version option,
    std : ScmDialect.std,
    phasing : ScmDialect.phasing,
    deps : (lib_name * version option) list,
    exports : ScmExpand.exported_binding list,
    hiddenExports : ScmExpand.exported_binding list,
    globals : exported_global_info list,
    isR6rs : bool
  }

  (* Compiled library unit ready for linking or separate compilation (`M24`). *)
  type compiled_unit = {
    iface : lib_iface,
    program : ScmCore.program
  }

  (* Built-in/pre-registered library descriptor (e.g. `(scheme base)` fallback
     or runtime global providers from `ScmDriver`). *)
  type builtin_lib = {
    name : lib_name,
    version : version option,
    exports : ScmExpand.exported_binding list
  }

  (* Library loader, `cond-expand`, and linker configuration options. *)
  type options = {
    dialect : ScmDialect.config,
    libDirs : string list,
    shareDir : string option,
    version : string,
    littleEndian : bool option,
    isWindows : bool option,
    builtinLibs : builtin_lib list,
    includeBuiltinDefaults : bool,
    defaultEnvWhenNoImport : bool
  }

  (* `defaultOptions cfg` constructs default library options for dialect `cfg`. *)
  val defaultOptions : ScmDialect.config -> options

  (* ---- Feature queries and path resolution ---- *)

  (* `standardFeatures opts` returns all `cond-expand` feature identifiers
     advertised under `opts` (advertising `srfi-N` iff explicitly enabled). *)
  val standardFeatures : options -> string list

  (* `parseFeatureReq stx` parses an R7RS `cond-expand` feature requirement.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseFeatureReq : ScmSyntaxObj.stx -> feature_req

  (* `evalFeatureReq opts hasLib req` evaluates `req` under `opts`, querying
     `hasLib` for `(library ...)` requirements. *)
  val evalFeatureReq : options -> (lib_name -> bool) -> feature_req -> bool

  (* `isLibraryAllowed (cfg, name)` returns `false` if standard segregation (`D10`)
     or SRFI extension gating (`D12`) forbids importing `name` under `cfg`. *)
  val isLibraryAllowed : ScmDialect.config * lib_name -> bool

  (* `findLibraryFile (opts, name)` searches `libDirs` and `shareDir` for the
     `.sld` (or `.sls` in R6RS) file corresponding to `name`. *)
  val findLibraryFile : options * lib_name -> string option

  (* `libraryExists (opts, inlineNames, name)` returns `true` iff `name` is
     allowed and available as an inline, built-in, or on-disk library. *)
  val libraryExists : options * lib_name list * lib_name -> bool

  (* ---- Parsing, dependency ordering, and compilation ---- *)

  (* `parseLibName stx` parses a library name `(id_or_nat ...)` without trailing version.

     Raises: `LibraryError` if `stx` is not a valid library name. *)
  val parseLibName : ScmSyntaxObj.stx -> lib_name

  (* `parseLibNameAndVersion (allowVer, stx)` parses `(name ... [(ver)])`.

     Raises: `LibraryError` if `stx` is malformed or has a version when `allowVer = false`. *)
  val parseLibNameAndVersion : bool * ScmSyntaxObj.stx -> lib_name * version option

  (* `parseVersionRef stx` parses an R6RS `<version reference>`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseVersionRef : ScmSyntaxObj.stx -> version_ref

  (* `parseImportSet (cfg, stx)` parses an R7RS or R6RS `<import set>`.

     Raises: `LibraryError` if `stx` is malformed or uses R6RS-only forms in R7RS. *)
  val parseImportSet : ScmDialect.config * ScmSyntaxObj.stx -> import_set

  (* `importSetTarget imp` returns `(name, verRef, span)` of the underlying library. *)
  val importSetTarget : import_set -> lib_name * version_ref * ScmSource.span

  (* `applyImportSet (imp, bindings)` transforms `bindings` according to `imp`
     (`only`, `except`, `prefix`, `rename`, `for`), returning `(binding, phaseShift)` pairs.

     Raises: `LibraryError` on missing identifiers or colliding renames. *)
  val applyImportSet : import_set * ScmExpand.exported_binding list -> (ScmExpand.exported_binding * int) list

  (* `parseDefineLibrary (opts, baseDir, stx)` parses an R7RS `(define-library ...)`
     form, expanding `cond-expand`, `include`, `include-ci`, and
     `include-library-declarations`.

     Raises: `LibraryError` on syntax, include, or `cond-expand` errors. *)
  val parseDefineLibrary : options * string * ScmSyntaxObj.stx -> library_def

  (* `parseR6rsLibrary (opts, sourceFile, stx)` parses an R6RS
     `(library (name ... [(ver)]) (export ...) (import ...) body ...)` form.

     Raises: `LibraryError` on malformed syntax or standard segregation violations. *)
  val parseR6rsLibrary : options * string * ScmSyntaxObj.stx -> library_def

  (* `parseFileLibraries (opts, path)` reads a `.sld` file (allowing multiple
     `(define-library ...)` forms) and parses all library definitions in it.

     Raises: `LibraryError` or `ScmReader.ReadError` on failure. *)
  val parseFileLibraries : options * string -> library_def list

  (* `parseProgram (opts, file, src)` parses a top-level Scheme program
     (inline `(define-library ...)`s, `(import ...)`s, `cond-expand`/`include`/
     `include-ci`, and body forms).

     Raises: `LibraryError` or `ScmReader.ReadError` on failure. *)
  val parseProgram : options * string * string -> program_def

  (* `topoSort (libs, rootDeps)` orders `libs` so every dependency precedes its
     dependents.

     Raises: `LibraryError` on missing or circular library imports. *)
  val topoSort : library_def list * lib_name list -> library_def list

  (* `compileLibraryGraph (opts, extraLibs, rootImports)` resolves and compiles
     all transitive dependencies of `rootImports` in topological order.

     Raises: `LibraryError`, `ScmReader.ReadError`, or `ScmExpand.ExpandError`. *)
  val compileLibraryGraph : options * library_def list * import_set list -> compiled_unit list

  (* `compileProgram (opts, file, src)` compiles imported libraries and the
     top-level program, returning units, main, and linked `ScmCore.program`.

     Raises: `LibraryError`, `ScmReader.ReadError`, or `ScmExpand.ExpandError`. *)
  val compileProgram : options * string * string -> {
    units : compiled_unit list,
    mainProgram : ScmCore.program,
    linkedProgram : ScmCore.program,
    exports : ScmExpand.exported_binding list
  }

  (* `compileSource (opts, file, src)` compiles `src` and returns the linked
     `ScmCore.program`.

     Raises: `LibraryError`, `ScmReader.ReadError`, or `ScmExpand.ExpandError`. *)
  val compileSource : options * string * string -> ScmCore.program

  (* `linkUnits (units, mainProgram)` links compiled library units (in
     topological order) with `mainProgram` into a single `ScmCore.program`. *)
  val linkUnits : compiled_unit list * ScmCore.program -> ScmCore.program
end
