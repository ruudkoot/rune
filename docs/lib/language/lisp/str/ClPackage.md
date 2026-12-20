# structure ClPackage

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClPackage**

|  |  |
| --- | --- |
| Signature | [`CL_PACKAGE`](../sig/CL_PACKAGE.md) |
| Status | required |
| Members | 63 |
| Tests | not listed |
| Source | [lib/language/lisp/pkg/cl\_package.sml](../../../../../lib/language/lisp/pkg/cl_package.sml) |

## Synopsis

```sml
structure ClPackage :> CL_PACKAGE
```

Full ANSI Common Lisp Chapter 11 packages, conflict detection/resolution,
`DEFPACKAGE`, package iterators, and opt-in Package-Local Nicknames.

## Members

What each means is on [`CL_PACKAGE`](../sig/CL_PACKAGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`conflict`](../sig/CL_PACKAGE.md#type-conflict) | `{existing : ClSym.sym option, incoming : ClSym.sym list, kind : conflict_kind, message : string, symName : string, targetPkg : package}` |
| datatype | [`conflict_kind`](../sig/CL_PACKAGE.md#type-conflict_kind) | `ImportConflict` &#124; `ExportConflict` &#124; `ExportInaccessible` &#124; `UsePackageConflict` &#124; `UninternConflict` &#124; `DeleteUsedConflict` |
| type | [`defpackage_spec`](../sig/CL_PACKAGE.md#type-defpackage_spec) | `{documentation : string option, exports : string list, importFrom : (string * string list) list, interns : string list, localNicknames : (string * string) list, name : string, nicknames : string list, shadowingImportFrom : (string * string list) list, shadows : string list, size : int option, use : string list option}` |
| type | [`package`](../sig/CL_PACKAGE.md#type-package) | *a type of its own* |
| type | [`registry`](../sig/CL_PACKAGE.md#type-registry) | *a type of its own* |
| datatype | [`resolution`](../sig/CL_PACKAGE.md#type-resolution) | `KeepExisting` &#124; `UseIncoming` &#124; `UninternExisting` &#124; `ShadowSymbol` &#124; `ContinueAction` &#124; `AbortConflict` |
| type | [`resolver`](../sig/CL_PACKAGE.md#type-resolver) | `conflict -> resolution` |
| datatype | [`status`](../sig/CL_PACKAGE.md#type-status) | `Internal` &#124; `External` &#124; `Inherited` |
| datatype | [`symbol_type`](../sig/CL_PACKAGE.md#type-symbol_type) | `IterInternal` &#124; `IterExternal` &#124; `IterInherited` |
| exception | [`PackageError`](../sig/CL_PACKAGE.md#exn-packageerror) | `of {message : string, pkgName : string option}` |
| val | [`addPackageLocalNickname`](../sig/CL_PACKAGE.md#val-addpackagelocalnickname) | `registry * string * package * package -> unit` |
| val | [`allClSymbolNames`](../sig/CL_PACKAGE.md#val-allclsymbolnames) | `string list` |
| val | [`clPackage`](../sig/CL_PACKAGE.md#val-clpackage) | `registry -> package` |
| val | [`clUserPackage`](../sig/CL_PACKAGE.md#val-cluserpackage) | `registry -> package` |
| val | [`defpackage`](../sig/CL_PACKAGE.md#val-defpackage) | `registry * defpackage_spec -> package` |
| val | [`defpackageWith`](../sig/CL_PACKAGE.md#val-defpackagewith) | `registry * resolver * defpackage_spec -> package` |
| val | [`deletePackage`](../sig/CL_PACKAGE.md#val-deletepackage) | `registry * package -> bool` |
| val | [`deletePackageWith`](../sig/CL_PACKAGE.md#val-deletepackagewith) | `registry * resolver * package -> bool` |
| val | [`export`](../sig/CL_PACKAGE.md#val-export) | `registry * ClSym.sym list * package -> unit` |
| val | [`exportWith`](../sig/CL_PACKAGE.md#val-exportwith) | `registry * resolver * ClSym.sym list * package -> unit` |
| val | [`externalSymbols`](../sig/CL_PACKAGE.md#val-externalsymbols) | `package -> ClSym.sym list` |
| val | [`findAllSymbols`](../sig/CL_PACKAGE.md#val-findallsymbols) | `registry * string -> ClSym.sym list` |
| val | [`findPackage`](../sig/CL_PACKAGE.md#val-findpackage) | `registry * string -> package option` |
| val | [`findPackageIn`](../sig/CL_PACKAGE.md#val-findpackagein) | `registry * package * string -> package option` |
| val | [`findSymbol`](../sig/CL_PACKAGE.md#val-findsymbol) | `string * package -> (ClSym.sym * status) option` |
| val | [`gentemp`](../sig/CL_PACKAGE.md#val-gentemp) | `registry * string * package -> ClSym.sym` |
| val | [`import`](../sig/CL_PACKAGE.md#val-import) | `registry * ClSym.sym list * package -> unit` |
| val | [`importWith`](../sig/CL_PACKAGE.md#val-importwith) | `registry * resolver * ClSym.sym list * package -> unit` |
| val | [`inheritedSymbols`](../sig/CL_PACKAGE.md#val-inheritedsymbols) | `package -> ClSym.sym list` |
| val | [`intern`](../sig/CL_PACKAGE.md#val-intern) | `registry * string * package -> ClSym.sym * status option` |
| val | [`isDeleted`](../sig/CL_PACKAGE.md#val-isdeleted) | `package -> bool` |
| val | [`keywordPackage`](../sig/CL_PACKAGE.md#val-keywordpackage) | `registry -> package` |
| val | [`listAllPackages`](../sig/CL_PACKAGE.md#val-listallpackages) | `registry -> package list` |
| val | [`makePackage`](../sig/CL_PACKAGE.md#val-makepackage) | `registry * {name : string, nicknames : string list, use : package list} -> package` |
| val | [`newRegistry`](../sig/CL_PACKAGE.md#val-newregistry) | `unit -> registry` |
| val | [`newRegistryWith`](../sig/CL_PACKAGE.md#val-newregistrywith) | `{plnEnabled : bool} -> registry` |
| val | [`packageDocumentation`](../sig/CL_PACKAGE.md#val-packagedocumentation) | `package -> string option` |
| val | [`packageEqual`](../sig/CL_PACKAGE.md#val-packageequal) | `package * package -> bool` |
| val | [`packageId`](../sig/CL_PACKAGE.md#val-packageid) | `package -> int` |
| val | [`packageIterator`](../sig/CL_PACKAGE.md#val-packageiterator) | `package list * symbol_type list -> unit -> (ClSym.sym * status * package) option` |
| val | [`packageLocalNicknames`](../sig/CL_PACKAGE.md#val-packagelocalnicknames) | `registry * package -> (string * package) list` |
| val | [`packageLocallyNicknamedByList`](../sig/CL_PACKAGE.md#val-packagelocallynicknamedbylist) | `registry * package -> package list` |
| val | [`packageName`](../sig/CL_PACKAGE.md#val-packagename) | `package -> string option` |
| val | [`packageNicknames`](../sig/CL_PACKAGE.md#val-packagenicknames) | `package -> string list` |
| val | [`packageShadowingSymbols`](../sig/CL_PACKAGE.md#val-packageshadowingsymbols) | `package -> ClSym.sym list` |
| val | [`packageUseList`](../sig/CL_PACKAGE.md#val-packageuselist) | `package -> package list` |
| val | [`packageUsedByList`](../sig/CL_PACKAGE.md#val-packageusedbylist) | `package -> package list` |
| val | [`plnEnabled`](../sig/CL_PACKAGE.md#val-plnenabled) | `registry -> bool` |
| val | [`presentSymbols`](../sig/CL_PACKAGE.md#val-presentsymbols) | `package -> (ClSym.sym * status) list` |
| val | [`removePackageLocalNickname`](../sig/CL_PACKAGE.md#val-removepackagelocalnickname) | `registry * string * package -> bool` |
| val | [`renamePackage`](../sig/CL_PACKAGE.md#val-renamepackage) | `registry * package * string * string list -> package` |
| val | [`setPackageDocumentation`](../sig/CL_PACKAGE.md#val-setpackagedocumentation) | `package * string option -> unit` |
| val | [`setPlnEnabled`](../sig/CL_PACKAGE.md#val-setplnenabled) | `registry * bool -> unit` |
| val | [`shadow`](../sig/CL_PACKAGE.md#val-shadow) | `registry * string list * package -> unit` |
| val | [`shadowingImport`](../sig/CL_PACKAGE.md#val-shadowingimport) | `registry * ClSym.sym list * package -> unit` |
| val | [`specialOperatorNames`](../sig/CL_PACKAGE.md#val-specialoperatornames) | `string list` |
| val | [`strictResolver`](../sig/CL_PACKAGE.md#val-strictresolver) | `resolver` |
| val | [`unexport`](../sig/CL_PACKAGE.md#val-unexport) | `ClSym.sym list * package -> unit` |
| val | [`unintern`](../sig/CL_PACKAGE.md#val-unintern) | `registry * ClSym.sym * package -> bool` |
| val | [`uninternWith`](../sig/CL_PACKAGE.md#val-uninternwith) | `registry * resolver * ClSym.sym * package -> bool` |
| val | [`unusePackage`](../sig/CL_PACKAGE.md#val-unusepackage) | `package list * package -> unit` |
| val | [`usePackage`](../sig/CL_PACKAGE.md#val-usepackage) | `registry * package list * package -> unit` |
| val | [`usePackageWith`](../sig/CL_PACKAGE.md#val-usepackagewith) | `registry * resolver * package list * package -> unit` |

---

<sub>Generated by runedoc from lib/language/lisp/pkg/cl\_package.sml; do not edit.</sub>
