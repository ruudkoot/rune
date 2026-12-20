# structure ClPathname

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClPathname**

|  |  |
| --- | --- |
| Signature | [`CL_PATHNAME`](../sig/CL_PATHNAME.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_pathname.sml](../../../../../lib/language/lisp/runtime/cl_pathname.sml) |

## Synopsis

```sml
structure ClPathname :> CL_PATHNAME
```

Structured Common Lisp physical/logical pathnames and POSIX filesystem
operations (docs/plans/language/lisp.md, M7, M21; CLHS Chapters 19 &amp; 20).

## Members

What each means is on [`CL_PATHNAME`](../sig/CL_PATHNAME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`path_case`](../sig/CL_PATHNAME.md#type-path_case) | `CaseLocal` &#124; `CaseCommon` |
| datatype | [`wild_field`](../sig/CL_PATHNAME.md#type-wild_field) | `WildAny` &#124; `WildHost` &#124; `WildDevice` &#124; `WildDirectory` &#124; `WildName` &#124; `WildType` &#124; `WildVersion` |
| val | [`defaultPathnameDefaults`](../sig/CL_PATHNAME.md#val-defaultpathnamedefaults) | `unit -> ClVal.cl_pathname` |
| val | [`deleteFile`](../sig/CL_PATHNAME.md#val-deletefile) | `ClVal.cl_pathname -> bool` |
| val | [`directory`](../sig/CL_PATHNAME.md#val-directory) | `ClVal.cl_pathname -> ClVal.cl_pathname list` |
| val | [`directoryNamestring`](../sig/CL_PATHNAME.md#val-directorynamestring) | `ClVal.cl_pathname -> string` |
| val | [`enoughNamestring`](../sig/CL_PATHNAME.md#val-enoughnamestring) | `ClVal.cl_pathname * ClVal.cl_pathname -> string` |
| val | [`ensureDirectoriesExist`](../sig/CL_PATHNAME.md#val-ensuredirectoriesexist) | `ClVal.cl_pathname -> ClVal.cl_pathname * bool` |
| val | [`fileAuthor`](../sig/CL_PATHNAME.md#val-fileauthor) | `ClVal.cl_pathname -> string option` |
| val | [`fileNamestring`](../sig/CL_PATHNAME.md#val-filenamestring) | `ClVal.cl_pathname -> string` |
| val | [`fileWriteDate`](../sig/CL_PATHNAME.md#val-filewritedate) | `ClVal.cl_pathname -> IntInf.int option` |
| val | [`getLogicalTranslations`](../sig/CL_PATHNAME.md#val-getlogicaltranslations) | `string -> (ClVal.cl_pathname * ClVal.cl_pathname) list` |
| val | [`hostNamestring`](../sig/CL_PATHNAME.md#val-hostnamestring) | `ClVal.cl_pathname -> string` |
| val | [`isLogical`](../sig/CL_PATHNAME.md#val-islogical) | `ClVal.cl_pathname -> bool` |
| val | [`isLogicalHostDefined`](../sig/CL_PATHNAME.md#val-islogicalhostdefined) | `string -> bool` |
| val | [`loadLogicalPathnameTranslations`](../sig/CL_PATHNAME.md#val-loadlogicalpathnametranslations) | `string -> bool` |
| val | [`makePathname`](../sig/CL_PATHNAME.md#val-makepathname) | `{device : string option, directory : ClVal.path_dir, host : string option, logical : bool, name : ClVal.path_comp, ptype : ClVal.path_comp, version : ClVal.path_version} -> ClVal.cl_pathname` |
| val | [`makePathnameWithCase`](../sig/CL_PATHNAME.md#val-makepathnamewithcase) | `{caseMode : path_case, defaults : ClVal.cl_pathname option, device : ClVal.path_comp option, directory : ClVal.path_dir option, host : ClVal.path_comp option, logical : bool option, name : ClVal.path_comp option, ptype : ClVal.path_comp option, version : ClVal.path_version option} -> ClVal.cl_pathname` |
| val | [`mergePathnames`](../sig/CL_PATHNAME.md#val-mergepathnames) | `ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname` |
| val | [`mergePathnamesWithVer`](../sig/CL_PATHNAME.md#val-mergepathnameswithver) | `ClVal.cl_pathname * ClVal.cl_pathname * ClVal.path_version -> ClVal.cl_pathname` |
| val | [`namestring`](../sig/CL_PATHNAME.md#val-namestring) | `ClVal.cl_pathname -> string` |
| val | [`parseLogicalNamestring`](../sig/CL_PATHNAME.md#val-parselogicalnamestring) | `string * string option -> ClVal.cl_pathname` |
| val | [`parseLogicalNamestringOpt`](../sig/CL_PATHNAME.md#val-parselogicalnamestringopt) | `string * string option -> ClVal.cl_pathname option` |
| val | [`parseNamestring`](../sig/CL_PATHNAME.md#val-parsenamestring) | `string -> ClVal.cl_pathname` |
| val | [`parseNamestringWithOpts`](../sig/CL_PATHNAME.md#val-parsenamestringwithopts) | `{defaults : ClVal.cl_pathname, host : string option, junkAllowed : bool, raw : string, start : int, stop : int option} -> ClVal.cl_pathname option * int` |
| val | [`pathnameDevice`](../sig/CL_PATHNAME.md#val-pathnamedevice) | `ClVal.cl_pathname * path_case -> ClVal.path_comp` |
| val | [`pathnameDirectory`](../sig/CL_PATHNAME.md#val-pathnamedirectory) | `ClVal.cl_pathname * path_case -> ClVal.path_dir` |
| val | [`pathnameHost`](../sig/CL_PATHNAME.md#val-pathnamehost) | `ClVal.cl_pathname * path_case -> ClVal.path_comp` |
| val | [`pathnameMatchP`](../sig/CL_PATHNAME.md#val-pathnamematchp) | `ClVal.cl_pathname * ClVal.cl_pathname -> bool` |
| val | [`pathnameName`](../sig/CL_PATHNAME.md#val-pathnamename) | `ClVal.cl_pathname * path_case -> ClVal.path_comp` |
| val | [`pathnameType`](../sig/CL_PATHNAME.md#val-pathnametype) | `ClVal.cl_pathname * path_case -> ClVal.path_comp` |
| val | [`pathnameVersion`](../sig/CL_PATHNAME.md#val-pathnameversion) | `ClVal.cl_pathname -> ClVal.path_version` |
| val | [`probeFile`](../sig/CL_PATHNAME.md#val-probefile) | `ClVal.cl_pathname -> ClVal.cl_pathname option` |
| val | [`renameFile`](../sig/CL_PATHNAME.md#val-renamefile) | `ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname` |
| val | [`setDefaultPathnameDefaults`](../sig/CL_PATHNAME.md#val-setdefaultpathnamedefaults) | `ClVal.cl_pathname -> unit` |
| val | [`setLogicalTranslations`](../sig/CL_PATHNAME.md#val-setlogicaltranslations) | `string * (string * string) list -> unit` |
| val | [`setLogicalTranslationsPns`](../sig/CL_PATHNAME.md#val-setlogicaltranslationspns) | `string * (ClVal.cl_pathname * ClVal.cl_pathname) list -> unit` |
| val | [`translateLogicalPathname`](../sig/CL_PATHNAME.md#val-translatelogicalpathname) | `ClVal.cl_pathname -> ClVal.cl_pathname` |
| val | [`translatePathname`](../sig/CL_PATHNAME.md#val-translatepathname) | `ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname` |
| val | [`truename`](../sig/CL_PATHNAME.md#val-truename) | `ClVal.cl_pathname -> ClVal.cl_pathname` |
| val | [`userHomedirPathname`](../sig/CL_PATHNAME.md#val-userhomedirpathname) | `unit -> ClVal.cl_pathname` |
| val | [`wildPathnameFieldP`](../sig/CL_PATHNAME.md#val-wildpathnamefieldp) | `ClVal.cl_pathname * wild_field -> bool` |
| val | [`wildPathnameP`](../sig/CL_PATHNAME.md#val-wildpathnamep) | `ClVal.cl_pathname -> bool` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_pathname.sml; do not edit.</sub>
