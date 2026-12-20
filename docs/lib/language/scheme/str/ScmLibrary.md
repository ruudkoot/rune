# structure ScmLibrary

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmLibrary**

|  |  |
| --- | --- |
| Signature | [`SCM_LIBRARY`](../sig/SCM_LIBRARY.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/language/scheme/library/scm\_library.sml](../../../../../lib/language/scheme/library/scm_library.sml) |

## Synopsis

```sml
structure ScmLibrary :> SCM_LIBRARY
```

Unified Scheme library system IR, R7RS-small `(define-library ...)`
loader, `cond-expand`, `include`/`include-ci`/`include-library-declarations`,
dependency topological sorting, and unit linker
(docs/plans/language/scheme.md, D10, D12, M14, M18).

## Members

What each means is on [`SCM_LIBRARY`](../sig/SCM_LIBRARY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`builtin_lib`](../sig/SCM_LIBRARY.md#type-builtin_lib) | `{exports : {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list, name : lib_name, version : version option}` |
| type | [`compiled_unit`](../sig/SCM_LIBRARY.md#type-compiled_unit) | `{iface : lib_iface, program : {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp}}` |
| datatype | [`export_spec`](../sig/SCM_LIBRARY.md#type-export_spec) | `ExportId` &#124; `ExportRename` |
| type | [`exported_global_info`](../sig/SCM_LIBRARY.md#type-exported_global_info) | `{externalName : string, internalName : string, lib : {libPath : lib_name, name : string}, slot : int}` |
| datatype | [`feature_req`](../sig/SCM_LIBRARY.md#type-feature_req) | `FeatId` &#124; `FeatLib` &#124; `FeatAnd` &#124; `FeatOr` &#124; `FeatNot` &#124; `FeatElse` |
| datatype | [`import_set`](../sig/SCM_LIBRARY.md#type-import_set) | `ImpLib` &#124; `ImpOnly` &#124; `ImpExcept` &#124; `ImpPrefix` &#124; `ImpRename` &#124; `ImpFor` |
| type | [`lib_iface`](../sig/SCM_LIBRARY.md#type-lib_iface) | `{deps : (lib_name * version option) list, exports : {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list, globals : exported_global_info list, hiddenExports : {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list, isR6rs : bool, name : lib_name, phasing : ScmDialect.phasing, std : ScmDialect.std, version : version option}` |
| type | [`lib_name`](../sig/SCM_LIBRARY.md#type-lib_name) | `string list` |
| type | [`library_def`](../sig/SCM_LIBRARY.md#type-library_def) | `{body : ScmSyntaxObj.stx list, exports : export_spec list, imports : import_set list, isR6rs : bool, name : lib_name, sourceFile : string, span : {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}}, version : version option}` |
| type | [`options`](../sig/SCM_LIBRARY.md#type-options) | `{builtinLibs : builtin_lib list, defaultEnvWhenNoImport : bool, dialect : {exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std}, includeBuiltinDefaults : bool, isWindows : bool option, libDirs : lib_name, littleEndian : bool option, shareDir : string option, version : string}` |
| type | [`program_def`](../sig/SCM_LIBRARY.md#type-program_def) | `{body : ScmSyntaxObj.stx list, hasExplicitImports : bool, imports : import_set list, isR6rs : bool, libraries : library_def list, sourceFile : string, span : {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}}}` |
| datatype | [`sub_ver_ref`](../sig/SCM_LIBRARY.md#type-sub_ver_ref) | `SubVerExact` &#124; `SubVerGe` &#124; `SubVerLe` &#124; `SubVerAnd` &#124; `SubVerOr` &#124; `SubVerNot` |
| type | [`version`](../sig/SCM_LIBRARY.md#type-version) | `int list` |
| datatype | [`version_ref`](../sig/SCM_LIBRARY.md#type-version_ref) | `VerAny` &#124; `VerExact` &#124; `VerSub` &#124; `VerAnd` &#124; `VerOr` &#124; `VerNot` |
| exception | [`LibraryError`](../sig/SCM_LIBRARY.md#exn-libraryerror) | `of {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}} * string` |
| val | [`applyImportSet`](../sig/SCM_LIBRARY.md#val-applyimportset) | `import_set * {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list -> ({name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} * int) list` |
| val | [`compileLibraryGraph`](../sig/SCM_LIBRARY.md#val-compilelibrarygraph) | `options * library_def list * import_set list -> compiled_unit list` |
| val | [`compileProgram`](../sig/SCM_LIBRARY.md#val-compileprogram) | `options * string * string -> {exports : {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list, linkedProgram : {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp}, mainProgram : {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp}, units : compiled_unit list}` |
| val | [`compileSource`](../sig/SCM_LIBRARY.md#val-compilesource) | `options * string * string -> {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp}` |
| val | [`defaultOptions`](../sig/SCM_LIBRARY.md#val-defaultoptions) | `{exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std} -> options` |
| val | [`evalFeatureReq`](../sig/SCM_LIBRARY.md#val-evalfeaturereq) | `options -> (lib_name -> bool) -> feature_req -> bool` |
| val | [`findLibraryFile`](../sig/SCM_LIBRARY.md#val-findlibraryfile) | `options * lib_name -> string option` |
| val | [`formatError`](../sig/SCM_LIBRARY.md#val-formaterror) | `{start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}} * string -> string` |
| val | [`importSetTarget`](../sig/SCM_LIBRARY.md#val-importsettarget) | `import_set -> lib_name * version_ref * {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}}` |
| val | [`isLibraryAllowed`](../sig/SCM_LIBRARY.md#val-islibraryallowed) | `{exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std} * lib_name -> bool` |
| val | [`libNameCompare`](../sig/SCM_LIBRARY.md#val-libnamecompare) | `lib_name * lib_name -> order` |
| val | [`libNameEq`](../sig/SCM_LIBRARY.md#val-libnameeq) | `lib_name * lib_name -> bool` |
| val | [`libNameKey`](../sig/SCM_LIBRARY.md#val-libnamekey) | `lib_name -> string` |
| val | [`libNameToString`](../sig/SCM_LIBRARY.md#val-libnametostring) | `lib_name -> string` |
| val | [`libraryExists`](../sig/SCM_LIBRARY.md#val-libraryexists) | `options * lib_name list * lib_name -> bool` |
| val | [`linkUnits`](../sig/SCM_LIBRARY.md#val-linkunits) | `compiled_unit list * {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp} -> {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp}` |
| val | [`parseDefineLibrary`](../sig/SCM_LIBRARY.md#val-parsedefinelibrary) | `options * string * ScmSyntaxObj.stx -> library_def` |
| val | [`parseFeatureReq`](../sig/SCM_LIBRARY.md#val-parsefeaturereq) | `ScmSyntaxObj.stx -> feature_req` |
| val | [`parseFileLibraries`](../sig/SCM_LIBRARY.md#val-parsefilelibraries) | `options * string -> library_def list` |
| val | [`parseImportSet`](../sig/SCM_LIBRARY.md#val-parseimportset) | `{exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std} * ScmSyntaxObj.stx -> import_set` |
| val | [`parseLibName`](../sig/SCM_LIBRARY.md#val-parselibname) | `ScmSyntaxObj.stx -> lib_name` |
| val | [`parseLibNameAndVersion`](../sig/SCM_LIBRARY.md#val-parselibnameandversion) | `bool * ScmSyntaxObj.stx -> lib_name * version option` |
| val | [`parseProgram`](../sig/SCM_LIBRARY.md#val-parseprogram) | `options * string * string -> program_def` |
| val | [`parseR6rsLibrary`](../sig/SCM_LIBRARY.md#val-parser6rslibrary) | `options * string * ScmSyntaxObj.stx -> library_def` |
| val | [`parseVersionRef`](../sig/SCM_LIBRARY.md#val-parseversionref) | `ScmSyntaxObj.stx -> version_ref` |
| val | [`standardFeatures`](../sig/SCM_LIBRARY.md#val-standardfeatures) | `options -> lib_name` |
| val | [`topoSort`](../sig/SCM_LIBRARY.md#val-toposort) | `library_def list * lib_name list -> library_def list` |
| val | [`versionMatches`](../sig/SCM_LIBRARY.md#val-versionmatches) | `version option * version_ref -> bool` |
| val | [`versionToString`](../sig/SCM_LIBRARY.md#val-versiontostring) | `version -> string` |

---

<sub>Generated by runedoc from lib/language/scheme/library/scm\_library.sml; do not edit.</sub>
