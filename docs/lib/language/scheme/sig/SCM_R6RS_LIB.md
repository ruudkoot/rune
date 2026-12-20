# signature SCM_R6RS_LIB

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_R6RS_LIB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/library/scm\_r6rs\_lib\_sig.sml](../../../../../lib/language/scheme/library/scm_r6rs_lib_sig.sml) |

## Synopsis

```sml
signature SCM_R6RS_LIB
structure ScmR6rsLib :> SCM_R6RS_LIB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmR6rsLib`](../str/ScmR6rsLib.md) |  | [lib/language/scheme/library/scm\_r6rs\_lib.sml](../../../../../lib/language/scheme/library/scm_r6rs_lib.sml) |

R6RS `(library ...)` and top-level program support for [`ScmLibrary`](../str/ScmLibrary.md)
(docs/plans/language/scheme.md, D6, D10, M18).

Implements R6RS sec. 7.1 library syntax and version/sub-version reference
matching, R6RS `(export (rename (internal external) ...))` and
`(import (for ... run | expand | (meta N)))` specifications, strict
`<definition> ... <expression> ...` library body ordering, prohibition
on mutating (`set!`) imported or exported bindings, built-in `(rnrs ...)`
fallback exports, and expand-time VM dependency initialization.

## Contents

[Exceptions and IR types](#exceptions-and-ir-types) &middot;
[Formatting and path helpers](#formatting-and-path-helpers) &middot;
[Version parsing and matching](#version-parsing-and-matching) &middot;
[Library names, export specs, and import specs](#library-names-export-specs-and-import-specs) &middot;
[R6RS library parsing and semantic checks](#r6rs-library-parsing-and-semantic-checks) &middot;
[Built-in R6RS libraries and expand-time VM initialization](#built-in-r6rs-libraries-and-expand-time-vm-initialization)

## Interface

<pre>
signature SCM_R6RS_LIB =
sig
  exception <a href="#exn-libraryerror">LibraryError</a> of ScmSource.span * string
  type <a href="#type-lib_name">lib_name</a> = string list
  type <a href="#type-version">version</a> = int list
  datatype <a href="#type-sub_ver_ref">sub_ver_ref</a> =
      <a href="#con-subverexact">SubVerExact</a> of int
    | <a href="#con-subverge">SubVerGe</a> of int
    | <a href="#con-subverle">SubVerLe</a> of int
    | <a href="#con-subverand">SubVerAnd</a> of sub_ver_ref list
    | <a href="#con-subveror">SubVerOr</a> of sub_ver_ref list
    | <a href="#con-subvernot">SubVerNot</a> of sub_ver_ref
  datatype <a href="#type-version_ref">version_ref</a> =
      <a href="#con-verany">VerAny</a>
    | <a href="#con-verexact">VerExact</a> of int list
    | <a href="#con-versub">VerSub</a> of sub_ver_ref list
    | <a href="#con-verand">VerAnd</a> of version_ref list
    | <a href="#con-veror">VerOr</a> of version_ref list
    | <a href="#con-vernot">VerNot</a> of version_ref
  datatype <a href="#type-export_spec">export_spec</a> =
      <a href="#con-exportid">ExportId</a> of {<a href="#fld-exportid.name">name</a> : string, <a href="#fld-exportid.span">span</a> : ScmSource.span}
    | <a href="#con-exportrename">ExportRename</a> of {<a href="#fld-exportrename.internal">internal</a> : string, <a href="#fld-exportrename.external">external</a> : string, <a href="#fld-exportrename.span">span</a> : ScmSource.span}
  datatype <a href="#type-import_set">import_set</a> =
      <a href="#con-implib">ImpLib</a> of {<a href="#fld-implib.name">name</a> : lib_name, <a href="#fld-implib.verref">verRef</a> : version_ref, <a href="#fld-implib.span">span</a> : ScmSource.span}
    | <a href="#con-imponly">ImpOnly</a> of import_set * string list * ScmSource.span
    | <a href="#con-impexcept">ImpExcept</a> of import_set * string list * ScmSource.span
    | <a href="#con-impprefix">ImpPrefix</a> of import_set * string * ScmSource.span
    | <a href="#con-imprename">ImpRename</a> of import_set * (string * string) list * ScmSource.span
    | <a href="#con-impfor">ImpFor</a> of import_set * int list * ScmSource.span
  type <a href="#type-library_def">library_def</a> = {
    <a href="#fld-library_def.name">name</a> : lib_name,
    <a href="#fld-library_def.version">version</a> : version option,
    <a href="#fld-library_def.exports">exports</a> : export_spec list,
    <a href="#fld-library_def.imports">imports</a> : import_set list,
    <a href="#fld-library_def.body">body</a> : ScmSyntaxObj.stx list,
    <a href="#fld-library_def.isr6rs">isR6rs</a> : bool,
    <a href="#fld-library_def.sourcefile">sourceFile</a> : string,
    <a href="#fld-library_def.span">span</a> : ScmSource.span
  }
  type <a href="#type-builtin_lib">builtin_lib</a> = {
    <a href="#fld-builtin_lib.name">name</a> : lib_name,
    <a href="#fld-builtin_lib.version">version</a> : version option,
    <a href="#fld-builtin_lib.exports">exports</a> : ScmExpand.exported_binding list
  }
  val <a href="#val-validpathpart">validPathPart</a> : string -&gt; bool
  val <a href="#val-libnametostring">libNameToString</a> : lib_name -&gt; string
  val <a href="#val-libnameeq">libNameEq</a> : lib_name * lib_name -&gt; bool
  val <a href="#val-libnamekey">libNameKey</a> : lib_name -&gt; string
  val <a href="#val-versiontostring">versionToString</a> : version -&gt; string
  val <a href="#val-parsesubverref">parseSubVerRef</a> : ScmSyntaxObj.stx -&gt; sub_ver_ref
  val <a href="#val-parseversionref">parseVersionRef</a> : ScmSyntaxObj.stx -&gt; version_ref
  val <a href="#val-versionmatches">versionMatches</a> : version option * version_ref -&gt; bool
  val <a href="#val-parselibname">parseLibName</a> : ScmSyntaxObj.stx -&gt; lib_name
  val <a href="#val-parselibnameandversion">parseLibNameAndVersion</a> : bool * ScmSyntaxObj.stx -&gt; lib_name * version option
  val <a href="#val-parselibrefwithver">parseLibRefWithVer</a> : bool * ScmSyntaxObj.stx -&gt; lib_name * version_ref
  val <a href="#val-parseimportlevel">parseImportLevel</a> : ScmSyntaxObj.stx -&gt; int
  val <a href="#val-parser6rsimportspec">parseR6rsImportSpec</a> : ScmDialect.config * ScmSyntaxObj.stx -&gt; import_set
  val <a href="#val-parser6rsexportspecs">parseR6rsExportSpecs</a> : ScmSyntaxObj.stx list -&gt; export_spec list
  val <a href="#val-scanr6rslibraryname">scanR6rsLibraryName</a> : ScmSyntaxObj.stx -&gt; lib_name option
  val <a href="#val-parser6rslibrary">parseR6rsLibrary</a> :
    ScmDialect.config *
    (ScmSource.span * ScmDialect.config * lib_name -&gt; unit) *
    string *
    ScmSyntaxObj.stx -&gt; library_def
  val <a href="#val-checkr6rslibrarybodyorder">checkR6rsLibraryBodyOrder</a> :
    ScmExpand.env *
    (ScmExpand.exported_binding * int) list *
    ScmSyntaxObj.stx list *
    ScmCore.program -&gt; unit
  val <a href="#val-checkr6rsimmutability">checkR6rsImmutability</a> : {
    <a href="#fld-checkr6rsimmutability.islibrary">isLibrary</a> : bool,
    <a href="#fld-checkr6rsimmutability.libname">libName</a> : lib_name,
    <a href="#fld-checkr6rsimmutability.span">span</a> : ScmSource.span,
    <a href="#fld-checkr6rsimmutability.exportedstamps">exportedStamps</a> : (int * string) list,
    <a href="#fld-checkr6rsimmutability.rawprog">rawProg</a> : ScmCore.program,
    <a href="#fld-checkr6rsimmutability.exports">exports</a> : ScmExpand.exported_binding list
  } -&gt; unit
  val <a href="#val-r6rsbuiltinlibs">r6rsBuiltinLibs</a> : unit -&gt; builtin_lib list
  val <a href="#val-initunitinexpandenv">initUnitInExpandEnv</a> : ScmCore.program * ScmExpand.env -&gt; ScmExpand.env
end
</pre>

## Exceptions and IR types

### <a name="exn-libraryerror"></a>`LibraryError`

```sml
exception LibraryError of ScmSource.span * string
```

Raised on malformed R6RS library syntax, version mismatches, immutability
violations, or invalid library body definition ordering.

### <a name="type-lib_name"></a>`lib_name`

```sml
type lib_name = string list
```

Canonical library name components, e.g. `["rnrs", "base"]`.

### <a name="type-version"></a>`version`

```sml
type version = int list
```

Exact non-negative integer library version components, e.g. `[6]`.

### <a name="type-sub_ver_ref"></a>`sub_ver_ref`

```sml
datatype sub_ver_ref =
    SubVerExact of int
  | SubVerGe of int
  | SubVerLe of int
  | SubVerAnd of sub_ver_ref list
  | SubVerOr of sub_ver_ref list
  | SubVerNot of sub_ver_ref
```

Sub-version constraint predicate for R6RS version references.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-subverexact"></a>`SubVerExact` | `int` |  |
| <a name="con-subverge"></a>`SubVerGe` | `int` |  |
| <a name="con-subverle"></a>`SubVerLe` | `int` |  |
| <a name="con-subverand"></a>`SubVerAnd` | `sub_ver_ref list` |  |
| <a name="con-subveror"></a>`SubVerOr` | `sub_ver_ref list` |  |
| <a name="con-subvernot"></a>`SubVerNot` | `sub_ver_ref` |  |

### <a name="type-version_ref"></a>`version_ref`

```sml
datatype version_ref =
    VerAny
  | VerExact of int list
  | VerSub of sub_ver_ref list
  | VerAnd of version_ref list
  | VerOr of version_ref list
  | VerNot of version_ref
```

Library version constraint ([`VerAny`](#con-verany) when omitted; R6RS predicates otherwise).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-verany"></a>`VerAny` |  |  |
| <a name="con-verexact"></a>`VerExact` | `int list` |  |
| <a name="con-versub"></a>`VerSub` | `sub_ver_ref list` |  |
| <a name="con-verand"></a>`VerAnd` | `version_ref list` |  |
| <a name="con-veror"></a>`VerOr` | `version_ref list` |  |
| <a name="con-vernot"></a>`VerNot` | `version_ref` |  |

### <a name="type-export_spec"></a>`export_spec`

```sml
datatype export_spec =
    ExportId of {name : string, span : ScmSource.span}
  | ExportRename of {internal : string, external : string, span : ScmSource.span}
```

Export declaration item (`id` or `(rename internal external)`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exportid"></a>`ExportId` | `{name : string, span : ScmSource.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exportid.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exportid.span"></a>`span` | `ScmSource.span` |  |
| <a name="con-exportrename"></a>`ExportRename` | `{internal : string, external : string, span : ScmSource.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exportrename.internal"></a>`internal` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exportrename.external"></a>`external` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exportrename.span"></a>`span` | `ScmSource.span` |  |

### <a name="type-import_set"></a>`import_set`

```sml
datatype import_set =
    ImpLib of {name : lib_name, verRef : version_ref, span : ScmSource.span}
  | ImpOnly of import_set * string list * ScmSource.span
  | ImpExcept of import_set * string list * ScmSource.span
  | ImpPrefix of import_set * string * ScmSource.span
  | ImpRename of import_set * (string * string) list * ScmSource.span
  | ImpFor of import_set * int list * ScmSource.span
```

Composable phased import set shared with [`ScmLibrary`](../str/ScmLibrary.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-implib"></a>`ImpLib` | `{name : lib_name, verRef : version_ref, span : ScmSource.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-implib.name"></a>`name` | `lib_name` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-implib.verref"></a>`verRef` | `version_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-implib.span"></a>`span` | `ScmSource.span` |  |
| <a name="con-imponly"></a>`ImpOnly` | `import_set * string list * ScmSource.span` |  |
| <a name="con-impexcept"></a>`ImpExcept` | `import_set * string list * ScmSource.span` |  |
| <a name="con-impprefix"></a>`ImpPrefix` | `import_set * string * ScmSource.span` |  |
| <a name="con-imprename"></a>`ImpRename` | `import_set * (string * string) list * ScmSource.span` |  |
| <a name="con-impfor"></a>`ImpFor` | `import_set * int list * ScmSource.span` |  |

### <a name="type-library_def"></a>`library_def`

```sml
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
```

Parsed library definition IR shared by R7RS and R6RS.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-library_def.name"></a>`name` | `lib_name` |  |
| <a name="fld-library_def.version"></a>`version` | `version option` |  |
| <a name="fld-library_def.exports"></a>`exports` | `export_spec list` |  |
| <a name="fld-library_def.imports"></a>`imports` | `import_set list` |  |
| <a name="fld-library_def.body"></a>`body` | `ScmSyntaxObj.stx list` |  |
| <a name="fld-library_def.isr6rs"></a>`isR6rs` | `bool` |  |
| <a name="fld-library_def.sourcefile"></a>`sourceFile` | `string` |  |
| <a name="fld-library_def.span"></a>`span` | `ScmSource.span` |  |

### <a name="type-builtin_lib"></a>`builtin_lib`

```sml
type builtin_lib = {
  name : lib_name,
  version : version option,
  exports : ScmExpand.exported_binding list
}
```

Built-in/pre-registered library descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-builtin_lib.name"></a>`name` | `lib_name` |  |
| <a name="fld-builtin_lib.version"></a>`version` | `version option` |  |
| <a name="fld-builtin_lib.exports"></a>`exports` | `ScmExpand.exported_binding list` |  |

## Formatting and path helpers

### <a name="val-validpathpart"></a>`validPathPart`

```sml
val validPathPart : string -> bool
```

`validPathPart s` returns `true` iff `s` is safe as a single library path segment.

### <a name="val-libnametostring"></a>`libNameToString`

```sml
val libNameToString : lib_name -> string
```

`libNameToString name` formats `name` as `"(a b ...)"`.

### <a name="val-libnameeq"></a>`libNameEq`

```sml
val libNameEq : lib_name * lib_name -> bool
```

`libNameEq (a, b)` returns `true` iff `a` and `b` denote the same library name.

### <a name="val-libnamekey"></a>`libNameKey`

```sml
val libNameKey : lib_name -> string
```

`libNameKey name` returns a collision-free canonical string key for `name`.

### <a name="val-versiontostring"></a>`versionToString`

```sml
val versionToString : version -> string
```

`versionToString ver` formats `ver` as `"(1 2 ...)"`.

## Version parsing and matching

### <a name="val-parsesubverref"></a>`parseSubVerRef`

```sml
val parseSubVerRef : ScmSyntaxObj.stx -> sub_ver_ref
```

`parseSubVerRef stx` parses an R6RS `<sub-version reference>`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-parseversionref"></a>`parseVersionRef`

```sml
val parseVersionRef : ScmSyntaxObj.stx -> version_ref
```

`parseVersionRef stx` parses an R6RS `<version reference>`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-versionmatches"></a>`versionMatches`

```sml
val versionMatches : version option * version_ref -> bool
```

`versionMatches (verOpt, verRef)` returns `true` iff `verOpt` satisfies `verRef`,
treating `NONE` identically to `SOME []` per R6RS sec. 7.1.

## Library names, export specs, and import specs

### <a name="val-parselibname"></a>`parseLibName`

```sml
val parseLibName : ScmSyntaxObj.stx -> lib_name
```

`parseLibName stx` parses a library name without a trailing version.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-parselibnameandversion"></a>`parseLibNameAndVersion`

```sml
val parseLibNameAndVersion : bool * ScmSyntaxObj.stx -> lib_name * version option
```

`parseLibNameAndVersion (allowVer, stx)` parses `(name ... [(ver)])`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed or includes a version when `allowVer = false`.

### <a name="val-parselibrefwithver"></a>`parseLibRefWithVer`

```sml
val parseLibRefWithVer : bool * ScmSyntaxObj.stx -> lib_name * version_ref
```

`parseLibRefWithVer (allowVer, stx)` parses `<library reference>` `(name ... [(ver-ref)])`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-parseimportlevel"></a>`parseImportLevel`

```sml
val parseImportLevel : ScmSyntaxObj.stx -> int
```

`parseImportLevel stx` parses an R6RS `<import level>` (`run`, `expand`, or `(meta N)`).

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is invalid.

### <a name="val-parser6rsimportspec"></a>`parseR6rsImportSpec`

```sml
val parseR6rsImportSpec : ScmDialect.config * ScmSyntaxObj.stx -> import_set
```

`parseR6rsImportSpec (cfg, stx)` parses an R6RS `<import spec>` enforcing that
`(for ...)` appears only at the outer level.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-parser6rsexportspecs"></a>`parseR6rsExportSpecs`

```sml
val parseR6rsExportSpecs : ScmSyntaxObj.stx list -> export_spec list
```

`parseR6rsExportSpecs args` parses R6RS `<export spec>` items (`id` or
`(rename (internal external) ...)`).

**Raises** [`LibraryError`](#exn-libraryerror) if any spec is malformed.

## R6RS library parsing and semantic checks

### <a name="val-scanr6rslibraryname"></a>`scanR6rsLibraryName`

```sml
val scanR6rsLibraryName : ScmSyntaxObj.stx -> lib_name option
```

`scanR6rsLibraryName stx` returns `SOME name` if `stx` is an R6RS `(library ...)` form.

### <a name="val-parser6rslibrary"></a>`parseR6rsLibrary`

```sml
val parseR6rsLibrary :
  ScmDialect.config *
  (ScmSource.span * ScmDialect.config * lib_name -> unit) *
  string *
  ScmSyntaxObj.stx -> library_def
```

`parseR6rsLibrary (cfg, checkAllowed, sourceFile, stx)` parses an R6RS
`(library (name ... [(ver)]) (export ...) (import ...) body ...)`.

**Raises** [`LibraryError`](#exn-libraryerror) on malformed syntax or standard segregation violations.

### <a name="val-checkr6rslibrarybodyorder"></a>`checkR6rsLibraryBodyOrder`

```sml
val checkR6rsLibraryBodyOrder :
  ScmExpand.env *
  (ScmExpand.exported_binding * int) list *
  ScmSyntaxObj.stx list *
  ScmCore.program -> unit
```

`checkR6rsLibraryBodyOrder (env, pubBindings, bodyForms, rawProg)` verifies
R6RS sec. 7.1 `<definition> ... <expression> ...` ordering for a library body.

**Raises** [`LibraryError`](#exn-libraryerror) if a definition follows an expression.

### <a name="val-checkr6rsimmutability"></a>`checkR6rsImmutability`

```sml
val checkR6rsImmutability : {
  isLibrary : bool,
  libName : lib_name,
  span : ScmSource.span,
  exportedStamps : (int * string) list,
  rawProg : ScmCore.program,
  exports : ScmExpand.exported_binding list
} -> unit
```

`checkR6rsImmutability args` verifies that no `set!` mutates an imported
binding (library or top-level program) or an exported binding (library).

**Raises** [`LibraryError`](#exn-libraryerror) on any mutation of an immutable binding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkr6rsimmutability.islibrary"></a>`isLibrary` | `bool` |  |
| <a name="fld-checkr6rsimmutability.libname"></a>`libName` | `lib_name` |  |
| <a name="fld-checkr6rsimmutability.span"></a>`span` | `ScmSource.span` |  |
| <a name="fld-checkr6rsimmutability.exportedstamps"></a>`exportedStamps` | `(int * string) list` |  |
| <a name="fld-checkr6rsimmutability.rawprog"></a>`rawProg` | `ScmCore.program` |  |
| <a name="fld-checkr6rsimmutability.exports"></a>`exports` | `ScmExpand.exported_binding list` |  |

## Built-in R6RS libraries and expand-time VM initialization

### <a name="val-r6rsbuiltinlibs"></a>`r6rsBuiltinLibs`

```sml
val r6rsBuiltinLibs : unit -> builtin_lib list
```

`r6rsBuiltinLibs ()` returns fallback `(rnrs ... (6))` and `(rscheme core)`
descriptors used when on-disk `.sls` files are absent.

### <a name="val-initunitinexpandenv"></a>`initUnitInExpandEnv`

```sml
val initUnitInExpandEnv : ScmCore.program * ScmExpand.env -> ScmExpand.env
```

`initUnitInExpandEnv (prog, env)` initializes compiled library unit `prog`
into `env`'s expand-time [`ScmInterp`](../str/ScmInterp.md) VM.

---

<sub>Generated by runedoc from lib/language/scheme/library/scm\_r6rs\_lib\_sig.sml; do not edit.</sub>
