# structure ScmR6rsLib

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmR6rsLib**

|  |  |
| --- | --- |
| Signature | [`SCM_R6RS_LIB`](../sig/SCM_R6RS_LIB.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/language/scheme/library/scm\_r6rs\_lib.sml](../../../../../lib/language/scheme/library/scm_r6rs_lib.sml) |

## Synopsis

```sml
structure ScmR6rsLib :> SCM_R6RS_LIB
```

## Members

What each means is on [`SCM_R6RS_LIB`](../sig/SCM_R6RS_LIB.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`builtin_lib`](../sig/SCM_R6RS_LIB.md#type-builtin_lib) | `{exports : {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list, name : lib_name, version : version option}` |
| datatype | [`export_spec`](../sig/SCM_R6RS_LIB.md#type-export_spec) | `ExportId` &#124; `ExportRename` |
| datatype | [`import_set`](../sig/SCM_R6RS_LIB.md#type-import_set) | `ImpLib` &#124; `ImpOnly` &#124; `ImpExcept` &#124; `ImpPrefix` &#124; `ImpRename` &#124; `ImpFor` |
| type | [`lib_name`](../sig/SCM_R6RS_LIB.md#type-lib_name) | `string list` |
| type | [`library_def`](../sig/SCM_R6RS_LIB.md#type-library_def) | `{body : ScmSyntaxObj.stx list, exports : export_spec list, imports : import_set list, isR6rs : bool, name : lib_name, sourceFile : string, span : {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}}, version : version option}` |
| datatype | [`sub_ver_ref`](../sig/SCM_R6RS_LIB.md#type-sub_ver_ref) | `SubVerExact` &#124; `SubVerGe` &#124; `SubVerLe` &#124; `SubVerAnd` &#124; `SubVerOr` &#124; `SubVerNot` |
| type | [`version`](../sig/SCM_R6RS_LIB.md#type-version) | `int list` |
| datatype | [`version_ref`](../sig/SCM_R6RS_LIB.md#type-version_ref) | `VerAny` &#124; `VerExact` &#124; `VerSub` &#124; `VerAnd` &#124; `VerOr` &#124; `VerNot` |
| exception | [`LibraryError`](../sig/SCM_R6RS_LIB.md#exn-libraryerror) | `of {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}} * string` |
| val | [`checkR6rsImmutability`](../sig/SCM_R6RS_LIB.md#val-checkr6rsimmutability) | `{exportedStamps : (int * string) list, exports : {name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} list, isLibrary : bool, libName : lib_name, rawProg : {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp}, span : {start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}}} -> unit` |
| val | [`checkR6rsLibraryBodyOrder`](../sig/SCM_R6RS_LIB.md#val-checkr6rslibrarybodyorder) | `ScmExpand.env * ({name : string, phase : int, scopes : ScmScopes.t, target : ScmExpand.exported_target} * int) list * ScmSyntaxObj.stx list * {globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp} -> unit` |
| val | [`initUnitInExpandEnv`](../sig/SCM_R6RS_LIB.md#val-initunitinexpandenv) | `{globals : ({libPath : lib_name, name : string} * int * string) list, init : ScmCore.core_exp} * ScmExpand.env -> ScmExpand.env` |
| val | [`libNameEq`](../sig/SCM_R6RS_LIB.md#val-libnameeq) | `lib_name * lib_name -> bool` |
| val | [`libNameKey`](../sig/SCM_R6RS_LIB.md#val-libnamekey) | `lib_name -> string` |
| val | [`libNameToString`](../sig/SCM_R6RS_LIB.md#val-libnametostring) | `lib_name -> string` |
| val | [`parseImportLevel`](../sig/SCM_R6RS_LIB.md#val-parseimportlevel) | `ScmSyntaxObj.stx -> int` |
| val | [`parseLibName`](../sig/SCM_R6RS_LIB.md#val-parselibname) | `ScmSyntaxObj.stx -> lib_name` |
| val | [`parseLibNameAndVersion`](../sig/SCM_R6RS_LIB.md#val-parselibnameandversion) | `bool * ScmSyntaxObj.stx -> lib_name * version option` |
| val | [`parseLibRefWithVer`](../sig/SCM_R6RS_LIB.md#val-parselibrefwithver) | `bool * ScmSyntaxObj.stx -> lib_name * version_ref` |
| val | [`parseR6rsExportSpecs`](../sig/SCM_R6RS_LIB.md#val-parser6rsexportspecs) | `ScmSyntaxObj.stx list -> export_spec list` |
| val | [`parseR6rsImportSpec`](../sig/SCM_R6RS_LIB.md#val-parser6rsimportspec) | `{exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std} * ScmSyntaxObj.stx -> import_set` |
| val | [`parseR6rsLibrary`](../sig/SCM_R6RS_LIB.md#val-parser6rslibrary) | `{exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std} * ({start : {col : int, file : string, line : int, offset : int}, stop : {col : int, file : string, line : int, offset : int}} * {exts : {r4rsMacros : bool, srfi : version}, phasing : ScmDialect.phasing, std : ScmDialect.std} * lib_name -> unit) * string * ScmSyntaxObj.stx -> library_def` |
| val | [`parseSubVerRef`](../sig/SCM_R6RS_LIB.md#val-parsesubverref) | `ScmSyntaxObj.stx -> sub_ver_ref` |
| val | [`parseVersionRef`](../sig/SCM_R6RS_LIB.md#val-parseversionref) | `ScmSyntaxObj.stx -> version_ref` |
| val | [`r6rsBuiltinLibs`](../sig/SCM_R6RS_LIB.md#val-r6rsbuiltinlibs) | `unit -> builtin_lib list` |
| val | [`scanR6rsLibraryName`](../sig/SCM_R6RS_LIB.md#val-scanr6rslibraryname) | `ScmSyntaxObj.stx -> lib_name option` |
| val | [`validPathPart`](../sig/SCM_R6RS_LIB.md#val-validpathpart) | `string -> bool` |
| val | [`versionMatches`](../sig/SCM_R6RS_LIB.md#val-versionmatches) | `version option * version_ref -> bool` |
| val | [`versionToString`](../sig/SCM_R6RS_LIB.md#val-versiontostring) | `version -> string` |

---

<sub>Generated by runedoc from lib/language/scheme/library/scm\_r6rs\_lib.sml; do not edit.</sub>
