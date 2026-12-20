# signature SCM_LIBRARY

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_LIBRARY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/library/scm\_library\_sig.sml](../../../../../lib/language/scheme/library/scm_library_sig.sml) |

## Synopsis

```sml
signature SCM_LIBRARY
structure ScmLibrary :> SCM_LIBRARY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmLibrary`](../str/ScmLibrary.md) | Unified Scheme library system IR, R7RS-small `(define-library ...)` loader, `cond-expand`, `include`/`include-ci`/`include-library-declarations`, dependency topological sorting, and unit linker (docs/plans/language/scheme.md, D10, D12, M14, M18). | [lib/language/scheme/library/scm\_library.sml](../../../../../lib/language/scheme/library/scm_library.sml) |

Unified Scheme library system IR, R7RS-small `(define-library ...)`
loader, `cond-expand`, `include`/`include-ci`/`include-library-declarations`,
and unit linker (docs/plans/language/scheme.md, D10, D12, M14, M18).

Provides the shared [`ScmLibrary`](../str/ScmLibrary.md) intermediate representation used by both
R7RS-small (`define-library`, `.sld`) and R6RS (`library`, `.sls`, M18),
enforcing strict `--language` segregation (`(rnrs ...)` invisible in R7RS;
`(scheme ...)` invisible in R6RS), opt-in SRFI gating (`--ext=srfi*`),
circular import detection, and `ScmIface`\-ready per-library compilation
units (`M24`).

## Contents

