# signature CL_PACKAGE

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_PACKAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 63 of 63 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/pkg/cl\_package\_sig.sml](../../../../../lib/language/lisp/pkg/cl_package_sig.sml) |

## Synopsis

```sml
signature CL_PACKAGE
structure ClPackage :> CL_PACKAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClPackage`](../str/ClPackage.md) | Full ANSI Common Lisp Chapter 11 packages, conflict detection/resolution, `DEFPACKAGE`, package iterators, and opt-in Package-Local Nicknames. | [lib/language/lisp/pkg/cl\_package.sml](../../../../../lib/language/lisp/pkg/cl_package.sml) |

Full ANSI Common Lisp Chapter 11 packages, symbol interning, name-conflict
detection and resolution, `DEFPACKAGE`, package iterators, and opt-in
Package-Local Nicknames (docs/plans/language/lisp.md, M3).

Initializes `COMMON-LISP` (`CL`) with all 978 standardized symbols exported,
`COMMON-LISP-USER` (`CL-USER`) using `CL`, and `KEYWORD` with
self-evaluating external constants.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Registry and standard packages](#registry-and-standard-packages) &middot;
[Package accessors and lifecycle](#package-accessors-and-lifecycle) &middot;
[Symbol interning, accessibility, and conflicts](#symbol-interning-accessibility-and-conflicts) &middot;
[Package iterators and DEFPACKAGE](#package-iterators-and-defpackage) &middot;
[Package-Local Nicknames (PLN extension)](#package-local-nicknames-pln-extension)

## Interface

<pre>
signature CL_PACKAGE =
sig
  type <a href="#type-package">package</a>
  type <a href="#type-registry">registry</a>
  datatype <a href="#type-status">status</a> =
      <a href="#con-internal">Internal</a>
    | <a href="#con-external">External</a>
    | <a href="#con-inherited">Inherited</a>
  datatype <a href="#type-symbol_type">symbol_type</a> =
      <a href="#con-iterinternal">IterInternal</a>
    | <a href="#con-iterexternal">IterExternal</a>
    | <a href="#con-iterinherited">IterInherited</a>
  datatype <a href="#type-conflict_kind">conflict_kind</a> =
      <a href="#con-importconflict">ImportConflict</a>
    | <a href="#con-exportconflict">ExportConflict</a>
    | <a href="#con-exportinaccessible">ExportInaccessible</a>
    | <a href="#con-usepackageconflict">UsePackageConflict</a>
    | <a href="#con-uninternconflict">UninternConflict</a>
    | <a href="#con-deleteusedconflict">DeleteUsedConflict</a>
  type <a href="#type-conflict">conflict</a> = {
    <a href="#fld-conflict.kind">kind</a> : conflict_kind,
    <a href="#fld-conflict.targetpkg">targetPkg</a> : package,
    <a href="#fld-conflict.symname">symName</a> : string,
    <a href="#fld-conflict.existing">existing</a> : ClSym.sym option,
    <a href="#fld-conflict.incoming">incoming</a> : ClSym.sym list,
    <a href="#fld-conflict.message">message</a> : string
  }
  datatype <a href="#type-resolution">resolution</a> =
      <a href="#con-keepexisting">KeepExisting</a>
    | <a href="#con-useincoming">UseIncoming</a> of ClSym.sym
    | <a href="#con-uninternexisting">UninternExisting</a>
    | <a href="#con-shadowsymbol">ShadowSymbol</a> of ClSym.sym
    | <a href="#con-continueaction">ContinueAction</a>
    | <a href="#con-abortconflict">AbortConflict</a>
  type <a href="#type-resolver">resolver</a> = conflict -&gt; resolution
  type <a href="#type-defpackage_spec">defpackage_spec</a> = {
    <a href="#fld-defpackage_spec.name">name</a> : string,
    <a href="#fld-defpackage_spec.nicknames">nicknames</a> : string list,
    <a href="#fld-defpackage_spec.documentation">documentation</a> : string option,
    <a href="#fld-defpackage_spec.size">size</a> : int option,
    <a href="#fld-defpackage_spec.shadows">shadows</a> : string list,
    <a href="#fld-defpackage_spec.shadowingimportfrom">shadowingImportFrom</a> : (string * string list) list,
    <a href="#fld-defpackage_spec.use">use</a> : string list option,
    <a href="#fld-defpackage_spec.importfrom">importFrom</a> : (string * string list) list,
    <a href="#fld-defpackage_spec.interns">interns</a> : string list,
    <a href="#fld-defpackage_spec.exports">exports</a> : string list,
    <a href="#fld-defpackage_spec.localnicknames">localNicknames</a> : (string * string) list
  }
  exception <a href="#exn-packageerror">PackageError</a> of {<a href="#fld-packageerror.pkgname">pkgName</a> : string option, <a href="#fld-packageerror.message">message</a> : string}
  val <a href="#val-newregistry">newRegistry</a> : unit -&gt; registry
  val <a href="#val-newregistrywith">newRegistryWith</a> : {<a href="#fld-newregistrywith.plnenabled">plnEnabled</a> : bool} -&gt; registry
  val <a href="#val-plnenabled">plnEnabled</a> : registry -&gt; bool
  val <a href="#val-setplnenabled">setPlnEnabled</a> : registry * bool -&gt; unit
  val <a href="#val-clpackage">clPackage</a> : registry -&gt; package
  val <a href="#val-cluserpackage">clUserPackage</a> : registry -&gt; package
  val <a href="#val-keywordpackage">keywordPackage</a> : registry -&gt; package
  val <a href="#val-allclsymbolnames">allClSymbolNames</a> : string list
  val <a href="#val-specialoperatornames">specialOperatorNames</a> : string list
  val <a href="#val-strictresolver">strictResolver</a> : resolver
  val <a href="#val-packageid">packageId</a> : package -&gt; int
  val <a href="#val-packageequal">packageEqual</a> : package * package -&gt; bool
  val <a href="#val-packagename">packageName</a> : package -&gt; string option
  val <a href="#val-packagenicknames">packageNicknames</a> : package -&gt; string list
  val <a href="#val-packageuselist">packageUseList</a> : package -&gt; package list
  val <a href="#val-packageusedbylist">packageUsedByList</a> : package -&gt; package list
  val <a href="#val-packageshadowingsymbols">packageShadowingSymbols</a> : package -&gt; ClSym.sym list
  val <a href="#val-packagedocumentation">packageDocumentation</a> : package -&gt; string option
  val <a href="#val-setpackagedocumentation">setPackageDocumentation</a> : package * string option -&gt; unit
  val <a href="#val-isdeleted">isDeleted</a> : package -&gt; bool
  val <a href="#val-findpackage">findPackage</a> : registry * string -&gt; package option
  val <a href="#val-findpackagein">findPackageIn</a> : registry * package * string -&gt; package option
  val <a href="#val-listallpackages">listAllPackages</a> : registry -&gt; package list
  val <a href="#val-makepackage">makePackage</a> : registry * {
    <a href="#fld-makepackage.name">name</a> : string,
    <a href="#fld-makepackage.nicknames">nicknames</a> : string list,
    <a href="#fld-makepackage.use">use</a> : package list
  } -&gt; package
  val <a href="#val-renamepackage">renamePackage</a> : registry * package * string * string list -&gt; package
  val <a href="#val-deletepackage">deletePackage</a> : registry * package -&gt; bool
  val <a href="#val-deletepackagewith">deletePackageWith</a> : registry * resolver * package -&gt; bool
  val <a href="#val-intern">intern</a> : registry * string * package -&gt; ClSym.sym * status option
  val <a href="#val-findsymbol">findSymbol</a> : string * package -&gt; (ClSym.sym * status) option
  val <a href="#val-findallsymbols">findAllSymbols</a> : registry * string -&gt; ClSym.sym list
  val <a href="#val-unintern">unintern</a> : registry * ClSym.sym * package -&gt; bool
  val <a href="#val-uninternwith">uninternWith</a> : registry * resolver * ClSym.sym * package -&gt; bool
  val <a href="#val-export">export</a> : registry * ClSym.sym list * package -&gt; unit
  val <a href="#val-exportwith">exportWith</a> : registry * resolver * ClSym.sym list * package -&gt; unit
  val <a href="#val-unexport">unexport</a> : ClSym.sym list * package -&gt; unit
  val <a href="#val-import">import</a> : registry * ClSym.sym list * package -&gt; unit
  val <a href="#val-importwith">importWith</a> : registry * resolver * ClSym.sym list * package -&gt; unit
  val <a href="#val-shadow">shadow</a> : registry * string list * package -&gt; unit
  val <a href="#val-shadowingimport">shadowingImport</a> : registry * ClSym.sym list * package -&gt; unit
  val <a href="#val-usepackage">usePackage</a> : registry * package list * package -&gt; unit
  val <a href="#val-usepackagewith">usePackageWith</a> : registry * resolver * package list * package -&gt; unit
  val <a href="#val-unusepackage">unusePackage</a> : package list * package -&gt; unit
  val <a href="#val-gentemp">gentemp</a> : registry * string * package -&gt; ClSym.sym
  val <a href="#val-presentsymbols">presentSymbols</a> : package -&gt; (ClSym.sym * status) list
  val <a href="#val-externalsymbols">externalSymbols</a> : package -&gt; ClSym.sym list
  val <a href="#val-inheritedsymbols">inheritedSymbols</a> : package -&gt; ClSym.sym list
  val <a href="#val-packageiterator">packageIterator</a> : package list * symbol_type list -&gt; unit -&gt; (ClSym.sym * status * package) option
  val <a href="#val-defpackage">defpackage</a> : registry * defpackage_spec -&gt; package
  val <a href="#val-defpackagewith">defpackageWith</a> : registry * resolver * defpackage_spec -&gt; package
  val <a href="#val-packagelocalnicknames">packageLocalNicknames</a> : registry * package -&gt; (string * package) list
  val <a href="#val-packagelocallynicknamedbylist">packageLocallyNicknamedByList</a> : registry * package -&gt; package list
  val <a href="#val-addpackagelocalnickname">addPackageLocalNickname</a> : registry * string * package * package -&gt; unit
  val <a href="#val-removepackagelocalnickname">removePackageLocalNickname</a> : registry * string * package -&gt; bool
end
</pre>

## Types and exceptions

### <a name="type-package"></a>`package`

```sml
type package
```

Mutable ANSI Common Lisp package descriptor.

### <a name="type-registry"></a>`registry`

```sml
type registry
```

Package system registry holding live packages, name/nickname tables, and
opt-in extension flags.

### <a name="type-status"></a>`status`

```sml
datatype status =
    Internal
  | External
  | Inherited
```

Accessibility status of a symbol within a package (`find-symbol`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-internal"></a>`Internal` |  |  |
| <a name="con-external"></a>`External` |  |  |
| <a name="con-inherited"></a>`Inherited` |  |  |

### <a name="type-symbol_type"></a>`symbol_type`

```sml
datatype symbol_type =
    IterInternal
  | IterExternal
  | IterInherited
```

Symbol visibility selector for [`packageIterator`](#val-packageiterator) (`with-package-iterator`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-iterinternal"></a>`IterInternal` |  |  |
| <a name="con-iterexternal"></a>`IterExternal` |  |  |
| <a name="con-iterinherited"></a>`IterInherited` |  |  |

### <a name="type-conflict_kind"></a>`conflict_kind`

```sml
datatype conflict_kind =
    ImportConflict
  | ExportConflict
  | ExportInaccessible
  | UsePackageConflict
  | UninternConflict
  | DeleteUsedConflict
```

Classification of CLHS section 11.1.1.2.5 / Chapter 11 package errors and name
conflicts.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-importconflict"></a>`ImportConflict` |  |  |
| <a name="con-exportconflict"></a>`ExportConflict` |  |  |
| <a name="con-exportinaccessible"></a>`ExportInaccessible` |  |  |
| <a name="con-usepackageconflict"></a>`UsePackageConflict` |  |  |
| <a name="con-uninternconflict"></a>`UninternConflict` |  |  |
| <a name="con-deleteusedconflict"></a>`DeleteUsedConflict` |  |  |

### <a name="type-conflict"></a>`conflict`

```sml
type conflict = {
  kind : conflict_kind,
  targetPkg : package,
  symName : string,
  existing : ClSym.sym option,
  incoming : ClSym.sym list,
  message : string
}
```

Structured record describing a correctable Chapter 11 package conflict.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conflict.kind"></a>`kind` | `conflict_kind` |  |
| <a name="fld-conflict.targetpkg"></a>`targetPkg` | `package` |  |
| <a name="fld-conflict.symname"></a>`symName` | `string` |  |
| <a name="fld-conflict.existing"></a>`existing` | `ClSym.sym option` |  |
| <a name="fld-conflict.incoming"></a>`incoming` | `ClSym.sym list` |  |
| <a name="fld-conflict.message"></a>`message` | `string` |  |

### <a name="type-resolution"></a>`resolution`

```sml
datatype resolution =
    KeepExisting
  | UseIncoming of ClSym.sym
  | UninternExisting
  | ShadowSymbol of ClSym.sym
  | ContinueAction
  | AbortConflict
```

Restart action chosen by a conflict resolver callback.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keepexisting"></a>`KeepExisting` |  |  |
| <a name="con-useincoming"></a>`UseIncoming` | `ClSym.sym` |  |
| <a name="con-uninternexisting"></a>`UninternExisting` |  |  |
| <a name="con-shadowsymbol"></a>`ShadowSymbol` | `ClSym.sym` |  |
| <a name="con-continueaction"></a>`ContinueAction` |  |  |
| <a name="con-abortconflict"></a>`AbortConflict` |  |  |

### <a name="type-resolver"></a>`resolver`

```sml
type resolver = conflict -> resolution
```

Callback invoked to resolve correctable Chapter 11 conflicts.

### <a name="type-defpackage_spec"></a>`defpackage_spec`

```sml
type defpackage_spec = {
  name : string,
  nicknames : string list,
  documentation : string option,
  size : int option,
  shadows : string list,
  shadowingImportFrom : (string * string list) list,
  use : string list option,
  importFrom : (string * string list) list,
  interns : string list,
  exports : string list,
  localNicknames : (string * string) list
}
```

Declarative specification corresponding to ANSI `DEFPACKAGE` clauses.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defpackage_spec.name"></a>`name` | `string` |  |
| <a name="fld-defpackage_spec.nicknames"></a>`nicknames` | `string list` |  |
| <a name="fld-defpackage_spec.documentation"></a>`documentation` | `string option` |  |
| <a name="fld-defpackage_spec.size"></a>`size` | `int option` |  |
| <a name="fld-defpackage_spec.shadows"></a>`shadows` | `string list` |  |
| <a name="fld-defpackage_spec.shadowingimportfrom"></a>`shadowingImportFrom` | `(string * string list) list` |  |
| <a name="fld-defpackage_spec.use"></a>`use` | `string list option` |  |
| <a name="fld-defpackage_spec.importfrom"></a>`importFrom` | `(string * string list) list` |  |
| <a name="fld-defpackage_spec.interns"></a>`interns` | `string list` |  |
| <a name="fld-defpackage_spec.exports"></a>`exports` | `string list` |  |
| <a name="fld-defpackage_spec.localnicknames"></a>`localNicknames` | `(string * string) list` |  |

### <a name="exn-packageerror"></a>`PackageError`

```sml
exception PackageError of {pkgName : string option, message : string}
```

Raised on unresolvable package errors, deleted-package operations, or
aborted Chapter 11 name conflicts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packageerror.pkgname"></a>`pkgName` | `string option` |  |
| <a name="fld-packageerror.message"></a>`message` | `string` |  |

## Registry and standard packages

### <a name="val-newregistry"></a>`newRegistry`

```sml
val newRegistry : unit -> registry
```

`newRegistry ()` creates a strict ANSI package registry with `COMMON-LISP`
(978 exports), `COMMON-LISP-USER`, `KEYWORD`, and PLN disabled.

### <a name="val-newregistrywith"></a>`newRegistryWith`

```sml
val newRegistryWith : {plnEnabled : bool} -> registry
```

`newRegistryWith {plnEnabled}` creates a package registry with optional
Package-Local Nicknames enabled according to `plnEnabled`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newregistrywith.plnenabled"></a>`plnEnabled` | `bool` |  |

### <a name="val-plnenabled"></a>`plnEnabled`

```sml
val plnEnabled : registry -> bool
```

`plnEnabled reg` returns `true` iff Package-Local Nicknames are enabled
in `reg`.

### <a name="val-setplnenabled"></a>`setPlnEnabled`

```sml
val setPlnEnabled : registry * bool -> unit
```

`setPlnEnabled (reg, flag)` enables or disables Package-Local Nicknames in
`reg`.

### <a name="val-clpackage"></a>`clPackage`

```sml
val clPackage : registry -> package
```

`clPackage reg` returns the `COMMON-LISP` (`CL`) package of `reg`.

### <a name="val-cluserpackage"></a>`clUserPackage`

```sml
val clUserPackage : registry -> package
```

`clUserPackage reg` returns the `COMMON-LISP-USER` (`CL-USER`) package of
`reg`.

### <a name="val-keywordpackage"></a>`keywordPackage`

```sml
val keywordPackage : registry -> package
```

`keywordPackage reg` returns the `KEYWORD` package of `reg`.

### <a name="val-allclsymbolnames"></a>`allClSymbolNames`

```sml
val allClSymbolNames : string list
```

The 978 standardized external symbol names of `COMMON-LISP` in sorted
ASCII order.

### <a name="val-specialoperatornames"></a>`specialOperatorNames`

```sml
val specialOperatorNames : string list
```

The 25 standardized special operator names of `COMMON-LISP`.

### <a name="val-strictresolver"></a>`strictResolver`

```sml
val strictResolver : resolver
```

`strictResolver c` aborts every conflict with [`AbortConflict`](#con-abortconflict), causing
[`PackageError`](#exn-packageerror).

## Package accessors and lifecycle

### <a name="val-packageid"></a>`packageId`

```sml
val packageId : package -> int
```

`packageId p` returns the unique monotonic integer ID of `p`.

### <a name="val-packageequal"></a>`packageEqual`

```sml
val packageEqual : package * package -> bool
```

`packageEqual (a, b)` returns `true` iff `a` and `b` are the same package.

### <a name="val-packagename"></a>`packageName`

```sml
val packageName : package -> string option
```

`packageName p` returns `SOME name` of `p`, or `NONE` if `p` has been
deleted.

### <a name="val-packagenicknames"></a>`packageNicknames`

```sml
val packageNicknames : package -> string list
```

`packageNicknames p` returns the nicknames of `p` (`[]` if deleted).

### <a name="val-packageuselist"></a>`packageUseList`

```sml
val packageUseList : package -> package list
```

`packageUseList p` returns the packages used by `p` (`package-use-list`).

### <a name="val-packageusedbylist"></a>`packageUsedByList`

```sml
val packageUsedByList : package -> package list
```

`packageUsedByList p` returns the packages that use `p`
(`package-used-by-list`).

### <a name="val-packageshadowingsymbols"></a>`packageShadowingSymbols`

```sml
val packageShadowingSymbols : package -> ClSym.sym list
```

`packageShadowingSymbols p` returns the shadowing symbols present in `p`.

### <a name="val-packagedocumentation"></a>`packageDocumentation`

```sml
val packageDocumentation : package -> string option
```

`packageDocumentation p` returns the documentation string of `p`, if any.

### <a name="val-setpackagedocumentation"></a>`setPackageDocumentation`

```sml
val setPackageDocumentation : package * string option -> unit
```

`setPackageDocumentation (p, docOpt)` sets the documentation string of `p`.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-isdeleted"></a>`isDeleted`

```sml
val isDeleted : package -> bool
```

`isDeleted p` returns `true` iff `p` has been deleted by [`deletePackage`](#val-deletepackage).

### <a name="val-findpackage"></a>`findPackage`

```sml
val findPackage : registry * string -> package option
```

`findPackage (reg, name)` looks up a live package by primary name or
global nickname.

### <a name="val-findpackagein"></a>`findPackageIn`

```sml
val findPackageIn : registry * package * string -> package option
```

`findPackageIn (reg, curPkg, name)` looks up `name` in `curPkg`'s local
nicknames first when PLN is enabled, falling back to [`findPackage`](#val-findpackage).

### <a name="val-listallpackages"></a>`listAllPackages`

```sml
val listAllPackages : registry -> package list
```

`listAllPackages reg` returns all live packages in `reg` in creation
order.

### <a name="val-makepackage"></a>`makePackage`

```sml
val makePackage : registry * {
  name : string,
  nicknames : string list,
  use : package list
} -> package
```

`makePackage (reg, {name, nicknames, use})` creates a new package with the
given name, nicknames, and used packages.

**Raises** [`PackageError`](#exn-packageerror) on name/nickname collisions, deleted `use`
packages, or unresolved `use` name conflicts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makepackage.name"></a>`name` | `string` |  |
| <a name="fld-makepackage.nicknames"></a>`nicknames` | `string list` |  |
| <a name="fld-makepackage.use"></a>`use` | `package list` |  |

### <a name="val-renamepackage"></a>`renamePackage`

```sml
val renamePackage : registry * package * string * string list -> package
```

`renamePackage (reg, p, newName, newNicknames)` changes the name and
nicknames of `p` and returns `p`.

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted or a name/nickname belongs to
another package.

### <a name="val-deletepackage"></a>`deletePackage`

```sml
val deletePackage : registry * package -> bool
```

`deletePackage (reg, p)` deletes `p` strictly (failing if used by other
packages), returning `false` if already deleted.

**Raises** [`PackageError`](#exn-packageerror) if `p` is standard or still used by another package.

### <a name="val-deletepackagewith"></a>`deletePackageWith`

```sml
val deletePackageWith : registry * resolver * package -> bool
```

`deletePackageWith (reg, r, p)` deletes `p`, invoking `r` if `p` is still
used by other packages.

**Raises** [`PackageError`](#exn-packageerror) if `p` is standard or `r` aborts.

## Symbol interning, accessibility, and conflicts

### <a name="val-intern"></a>`intern`

```sml
val intern : registry * string * package -> ClSym.sym * status option
```

`intern (reg, name, p)` finds or creates a symbol named `name` in `p`,
returning `(sym, statusOpt)` where `statusOpt` is `NONE` if newly created.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-findsymbol"></a>`findSymbol`

```sml
val findSymbol : string * package -> (ClSym.sym * status) option
```

`findSymbol (name, p)` searches `p` and its use list for a symbol named
`name`, returning its accessibility status or `NONE`.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-findallsymbols"></a>`findAllSymbols`

```sml
val findAllSymbols : registry * string -> ClSym.sym list
```

`findAllSymbols (reg, name)` returns all distinct symbols named `name`
present in any live package of `reg`.

### <a name="val-unintern"></a>`unintern`

```sml
val unintern : registry * ClSym.sym * package -> bool
```

`unintern (reg, s, p)` strictly removes present symbol `s` from `p`,
clearing `s`'s home package if it was `p`.

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted or removal exposes a name
conflict.

### <a name="val-uninternwith"></a>`uninternWith`

```sml
val uninternWith : registry * resolver * ClSym.sym * package -> bool
```

`uninternWith (reg, r, s, p)` removes present symbol `s` from `p`,
invoking `r` if removal exposes an inheritance conflict.

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted or `r` aborts.

### <a name="val-export"></a>`export`

```sml
val export : registry * ClSym.sym list * package -> unit
```

`export (reg, syms, p)` strictly exports accessible symbols `syms` from
`p`.

**Raises** [`PackageError`](#exn-packageerror) on inaccessible symbols, deleted packages, or
name conflicts in using packages.

### <a name="val-exportwith"></a>`exportWith`

```sml
val exportWith : registry * resolver * ClSym.sym list * package -> unit
```

`exportWith (reg, r, syms, p)` exports `syms` from `p`, invoking `r` on
inaccessible symbols or name conflicts in using packages.

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted or `r` aborts.

### <a name="val-unexport"></a>`unexport`

```sml
val unexport : ClSym.sym list * package -> unit
```

`unexport (syms, p)` demotes external symbols `syms` of `p` back to
internal (no-op on internal/inherited symbols).

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted, `p` is `KEYWORD`, or a symbol
is not accessible in `p`.

### <a name="val-import"></a>`import`

```sml
val import : registry * ClSym.sym list * package -> unit
```

`import (reg, syms, p)` strictly imports `syms` into `p` as internal
symbols, setting home package to `p` when previously uninterned.

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted or a name conflict occurs.

### <a name="val-importwith"></a>`importWith`

```sml
val importWith : registry * resolver * ClSym.sym list * package -> unit
```

`importWith (reg, r, syms, p)` imports `syms` into `p`, invoking `r` on
name conflicts.

**Raises** [`PackageError`](#exn-packageerror) if `p` is deleted or `r` aborts.

### <a name="val-shadow"></a>`shadow`

```sml
val shadow : registry * string list * package -> unit
```

`shadow (reg, names, p)` ensures each name in `names` is shadowed by a
present symbol in `p` without signaling conflicts.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-shadowingimport"></a>`shadowingImport`

```sml
val shadowingImport : registry * ClSym.sym list * package -> unit
```

`shadowingImport (reg, syms, p)` imports `syms` into `p` as shadowing
symbols, uninterning any conflicting present symbols.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-usepackage"></a>`usePackage`

```sml
val usePackage : registry * package list * package -> unit
```

`usePackage (reg, uses, p)` strictly adds `uses` to `p`'s use list.

**Raises** [`PackageError`](#exn-packageerror) if any package is deleted or a name conflict occurs.

### <a name="val-usepackagewith"></a>`usePackageWith`

```sml
val usePackageWith : registry * resolver * package list * package -> unit
```

`usePackageWith (reg, r, uses, p)` adds `uses` to `p`'s use list,
invoking `r` on any section 11.1.1.2.5 name conflicts.

**Raises** [`PackageError`](#exn-packageerror) if any package is deleted or `r` aborts.

### <a name="val-unusepackage"></a>`unusePackage`

```sml
val unusePackage : package list * package -> unit
```

`unusePackage (uses, p)` removes `uses` from `p`'s use list.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-gentemp"></a>`gentemp`

```sml
val gentemp : registry * string * package -> ClSym.sym
```

`gentemp (reg, prefix, p)` interns a fresh symbol starting with `prefix`
whose name was not previously accessible in `p` (`CL:GENTEMP`).

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

## Package iterators and DEFPACKAGE

### <a name="val-presentsymbols"></a>`presentSymbols`

```sml
val presentSymbols : package -> (ClSym.sym * status) list
```

`presentSymbols p` returns all external and internal `(sym, status)` pairs
present in `p` in deterministic order.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-externalsymbols"></a>`externalSymbols`

```sml
val externalSymbols : package -> ClSym.sym list
```

`externalSymbols p` returns all external symbols of `p` in sorted name
order.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-inheritedsymbols"></a>`inheritedSymbols`

```sml
val inheritedSymbols : package -> ClSym.sym list
```

`inheritedSymbols p` returns all non-shadowed inherited symbols of `p` in
deterministic order.

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-packageiterator"></a>`packageIterator`

```sml
val packageIterator : package list * symbol_type list -> unit -> (ClSym.sym * status * package) option
```

`packageIterator (pkgs, types)` returns a stateful iterator yielding
`SOME (sym, status, pkg)` or `NONE` per `with-package-iterator`.

**Raises** [`PackageError`](#exn-packageerror) if `types` is empty or any package is deleted.

### <a name="val-defpackage"></a>`defpackage`

```sml
val defpackage : registry * defpackage_spec -> package
```

`defpackage (reg, spec)` strictly creates or updates a package according
to ANSI `DEFPACKAGE` clause ordering.

**Raises** [`PackageError`](#exn-packageerror) on missing packages/symbols, PLN in strict mode,
or unresolved conflicts.

### <a name="val-defpackagewith"></a>`defpackageWith`

```sml
val defpackageWith : registry * resolver * defpackage_spec -> package
```

`defpackageWith (reg, r, spec)` creates or updates a package per
`DEFPACKAGE`, invoking `r` on any name conflicts.

**Raises** [`PackageError`](#exn-packageerror) on missing packages/symbols, PLN in strict mode, or
if `r` aborts.

## Package-Local Nicknames (PLN extension)

### <a name="val-packagelocalnicknames"></a>`packageLocalNicknames`

```sml
val packageLocalNicknames : registry * package -> (string * package) list
```

`packageLocalNicknames (reg, p)` returns the `(localNick, targetPkg)`
bindings configured on `p` (`[]` when PLN is disabled).

**Raises** [`PackageError`](#exn-packageerror) if `p` has been deleted.

### <a name="val-packagelocallynicknamedbylist"></a>`packageLocallyNicknamedByList`

```sml
val packageLocallyNicknamedByList : registry * package -> package list
```

`packageLocallyNicknamedByList (reg, targetPkg)` returns all live packages
that define a local nickname pointing to `targetPkg`.

**Raises** [`PackageError`](#exn-packageerror) if `targetPkg` has been deleted.

### <a name="val-addpackagelocalnickname"></a>`addPackageLocalNickname`

```sml
val addPackageLocalNickname : registry * string * package * package -> unit
```

`addPackageLocalNickname (reg, localNick, targetPkg, inPkg)` defines
`localNick` for `targetPkg` inside `inPkg`.

**Raises** [`PackageError`](#exn-packageerror) if PLN is disabled, a package is deleted, or
`localNick` is reserved (`"CL"`, `"COMMON-LISP"`, `"KEYWORD"`).

### <a name="val-removepackagelocalnickname"></a>`removePackageLocalNickname`

```sml
val removePackageLocalNickname : registry * string * package -> bool
```

`removePackageLocalNickname (reg, localNick, inPkg)` removes `localNick`
from `inPkg`, returning `true` if a binding was removed.

**Raises** [`PackageError`](#exn-packageerror) if PLN is disabled or `inPkg` has been deleted.

---

<sub>Generated by runedoc from lib/language/lisp/pkg/cl\_package\_sig.sml; do not edit.</sub>
