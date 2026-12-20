(* ANSI Common Lisp standard library manifest loader and opt-in extension
   registry for rlisp (docs/plans/language/lisp.md, D2, D11, D14, M9).

   Manages the ordered `share/rlisp/ansi/manifest` and opt-in `share/rlisp/ext/`
   modules, tracks active `--ext=` flags (`mop`, `gray-streams`, `pln`,
   `extensible-sequences`, `os`, or umbrella `--extensions=modern`), computes
   strict ANSI `*features*`, and resolves standard/extension units cleanly.

   Area: Compiler and languages *)
signature CL_LIBRARY =
sig
  (* ---- Exceptions, dialects, and extension flags ---- *)

  (* Raised when a standard library manifest or module cannot be found or read. *)
  exception LibraryError of string

  (* Supported Common Lisp language dialect (`--language=ansi`). *)
  datatype dialect =
      Ansi

  (* Opt-in modern Common Lisp extensions (`--ext=...`). *)
  datatype ext =
      ExtMop
    | ExtGrayStreams
    | ExtPln
    | ExtExtensibleSequences
    | ExtOs

  (* Active boolean flags for the five opt-in modern extensions. *)
  type ext_flags = {
    mop : bool,
    grayStreams : bool,
    pln : bool,
    extensibleSequences : bool,
    os : bool
  }

  (* Dialect and extension configuration governing compilation and `*features*`. *)
  type config = {
    dialect : dialect,
    exts : ext_flags
  }

  (* Descriptor of a single standard library or extension `.lisp` unit. *)
  type unit_desc = {
    id : string,
    relPath : string,
    absPath : string,
    ext : ext option
  }

  (* Strict ANSI extension flags with all five modern extensions disabled. *)
  val defaultExts : ext_flags

  (* Modern extension umbrella (`--extensions=modern`) enabling all five extensions. *)
  val modernExts : ext_flags

  (* Default strict ANSI configuration (`Ansi`, `defaultExts`). *)
  val defaultConfig : config

  (* All five opt-in extensions in canonical order. *)
  val allExts : ext list

  (* ---- Dialect and extension helpers ---- *)

  (* `parseDialect name` parses a `--language=` dialect name, returning `NONE` if unknown. *)
  val parseDialect : string -> dialect option

  (* `dialectName d` returns the canonical CLI name of `d` (`"ansi"`). *)
  val dialectName : dialect -> string

  (* `parseExt name` parses an `--ext=` token, returning `NONE` if unknown. *)
  val parseExt : string -> ext option

  (* `extName e` returns the canonical CLI flag name of `e`. *)
  val extName : ext -> string

  (* `extRelPath e` returns the relative path under `share/rlisp` for `e`. *)
  val extRelPath : ext -> string

  (* `hasExt (flags, e)` returns `true` iff extension `e` is enabled in `flags`. *)
  val hasExt : ext_flags * ext -> bool

  (* `enableExt (flags, e)` returns `flags` with extension `e` enabled. *)
  val enableExt : ext_flags * ext -> ext_flags

  (* `canonicalExtString flags` formats enabled extensions as a sorted CSV or `"none"`. *)
  val canonicalExtString : ext_flags -> string

  (* `featuresFor cfg` returns the `*features*` keyword names active under `cfg`. *)
  val featuresFor : config -> string list

  (* `applyDialectToPkgRegistry (reg, cfg)` configures package-local nicknames on `reg`. *)
  val applyDialectToPkgRegistry : ClPackage.registry * config -> unit

  (* ---- Manifest loading and module resolution ---- *)

  (* `parseManifestLines text` extracts ordered relative module paths from manifest `text`. *)
  val parseManifestLines : string -> string list

  (* `loadUnits spec` loads the ordered ANSI and enabled extension units under `shareDir`.

     Raises: `LibraryError` if `manifest` or a listed module is missing. *)
  val loadUnits : {shareDir : string, config : config} -> unit_desc list

  (* `findModule spec` locates a standard or enabled extension module named `name`. *)
  val findModule : {shareDir : string, config : config, name : string} -> unit_desc option
end