[Exceptions and diagnostics](#exceptions-and-diagnostics) &middot;
[Library names, versions, and keys](#library-names-versions-and-keys) &middot;
[Unified library IR (\`M14\` &amp; \`M18\`)](#unified-library-ir-m14--m18) &middot;
[Feature queries and path resolution](#feature-queries-and-path-resolution) &middot;
[Parsing, dependency ordering, and compilation](#parsing-dependency-ordering-and-compilation)

## Interface

<pre>
signature SCM_LIBRARY =
sig
  exception <a href="#exn-libraryerror">LibraryError</a> of ScmSource.span * string
  val <a href="#val-formaterror">formatError</a> : ScmSource.span * string -&gt; string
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
  val <a href="#val-libnametostring">libNameToString</a> : lib_name -&gt; string
  val <a href="#val-libnameeq">libNameEq</a> : lib_name * lib_name -&gt; bool
  val <a href="#val-libnamecompare">libNameCompare</a> : lib_name * lib_name -&gt; order
  val <a href="#val-libnamekey">libNameKey</a> : lib_name -&gt; string
  val <a href="#val-versiontostring">versionToString</a> : version -&gt; string
  val <a href="#val-versionmatches">versionMatches</a> : version option * version_ref -&gt; bool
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
  datatype <a href="#type-feature_req">feature_req</a> =
      <a href="#con-featid">FeatId</a> of string
    | <a href="#con-featlib">FeatLib</a> of lib_name
    | <a href="#con-featand">FeatAnd</a> of feature_req list
    | <a href="#con-feator">FeatOr</a> of feature_req list
    | <a href="#con-featnot">FeatNot</a> of feature_req
    | <a href="#con-featelse">FeatElse</a>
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
  type <a href="#type-program_def">program_def</a> = {
    <a href="#fld-program_def.libraries">libraries</a> : library_def list,
    <a href="#fld-program_def.imports">imports</a> : import_set list,
    <a href="#fld-program_def.body">body</a> : ScmSyntaxObj.stx list,
    <a href="#fld-program_def.hasexplicitimports">hasExplicitImports</a> : bool,
    <a href="#fld-program_def.isr6rs">isR6rs</a> : bool,
    <a href="#fld-program_def.sourcefile">sourceFile</a> : string,
    <a href="#fld-program_def.span">span</a> : ScmSource.span
  }
  type <a href="#type-exported_global_info">exported_global_info</a> = {
    <a href="#fld-exported_global_info.lib">lib</a> : ScmCore.lib_ref,
    <a href="#fld-exported_global_info.slot">slot</a> : int,
    <a href="#fld-exported_global_info.internalname">internalName</a> : string,
    <a href="#fld-exported_global_info.externalname">externalName</a> : string
  }
  type <a href="#type-lib_iface">lib_iface</a> = {
    <a href="#fld-lib_iface.name">name</a> : lib_name,
    <a href="#fld-lib_iface.version">version</a> : version option,
    <a href="#fld-lib_iface.std">std</a> : ScmDialect.std,
    <a href="#fld-lib_iface.phasing">phasing</a> : ScmDialect.phasing,
    <a href="#fld-lib_iface.deps">deps</a> : (lib_name * version option) list,
    <a href="#fld-lib_iface.exports">exports</a> : ScmExpand.exported_binding list,
    <a href="#fld-lib_iface.hiddenexports">hiddenExports</a> : ScmExpand.exported_binding list,
    <a href="#fld-lib_iface.globals">globals</a> : exported_global_info list,
    <a href="#fld-lib_iface.isr6rs">isR6rs</a> : bool
  }
  type <a href="#type-compiled_unit">compiled_unit</a> = {
    <a href="#fld-compiled_unit.iface">iface</a> : lib_iface,
    <a href="#fld-compiled_unit.program">program</a> : ScmCore.program
  }
  type <a href="#type-builtin_lib">builtin_lib</a> = {
    <a href="#fld-builtin_lib.name">name</a> : lib_name,
    <a href="#fld-builtin_lib.version">version</a> : version option,
    <a href="#fld-builtin_lib.exports">exports</a> : ScmExpand.exported_binding list
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.dialect">dialect</a> : ScmDialect.config,
    <a href="#fld-options.libdirs">libDirs</a> : string list,
    <a href="#fld-options.sharedir">shareDir</a> : string option,
    <a href="#fld-options.version">version</a> : string,
    <a href="#fld-options.littleendian">littleEndian</a> : bool option,
    <a href="#fld-options.iswindows">isWindows</a> : bool option,
    <a href="#fld-options.builtinlibs">builtinLibs</a> : builtin_lib list,
    <a href="#fld-options.includebuiltindefaults">includeBuiltinDefaults</a> : bool,
    <a href="#fld-options.defaultenvwhennoimport">defaultEnvWhenNoImport</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : ScmDialect.config -&gt; options
  val <a href="#val-standardfeatures">standardFeatures</a> : options -&gt; string list
  val <a href="#val-parsefeaturereq">parseFeatureReq</a> : ScmSyntaxObj.stx -&gt; feature_req
  val <a href="#val-evalfeaturereq">evalFeatureReq</a> : options -&gt; (lib_name -&gt; bool) -&gt; feature_req -&gt; bool
  val <a href="#val-islibraryallowed">isLibraryAllowed</a> : ScmDialect.config * lib_name -&gt; bool
  val <a href="#val-findlibraryfile">findLibraryFile</a> : options * lib_name -&gt; string option
  val <a href="#val-libraryexists">libraryExists</a> : options * lib_name list * lib_name -&gt; bool
  val <a href="#val-parselibname">parseLibName</a> : ScmSyntaxObj.stx -&gt; lib_name
  val <a href="#val-parselibnameandversion">parseLibNameAndVersion</a> : bool * ScmSyntaxObj.stx -&gt; lib_name * version option
  val <a href="#val-parseversionref">parseVersionRef</a> : ScmSyntaxObj.stx -&gt; version_ref
  val <a href="#val-parseimportset">parseImportSet</a> : ScmDialect.config * ScmSyntaxObj.stx -&gt; import_set
  val <a href="#val-importsettarget">importSetTarget</a> : import_set -&gt; lib_name * version_ref * ScmSource.span
  val <a href="#val-applyimportset">applyImportSet</a> : import_set * ScmExpand.exported_binding list -&gt; (ScmExpand.exported_binding * int) list
  val <a href="#val-parsedefinelibrary">parseDefineLibrary</a> : options * string * ScmSyntaxObj.stx -&gt; library_def
  val <a href="#val-parser6rslibrary">parseR6rsLibrary</a> : options * string * ScmSyntaxObj.stx -&gt; library_def
  val <a href="#val-parsefilelibraries">parseFileLibraries</a> : options * string -&gt; library_def list
  val <a href="#val-parseprogram">parseProgram</a> : options * string * string -&gt; program_def
  val <a href="#val-toposort">topoSort</a> : library_def list * lib_name list -&gt; library_def list
  val <a href="#val-compilelibrarygraph">compileLibraryGraph</a> : options * library_def list * import_set list -&gt; compiled_unit list
  val <a href="#val-compileprogram">compileProgram</a> : options * string * string -&gt; {
    <a href="#fld-compileprogram.units">units</a> : compiled_unit list,
    <a href="#fld-compileprogram.mainprogram">mainProgram</a> : ScmCore.program,
    <a href="#fld-compileprogram.linkedprogram">linkedProgram</a> : ScmCore.program,
    <a href="#fld-compileprogram.exports">exports</a> : ScmExpand.exported_binding list
  }
  val <a href="#val-compilesource">compileSource</a> : options * string * string -&gt; ScmCore.program
  val <a href="#val-linkunits">linkUnits</a> : compiled_unit list * ScmCore.program -&gt; ScmCore.program
end
</pre>

## Exceptions and diagnostics

### <a name="exn-libraryerror"></a>`LibraryError`

```sml
exception LibraryError of ScmSource.span * string
```

Raised on malformed library syntax, missing or circular imports,
unsatisfied `cond-expand`, missing `include` files, or standard
segregation violations.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : ScmSource.span * string -> string
```

`formatError (sp, msg)` formats a library error as
`FILE:LINE:COL: library error: MSG`.

## Library names, versions, and keys

### <a name="type-lib_name"></a>`lib_name`

```sml
type lib_name = string list
```

Canonical library name components, e.g. `["scheme", "base"]` or
`["srfi", "1"]`.

### <a name="type-version"></a>`version`

```sml
type version = int list
```

Exact non-negative integer library version components, e.g. `[6]` or
`[1, 2, 0]`.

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

Sub-version constraint predicate (for R6RS version references, M18).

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

Library version constraint ([`VerAny`](#con-verany) for R7RS; full predicates for R6RS).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-verany"></a>`VerAny` |  |  |
| <a name="con-verexact"></a>`VerExact` | `int list` |  |
| <a name="con-versub"></a>`VerSub` | `sub_ver_ref list` |  |
| <a name="con-verand"></a>`VerAnd` | `version_ref list` |  |
| <a name="con-veror"></a>`VerOr` | `version_ref list` |  |
| <a name="con-vernot"></a>`VerNot` | `version_ref` |  |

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

### <a name="val-libnamecompare"></a>`libNameCompare`

```sml
val libNameCompare : lib_name * lib_name -> order
```

`libNameCompare (a, b)` defines a deterministic total order on library names.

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

### <a name="val-versionmatches"></a>`versionMatches`

```sml
val versionMatches : version option * version_ref -> bool
```

`versionMatches (verOpt, verRef)` returns `true` iff `verOpt` satisfies `verRef`.

## Unified library IR (\`M14\` &amp; \`M18\`)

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

Composable phased import set supporting R7RS (`only`, `except`, `prefix`,
`rename`) and R6RS (`library`, `(for ... (meta N))`).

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

### <a name="type-feature_req"></a>`feature_req`

```sml
datatype feature_req =
    FeatId of string
  | FeatLib of lib_name
  | FeatAnd of feature_req list
  | FeatOr of feature_req list
  | FeatNot of feature_req
  | FeatElse
```

R7RS `cond-expand` feature requirement AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-featid"></a>`FeatId` | `string` |  |
| <a name="con-featlib"></a>`FeatLib` | `lib_name` |  |
| <a name="con-featand"></a>`FeatAnd` | `feature_req list` |  |
| <a name="con-feator"></a>`FeatOr` | `feature_req list` |  |
| <a name="con-featnot"></a>`FeatNot` | `feature_req` |  |
| <a name="con-featelse"></a>`FeatElse` |  |  |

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

Parsed library definition IR shared by R7RS `(define-library ...)` and
R6RS `(library ...)`.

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

### <a name="type-program_def"></a>`program_def`

```sml
type program_def = {
  libraries : library_def list,
  imports : import_set list,
  body : ScmSyntaxObj.stx list,
  hasExplicitImports : bool,
  isR6rs : bool,
  sourceFile : string,
  span : ScmSource.span
}
```

Parsed top-level Scheme program IR (inline libraries, imports, and body forms).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-program_def.libraries"></a>`libraries` | `library_def list` |  |
| <a name="fld-program_def.imports"></a>`imports` | `import_set list` |  |
| <a name="fld-program_def.body"></a>`body` | `ScmSyntaxObj.stx list` |  |
| <a name="fld-program_def.hasexplicitimports"></a>`hasExplicitImports` | `bool` |  |
| <a name="fld-program_def.isr6rs"></a>`isR6rs` | `bool` |  |
| <a name="fld-program_def.sourcefile"></a>`sourceFile` | `string` |  |
| <a name="fld-program_def.span"></a>`span` | `ScmSource.span` |  |

### <a name="type-exported_global_info"></a>`exported_global_info`

```sml
type exported_global_info = {
  lib : ScmCore.lib_ref,
  slot : int,
  internalName : string,
  externalName : string
}
```

Exported global slot metadata for `ScmIface` (M24) and `ScmToMid`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exported_global_info.lib"></a>`lib` | `ScmCore.lib_ref` |  |
| <a name="fld-exported_global_info.slot"></a>`slot` | `int` |  |
| <a name="fld-exported_global_info.internalname"></a>`internalName` | `string` |  |
| <a name="fld-exported_global_info.externalname"></a>`externalName` | `string` |  |

### <a name="type-lib_iface"></a>`lib_iface`

```sml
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
```

Exported interface metadata for a compiled library unit (`M24` `ScmIface` ready).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lib_iface.name"></a>`name` | `lib_name` |  |
| <a name="fld-lib_iface.version"></a>`version` | `version option` |  |
| <a name="fld-lib_iface.std"></a>`std` | `ScmDialect.std` |  |
| <a name="fld-lib_iface.phasing"></a>`phasing` | `ScmDialect.phasing` |  |
| <a name="fld-lib_iface.deps"></a>`deps` | `(lib_name * version option) list` |  |
| <a name="fld-lib_iface.exports"></a>`exports` | `ScmExpand.exported_binding list` |  |
| <a name="fld-lib_iface.hiddenexports"></a>`hiddenExports` | `ScmExpand.exported_binding list` |  |
| <a name="fld-lib_iface.globals"></a>`globals` | `exported_global_info list` |  |
| <a name="fld-lib_iface.isr6rs"></a>`isR6rs` | `bool` |  |

### <a name="type-compiled_unit"></a>`compiled_unit`

```sml
type compiled_unit = {
  iface : lib_iface,
  program : ScmCore.program
}
```

Compiled library unit ready for linking or separate compilation (`M24`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiled_unit.iface"></a>`iface` | `lib_iface` |  |
| <a name="fld-compiled_unit.program"></a>`program` | `ScmCore.program` |  |

### <a name="type-builtin_lib"></a>`builtin_lib`

```sml
type builtin_lib = {
  name : lib_name,
  version : version option,
  exports : ScmExpand.exported_binding list
}
```

Built-in/pre-registered library descriptor (e.g. `(scheme base)` fallback
or runtime global providers from `ScmDriver`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-builtin_lib.name"></a>`name` | `lib_name` |  |
| <a name="fld-builtin_lib.version"></a>`version` | `version option` |  |
| <a name="fld-builtin_lib.exports"></a>`exports` | `ScmExpand.exported_binding list` |  |

### <a name="type-options"></a>`options`

```sml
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
```

Library loader, `cond-expand`, and linker configuration options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.dialect"></a>`dialect` | `ScmDialect.config` |  |
| <a name="fld-options.libdirs"></a>`libDirs` | `string list` |  |
| <a name="fld-options.sharedir"></a>`shareDir` | `string option` |  |
| <a name="fld-options.version"></a>`version` | `string` |  |
| <a name="fld-options.littleendian"></a>`littleEndian` | `bool option` |  |
| <a name="fld-options.iswindows"></a>`isWindows` | `bool option` |  |
| <a name="fld-options.builtinlibs"></a>`builtinLibs` | `builtin_lib list` |  |
| <a name="fld-options.includebuiltindefaults"></a>`includeBuiltinDefaults` | `bool` |  |
| <a name="fld-options.defaultenvwhennoimport"></a>`defaultEnvWhenNoImport` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : ScmDialect.config -> options
```

`defaultOptions cfg` constructs default library options for dialect `cfg`.

## Feature queries and path resolution

### <a name="val-standardfeatures"></a>`standardFeatures`

```sml
val standardFeatures : options -> string list
```

`standardFeatures opts` returns all `cond-expand` feature identifiers
advertised under `opts` (advertising `srfi-N` iff explicitly enabled).

### <a name="val-parsefeaturereq"></a>`parseFeatureReq`

```sml
val parseFeatureReq : ScmSyntaxObj.stx -> feature_req
```

`parseFeatureReq stx` parses an R7RS `cond-expand` feature requirement.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-evalfeaturereq"></a>`evalFeatureReq`

```sml
val evalFeatureReq : options -> (lib_name -> bool) -> feature_req -> bool
```

`evalFeatureReq opts hasLib req` evaluates `req` under `opts`, querying
`hasLib` for `(library ...)` requirements.

### <a name="val-islibraryallowed"></a>`isLibraryAllowed`

```sml
val isLibraryAllowed : ScmDialect.config * lib_name -> bool
```

`isLibraryAllowed (cfg, name)` returns `false` if standard segregation (`D10`)
or SRFI extension gating (`D12`) forbids importing `name` under `cfg`.

### <a name="val-findlibraryfile"></a>`findLibraryFile`

```sml
val findLibraryFile : options * lib_name -> string option
```

`findLibraryFile (opts, name)` searches `libDirs` and `shareDir` for the
`.sld` (or `.sls` in R6RS) file corresponding to `name`.

### <a name="val-libraryexists"></a>`libraryExists`

```sml
val libraryExists : options * lib_name list * lib_name -> bool
```

`libraryExists (opts, inlineNames, name)` returns `true` iff `name` is
allowed and available as an inline, built-in, or on-disk library.

## Parsing, dependency ordering, and compilation

### <a name="val-parselibname"></a>`parseLibName`

```sml
val parseLibName : ScmSyntaxObj.stx -> lib_name
```

`parseLibName stx` parses a library name `(id_or_nat ...)` without trailing version.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is not a valid library name.

### <a name="val-parselibnameandversion"></a>`parseLibNameAndVersion`

```sml
val parseLibNameAndVersion : bool * ScmSyntaxObj.stx -> lib_name * version option
```

`parseLibNameAndVersion (allowVer, stx)` parses `(name ... [(ver)])`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed or has a version when `allowVer = false`.

### <a name="val-parseversionref"></a>`parseVersionRef`

```sml
val parseVersionRef : ScmSyntaxObj.stx -> version_ref
```

`parseVersionRef stx` parses an R6RS `<version reference>`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed.

### <a name="val-parseimportset"></a>`parseImportSet`

```sml
val parseImportSet : ScmDialect.config * ScmSyntaxObj.stx -> import_set
```

`parseImportSet (cfg, stx)` parses an R7RS or R6RS `<import set>`.

**Raises** [`LibraryError`](#exn-libraryerror) if `stx` is malformed or uses R6RS-only forms in R7RS.

### <a name="val-importsettarget"></a>`importSetTarget`

```sml
val importSetTarget : import_set -> lib_name * version_ref * ScmSource.span
```

`importSetTarget imp` returns `(name, verRef, span)` of the underlying library.

### <a name="val-applyimportset"></a>`applyImportSet`

```sml
val applyImportSet : import_set * ScmExpand.exported_binding list -> (ScmExpand.exported_binding * int) list
```

`applyImportSet (imp, bindings)` transforms `bindings` according to `imp`
(`only`, `except`, `prefix`, `rename`, `for`), returning `(binding, phaseShift)` pairs.

**Raises** [`LibraryError`](#exn-libraryerror) on missing identifiers or colliding renames.

### <a name="val-parsedefinelibrary"></a>`parseDefineLibrary`

```sml
val parseDefineLibrary : options * string * ScmSyntaxObj.stx -> library_def
```

`parseDefineLibrary (opts, baseDir, stx)` parses an R7RS `(define-library ...)`
form, expanding `cond-expand`, `include`, `include-ci`, and
`include-library-declarations`.

**Raises** [`LibraryError`](#exn-libraryerror) on syntax, include, or `cond-expand` errors.

### <a name="val-parser6rslibrary"></a>`parseR6rsLibrary`

```sml
val parseR6rsLibrary : options * string * ScmSyntaxObj.stx -> library_def
```

`parseR6rsLibrary (opts, sourceFile, stx)` parses an R6RS
`(library (name ... [(ver)]) (export ...) (import ...) body ...)` form.

**Raises** [`LibraryError`](#exn-libraryerror) on malformed syntax or standard segregation violations.

### <a name="val-parsefilelibraries"></a>`parseFileLibraries`

```sml
val parseFileLibraries : options * string -> library_def list
```

`parseFileLibraries (opts, path)` reads a `.sld` file (allowing multiple
`(define-library ...)` forms) and parses all library definitions in it.

**Raises** [`LibraryError`](#exn-libraryerror) or [`ScmReader.ReadError`](../sig/SCM_READER.md#exn-readerror) on failure.

### <a name="val-parseprogram"></a>`parseProgram`

```sml
val parseProgram : options * string * string -> program_def
```

`parseProgram (opts, file, src)` parses a top-level Scheme program
(inline `(define-library ...)`s, `(import ...)`s, `cond-expand`/`include`/
`include-ci`, and body forms).

**Raises** [`LibraryError`](#exn-libraryerror) or [`ScmReader.ReadError`](../sig/SCM_READER.md#exn-readerror) on failure.

### <a name="val-toposort"></a>`topoSort`

```sml
val topoSort : library_def list * lib_name list -> library_def list
```

`topoSort (libs, rootDeps)` orders `libs` so every dependency precedes its
dependents.

**Raises** [`LibraryError`](#exn-libraryerror) on missing or circular library imports.

### <a name="val-compilelibrarygraph"></a>`compileLibraryGraph`

```sml
val compileLibraryGraph : options * library_def list * import_set list -> compiled_unit list
```

`compileLibraryGraph (opts, extraLibs, rootImports)` resolves and compiles
all transitive dependencies of `rootImports` in topological order.

**Raises** [`LibraryError`](#exn-libraryerror), [`ScmReader.ReadError`](../sig/SCM_READER.md#exn-readerror), or [`ScmExpand.ExpandError`](../sig/SCM_EXPAND.md#exn-expanderror).

### <a name="val-compileprogram"></a>`compileProgram`

```sml
val compileProgram : options * string * string -> {
  units : compiled_unit list,
  mainProgram : ScmCore.program,
  linkedProgram : ScmCore.program,
  exports : ScmExpand.exported_binding list
}
```

`compileProgram (opts, file, src)` compiles imported libraries and the
top-level program, returning units, main, and linked [`ScmCore.program`](../sig/SCM_CORE.md#type-program).

**Raises** [`LibraryError`](#exn-libraryerror), [`ScmReader.ReadError`](../sig/SCM_READER.md#exn-readerror), or [`ScmExpand.ExpandError`](../sig/SCM_EXPAND.md#exn-expanderror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compileprogram.units"></a>`units` | `compiled_unit list` |  |
| <a name="fld-compileprogram.mainprogram"></a>`mainProgram` | `ScmCore.program` |  |
| <a name="fld-compileprogram.linkedprogram"></a>`linkedProgram` | `ScmCore.program` |  |
| <a name="fld-compileprogram.exports"></a>`exports` | `ScmExpand.exported_binding list` |  |

### <a name="val-compilesource"></a>`compileSource`

```sml
val compileSource : options * string * string -> ScmCore.program
```

`compileSource (opts, file, src)` compiles `src` and returns the linked
[`ScmCore.program`](../sig/SCM_CORE.md#type-program).

**Raises** [`LibraryError`](#exn-libraryerror), [`ScmReader.ReadError`](../sig/SCM_READER.md#exn-readerror), or [`ScmExpand.ExpandError`](../sig/SCM_EXPAND.md#exn-expanderror).

### <a name="val-linkunits"></a>`linkUnits`

```sml
val linkUnits : compiled_unit list * ScmCore.program -> ScmCore.program
```

`linkUnits (units, mainProgram)` links compiled library units (in
topological order) with `mainProgram` into a single [`ScmCore.program`](../sig/SCM_CORE.md#type-program).

---

<sub>Generated by runedoc from lib/language/scheme/library/scm\_library\_sig.sml; do not edit.</sub>
