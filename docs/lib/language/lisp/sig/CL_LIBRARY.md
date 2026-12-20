# signature CL_LIBRARY

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_LIBRARY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/library/cl\_library\_sig.sml](../../../../../lib/language/lisp/library/cl_library_sig.sml) |

## Synopsis

```sml
signature CL_LIBRARY
structure ClLibrary :> CL_LIBRARY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClLibrary`](../str/ClLibrary.md) | ANSI Common Lisp standard library manifest loader and opt-in extension registry ([`CL_LIBRARY`](CL_LIBRARY.md)). | [lib/language/lisp/library/cl\_library.sml](../../../../../lib/language/lisp/library/cl_library.sml) |

ANSI Common Lisp standard library manifest loader and opt-in extension
registry for rlisp (docs/plans/language/lisp.md, D2, D11, D14, M9).

Manages the ordered `share/rlisp/ansi/manifest` and opt-in `share/rlisp/ext/`
modules, tracks active `--ext=` flags (`mop`, `gray-streams`, `pln`,
`extensible-sequences`, `os`, or umbrella `--extensions=modern`), computes
strict ANSI `*features*`, and resolves standard/extension units cleanly.

## Contents

[Exceptions, dialects, and extension flags](#exceptions-dialects-and-extension-flags) &middot;
[Dialect and extension helpers](#dialect-and-extension-helpers) &middot;
[Manifest loading and module resolution](#manifest-loading-and-module-resolution)

## Interface

<pre>
signature CL_LIBRARY =
sig
  exception <a href="#exn-libraryerror">LibraryError</a> of string
  datatype <a href="#type-dialect">dialect</a> =
      <a href="#con-ansi">Ansi</a>
  datatype <a href="#type-ext">ext</a> =
      <a href="#con-extmop">ExtMop</a>
    | <a href="#con-extgraystreams">ExtGrayStreams</a>
    | <a href="#con-extpln">ExtPln</a>
    | <a href="#con-extextensiblesequences">ExtExtensibleSequences</a>
    | <a href="#con-extos">ExtOs</a>
  type <a href="#type-ext_flags">ext_flags</a> = {
    <a href="#fld-ext_flags.mop">mop</a> : bool,
    <a href="#fld-ext_flags.graystreams">grayStreams</a> : bool,
    <a href="#fld-ext_flags.pln">pln</a> : bool,
    <a href="#fld-ext_flags.extensiblesequences">extensibleSequences</a> : bool,
    <a href="#fld-ext_flags.os">os</a> : bool
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.dialect">dialect</a> : dialect,
    <a href="#fld-config.exts">exts</a> : ext_flags
  }
  type <a href="#type-unit_desc">unit_desc</a> = {
    <a href="#fld-unit_desc.id">id</a> : string,
    <a href="#fld-unit_desc.relpath">relPath</a> : string,
    <a href="#fld-unit_desc.abspath">absPath</a> : string,
    <a href="#fld-unit_desc.ext">ext</a> : ext option
  }
  val <a href="#val-defaultexts">defaultExts</a> : ext_flags
  val <a href="#val-modernexts">modernExts</a> : ext_flags
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-allexts">allExts</a> : ext list
  val <a href="#val-parsedialect">parseDialect</a> : string -&gt; dialect option
  val <a href="#val-dialectname">dialectName</a> : dialect -&gt; string
  val <a href="#val-parseext">parseExt</a> : string -&gt; ext option
  val <a href="#val-extname">extName</a> : ext -&gt; string
  val <a href="#val-extrelpath">extRelPath</a> : ext -&gt; string
  val <a href="#val-hasext">hasExt</a> : ext_flags * ext -&gt; bool
  val <a href="#val-enableext">enableExt</a> : ext_flags * ext -&gt; ext_flags
  val <a href="#val-canonicalextstring">canonicalExtString</a> : ext_flags -&gt; string
  val <a href="#val-featuresfor">featuresFor</a> : config -&gt; string list
  val <a href="#val-applydialecttopkgregistry">applyDialectToPkgRegistry</a> : ClPackage.registry * config -&gt; unit
  val <a href="#val-parsemanifestlines">parseManifestLines</a> : string -&gt; string list
  val <a href="#val-loadunits">loadUnits</a> : {<a href="#fld-loadunits.sharedir">shareDir</a> : string, <a href="#fld-loadunits.config">config</a> : config} -&gt; unit_desc list
  val <a href="#val-findmodule">findModule</a> : {<a href="#fld-findmodule.sharedir">shareDir</a> : string, <a href="#fld-findmodule.config">config</a> : config, <a href="#fld-findmodule.name">name</a> : string} -&gt; unit_desc option
end
</pre>

## Exceptions, dialects, and extension flags

### <a name="exn-libraryerror"></a>`LibraryError`

```sml
exception LibraryError of string
```

Raised when a standard library manifest or module cannot be found or read.

### <a name="type-dialect"></a>`dialect`

```sml
datatype dialect =
    Ansi
```

Supported Common Lisp language dialect (`--language=ansi`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ansi"></a>`Ansi` |  |  |

### <a name="type-ext"></a>`ext`

```sml
datatype ext =
    ExtMop
  | ExtGrayStreams
  | ExtPln
  | ExtExtensibleSequences
  | ExtOs
```

Opt-in modern Common Lisp extensions (`--ext=...`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extmop"></a>`ExtMop` |  |  |
| <a name="con-extgraystreams"></a>`ExtGrayStreams` |  |  |
| <a name="con-extpln"></a>`ExtPln` |  |  |
| <a name="con-extextensiblesequences"></a>`ExtExtensibleSequences` |  |  |
| <a name="con-extos"></a>`ExtOs` |  |  |

### <a name="type-ext_flags"></a>`ext_flags`

```sml
type ext_flags = {
  mop : bool,
  grayStreams : bool,
  pln : bool,
  extensibleSequences : bool,
  os : bool
}
```

Active boolean flags for the five opt-in modern extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_flags.mop"></a>`mop` | `bool` |  |
| <a name="fld-ext_flags.graystreams"></a>`grayStreams` | `bool` |  |
| <a name="fld-ext_flags.pln"></a>`pln` | `bool` |  |
| <a name="fld-ext_flags.extensiblesequences"></a>`extensibleSequences` | `bool` |  |
| <a name="fld-ext_flags.os"></a>`os` | `bool` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  dialect : dialect,
  exts : ext_flags
}
```

Dialect and extension configuration governing compilation and `*features*`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.dialect"></a>`dialect` | `dialect` |  |
| <a name="fld-config.exts"></a>`exts` | `ext_flags` |  |

### <a name="type-unit_desc"></a>`unit_desc`

```sml
type unit_desc = {
  id : string,
  relPath : string,
  absPath : string,
  ext : ext option
}
```

Descriptor of a single standard library or extension `.lisp` unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unit_desc.id"></a>`id` | `string` |  |
| <a name="fld-unit_desc.relpath"></a>`relPath` | `string` |  |
| <a name="fld-unit_desc.abspath"></a>`absPath` | `string` |  |
| <a name="fld-unit_desc.ext"></a>`ext` | `ext option` |  |

### <a name="val-defaultexts"></a>`defaultExts`

```sml
val defaultExts : ext_flags
```

Strict ANSI extension flags with all five modern extensions disabled.

### <a name="val-modernexts"></a>`modernExts`

```sml
val modernExts : ext_flags
```

Modern extension umbrella (`--extensions=modern`) enabling all five extensions.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default strict ANSI configuration ([`Ansi`](#con-ansi), [`defaultExts`](#val-defaultexts)).

### <a name="val-allexts"></a>`allExts`

```sml
val allExts : ext list
```

All five opt-in extensions in canonical order.

## Dialect and extension helpers

### <a name="val-parsedialect"></a>`parseDialect`

```sml
val parseDialect : string -> dialect option
```

`parseDialect name` parses a `--language=` dialect name, returning `NONE` if unknown.

### <a name="val-dialectname"></a>`dialectName`

```sml
val dialectName : dialect -> string
```

`dialectName d` returns the canonical CLI name of `d` (`"ansi"`).

### <a name="val-parseext"></a>`parseExt`

```sml
val parseExt : string -> ext option
```

`parseExt name` parses an `--ext=` token, returning `NONE` if unknown.

### <a name="val-extname"></a>`extName`

```sml
val extName : ext -> string
```

`extName e` returns the canonical CLI flag name of `e`.

### <a name="val-extrelpath"></a>`extRelPath`

```sml
val extRelPath : ext -> string
```

`extRelPath e` returns the relative path under `share/rlisp` for `e`.

### <a name="val-hasext"></a>`hasExt`

```sml
val hasExt : ext_flags * ext -> bool
```

`hasExt (flags, e)` returns `true` iff extension `e` is enabled in `flags`.

### <a name="val-enableext"></a>`enableExt`

```sml
val enableExt : ext_flags * ext -> ext_flags
```

`enableExt (flags, e)` returns `flags` with extension `e` enabled.

### <a name="val-canonicalextstring"></a>`canonicalExtString`

```sml
val canonicalExtString : ext_flags -> string
```

`canonicalExtString flags` formats enabled extensions as a sorted CSV or `"none"`.

### <a name="val-featuresfor"></a>`featuresFor`

```sml
val featuresFor : config -> string list
```

`featuresFor cfg` returns the `*features*` keyword names active under `cfg`.

### <a name="val-applydialecttopkgregistry"></a>`applyDialectToPkgRegistry`

```sml
val applyDialectToPkgRegistry : ClPackage.registry * config -> unit
```

`applyDialectToPkgRegistry (reg, cfg)` configures package-local nicknames on `reg`.

## Manifest loading and module resolution

### <a name="val-parsemanifestlines"></a>`parseManifestLines`

```sml
val parseManifestLines : string -> string list
```

`parseManifestLines text` extracts ordered relative module paths from manifest `text`.

### <a name="val-loadunits"></a>`loadUnits`

```sml
val loadUnits : {shareDir : string, config : config} -> unit_desc list
```

`loadUnits spec` loads the ordered ANSI and enabled extension units under `shareDir`.

**Raises** [`LibraryError`](#exn-libraryerror) if `manifest` or a listed module is missing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadunits.sharedir"></a>`shareDir` | `string` |  |
| <a name="fld-loadunits.config"></a>`config` | `config` |  |

### <a name="val-findmodule"></a>`findModule`

```sml
val findModule : {shareDir : string, config : config, name : string} -> unit_desc option
```

`findModule spec` locates a standard or enabled extension module named `name`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findmodule.sharedir"></a>`shareDir` | `string` |  |
| <a name="fld-findmodule.config"></a>`config` | `config` |  |
| <a name="fld-findmodule.name"></a>`name` | `string` |  |

---

<sub>Generated by runedoc from lib/language/lisp/library/cl\_library\_sig.sml; do not edit.</sub>
