(* Structured Common Lisp physical and logical pathnames, wildcards, and
   core POSIX filesystem primitives (docs/plans/language/lisp.md, M7, M21).

   Area: Compiler and languages *)
signature CL_PATHNAME =
sig
  (* ---- Types ---- *)

  (* Component case mode (`:LOCAL` vs `:COMMON`, CLHS section 19.2.2.1.2.2). *)
  datatype path_case = CaseLocal | CaseCommon

  (* Field selector for `wildPathnameFieldP`. *)
  datatype wild_field =
      WildAny
    | WildHost
    | WildDevice
    | WildDirectory
    | WildName
    | WildType
    | WildVersion

  (* ---- Defaults and case conversion ---- *)

  (* `defaultPathnameDefaults ()` returns the runtime `*default-pathname-defaults*` pathname. *)
  val defaultPathnameDefaults : unit -> ClVal.cl_pathname

  (* `setDefaultPathnameDefaults p` updates the runtime `*default-pathname-defaults*` pathname. *)
  val setDefaultPathnameDefaults : ClVal.cl_pathname -> unit

  (* ---- Construction and parsing ---- *)

  (* `makePathname spec` constructs a physical or logical `cl_pathname`. *)
  val makePathname : {
    host : string option,
    device : string option,
    directory : ClVal.path_dir,
    name : ClVal.path_comp,
    ptype : ClVal.path_comp,
    version : ClVal.path_version,
    logical : bool
  } -> ClVal.cl_pathname

  (* `makePathnameWithCase spec` constructs a `cl_pathname`, applying `:CASE` conversion and optional defaults. *)
  val makePathnameWithCase : {
    host : ClVal.path_comp option,
    device : ClVal.path_comp option,
    directory : ClVal.path_dir option,
    name : ClVal.path_comp option,
    ptype : ClVal.path_comp option,
    version : ClVal.path_version option,
    logical : bool option,
    caseMode : path_case,
    defaults : ClVal.cl_pathname option
  } -> ClVal.cl_pathname

  (* `parseNamestring s` parses a physical or logical namestring `s` into a `cl_pathname`. *)
  val parseNamestring : string -> ClVal.cl_pathname

  (* `parseNamestringWithOpts opts` implements ANSI `parse-namestring` with host, defaults, range, and `:junk-allowed`. *)
  val parseNamestringWithOpts : {
    raw : string,
    host : string option,
    defaults : ClVal.cl_pathname,
    start : int,
    stop : int option,
    junkAllowed : bool
  } -> ClVal.cl_pathname option * int

  (* `parseLogicalNamestring (raw, hostOpt)` parses `raw` strictly using CLHS section 19.3.1 logical pathname syntax. *)
  val parseLogicalNamestring : string * string option -> ClVal.cl_pathname

  (* `parseLogicalNamestringOpt (raw, hostOpt)` parses `raw` using CLHS section 19.3.1
     logical pathname syntax, returning `NONE` on invalid syntax.

     Unlike `parseLogicalNamestring`, invalid input does not signal `PARSE-ERROR`. *)
  val parseLogicalNamestringOpt : string * string option -> ClVal.cl_pathname option

  (* ---- Component accessors and namestring formatting ---- *)

  (* `isLogical p` returns `true` iff `p` is a logical pathname. *)
  val isLogical : ClVal.cl_pathname -> bool

  (* `pathnameHost (p, c)` returns the host component of `p` converted per case mode `c`. *)
  val pathnameHost : ClVal.cl_pathname * path_case -> ClVal.path_comp

  (* `pathnameDevice (p, c)` returns the device component of `p` converted per case mode `c`. *)
  val pathnameDevice : ClVal.cl_pathname * path_case -> ClVal.path_comp

  (* `pathnameDirectory (p, c)` returns the directory component of `p` converted per case mode `c`. *)
  val pathnameDirectory : ClVal.cl_pathname * path_case -> ClVal.path_dir

  (* `pathnameName (p, c)` returns the name component of `p` converted per case mode `c`. *)
  val pathnameName : ClVal.cl_pathname * path_case -> ClVal.path_comp

  (* `pathnameType (p, c)` returns the type component of `p` converted per case mode `c`. *)
  val pathnameType : ClVal.cl_pathname * path_case -> ClVal.path_comp

  (* `pathnameVersion p` returns the version component of `p`. *)
  val pathnameVersion : ClVal.cl_pathname -> ClVal.path_version

  (* `namestring p` formats pathname `p` back into a host namestring. *)
  val namestring : ClVal.cl_pathname -> string

  (* `fileNamestring p` formats only the `name.type` portion of `p`. *)
  val fileNamestring : ClVal.cl_pathname -> string

  (* `directoryNamestring p` formats only the directory portion of `p`. *)
  val directoryNamestring : ClVal.cl_pathname -> string

  (* `hostNamestring p` formats only the host portion of `p`. *)
  val hostNamestring : ClVal.cl_pathname -> string

  (* `enoughNamestring (p, defaults)` formats the minimal namestring relative to `defaults`. *)
  val enoughNamestring : ClVal.cl_pathname * ClVal.cl_pathname -> string

  (* ---- Merging, wildcards, and translation ---- *)

  (* `mergePathnames (p, defaults)` fills unspecified components of `p` from `defaults`. *)
  val mergePathnames : ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname

  (* `mergePathnamesWithVer (p, defaults, defaultVer)` fills unspecified components using `defaultVer`. *)
  val mergePathnamesWithVer : ClVal.cl_pathname * ClVal.cl_pathname * ClVal.path_version -> ClVal.cl_pathname

  (* `wildPathnameP p` returns `true` iff `p` contains any wildcard component. *)
  val wildPathnameP : ClVal.cl_pathname -> bool

  (* `wildPathnameFieldP (p, field)` returns `true` iff `field` of `p` contains a wildcard. *)
  val wildPathnameFieldP : ClVal.cl_pathname * wild_field -> bool

  (* `pathnameMatchP (p, wild)` tests whether `p` matches wildcard pathname `wild`. *)
  val pathnameMatchP : ClVal.cl_pathname * ClVal.cl_pathname -> bool

  (* `translatePathname (source, fromWild, toWild)` translates `source` from `fromWild` to `toWild`. *)
  val translatePathname : ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname

  (* ---- Logical pathnames ---- *)

  (* `isLogicalHostDefined host` returns `true` iff logical translations are registered for `host`. *)
  val isLogicalHostDefined : string -> bool

  (* `getLogicalTranslations host` returns `(fromPn, toPn)` rules for `host`, or signals `FILE-ERROR`. *)
  val getLogicalTranslations : string -> (ClVal.cl_pathname * ClVal.cl_pathname) list

  (* `setLogicalTranslations (host, rules)` registers `(fromPattern, toPattern)` translations for logical `host`. *)
  val setLogicalTranslations : string * (string * string) list -> unit

  (* `setLogicalTranslationsPns (host, rules)` registers pre-parsed `(fromPn, toPn)` translations for logical `host`. *)
  val setLogicalTranslationsPns : string * (ClVal.cl_pathname * ClVal.cl_pathname) list -> unit

  (* `translateLogicalPathname p` resolves logical pathname `p` to a physical pathname. *)
  val translateLogicalPathname : ClVal.cl_pathname -> ClVal.cl_pathname

  (* `loadLogicalPathnameTranslations host` loads translations for `host` if undefined, returning whether loaded. *)
  val loadLogicalPathnameTranslations : string -> bool

  (* ---- Filesystem operations ---- *)

  (* `probeFile p` returns `SOME truename` iff file `p` exists, else `NONE`. *)
  val probeFile : ClVal.cl_pathname -> ClVal.cl_pathname option

  (* `truename p` resolves the canonical existing path of `p` or signals `FILE-ERROR`. *)
  val truename : ClVal.cl_pathname -> ClVal.cl_pathname

  (* `directory p` returns matching canonical physical pathnames for `p` (supporting wildcards). *)
  val directory : ClVal.cl_pathname -> ClVal.cl_pathname list

  (* `deleteFile p` removes file `p` or signals `FILE-ERROR`. *)
  val deleteFile : ClVal.cl_pathname -> bool

  (* `renameFile (oldPath, newPath)` renames `oldPath` to `newPath`, returning `(newPath, oldTrue, newTrue)`. *)
  val renameFile : ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname

  (* `ensureDirectoriesExist p` creates missing parent directories of `p`, returning `(p, createdP)`. *)
  val ensureDirectoriesExist : ClVal.cl_pathname -> ClVal.cl_pathname * bool

  (* `fileAuthor p` returns the owner username string of existing file `p`, or signals `FILE-ERROR`. *)
  val fileAuthor : ClVal.cl_pathname -> string option

  (* `fileWriteDate p` returns the modification time of `p` as CL universal time (`1900`-epoch seconds). *)
  val fileWriteDate : ClVal.cl_pathname -> IntInf.int option

  (* `userHomedirPathname ()` returns the user's home directory pathname. *)
  val userHomedirPathname : unit -> ClVal.cl_pathname
end
