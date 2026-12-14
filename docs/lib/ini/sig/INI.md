# signature INI

[INI](../README.md) &rsaquo; INI &rsaquo; **INI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 51 of 51 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_sig.sml](../../../../lib/ini/ini_sig.sml) |

## Synopsis

```sml
signature INI
structure Ini :> INI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ini`](../str/Ini.md) |  | [lib/ini/ini.sml](../../../../lib/ini/ini.sml) |

High-level multi-dialect INI data model, parsing, dialect-aware lookups,
interpolation, typed getters, `lib/pretty` layout, `lib/json` bridge,
diff/merge, and atomic file persistence.

Preserves section order and multi-valued key order while supporting
dialect-specific case folding, `[section "subsection"]`, Freedesktop
localized keys `Key[locale]`, systemd empty-reset, Git typed values, and
Python `BasicInterpolation` / `ExtendedInterpolation`.

## Contents

[Parsing &amp; empty construction](#parsing--empty-construction) &middot;
[Section key helpers](#section-key-helpers) &middot;
[Dialect-aware inspection &amp; lookup](#dialect-aware-inspection--lookup) &middot;
[Typed value getters (dialect-aware)](#typed-value-getters-dialect-aware) &middot;
[Pure functional document updates, merge &amp; diff](#pure-functional-document-updates-merge--diff) &middot;
[Encoding, atomic file writing &amp; Pretty layout](#encoding-atomic-file-writing--pretty-layout) &middot;
[Bidirectional \`lib/json\` bridge](#bidirectional-libjson-bridge) &middot;
[Deterministic equality &amp; total ordering](#deterministic-equality--total-ordering)

## Interface

<pre>
signature INI =
sig
  datatype <a href="#type-section_key">section_key</a> =
      <a href="#con-root">Root</a>
    | <a href="#con-section">Section</a> of {<a href="#fld-section.name">name</a> : string, <a href="#fld-section.subsection">subsection</a> : string option}
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.key">key</a> : string,
    <a href="#fld-entry.arraykey">arrayKey</a> : IniStream.array_key option,
    <a href="#fld-entry.value">value</a> : string option,
    <a href="#fld-entry.rawvalue">rawValue</a> : string option
  }
  type <a href="#type-section">section</a> = {
    <a href="#fld-section.header">header</a> : section_key,
    <a href="#fld-section.entries">entries</a> : entry list
  }
  datatype <a href="#type-json_multi_policy">json_multi_policy</a> =
      <a href="#con-jsonlastvalue">JsonLastValue</a>
    | <a href="#con-jsonarrayonmulti">JsonArrayOnMulti</a>
    | <a href="#con-jsonalwaysarray">JsonAlwaysArray</a>
  datatype <a href="#type-role">role</a> =
      <a href="#con-sectionrole">SectionRole</a>
    | <a href="#con-subsectionrole">SubsectionRole</a>
    | <a href="#con-keyrole">KeyRole</a>
    | <a href="#con-delimiterrole">DelimiterRole</a>
    | <a href="#con-valuerole">ValueRole</a>
    | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-punctrole">PunctRole</a>
  datatype <a href="#type-diff_entry">diff_entry</a> =
      <a href="#con-addedsection">AddedSection</a> of section_key
    | <a href="#con-removedsection">RemovedSection</a> of section_key
    | <a href="#con-addedkey">AddedKey</a> of section_key * string * string list
    | <a href="#con-removedkey">RemovedKey</a> of section_key * string * string list
    | <a href="#con-changedkey">ChangedKey</a> of section_key * string * string list * string list
  type <a href="#type-document">document</a>
  val <a href="#val-empty">empty</a> : IniConfig.config -&gt; document
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewith">parseWith</a> : IniConfig.config -&gt; string -&gt; document
  val <a href="#val-parsebytes">parseBytes</a> : IniConfig.config -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-parsefile">parseFile</a> : IniConfig.config -&gt; string -&gt; document
  val <a href="#val-configof">configOf</a> : document -&gt; IniConfig.config
  val <a href="#val-sec">sec</a> : string -&gt; section_key
  val <a href="#val-subsec">subsec</a> : string * string -&gt; section_key
  val <a href="#val-sections">sections</a> : document -&gt; section_key list
  val <a href="#val-tolist">toList</a> : document -&gt; section list
  val <a href="#val-hassection">hasSection</a> : document * section_key -&gt; bool
  val <a href="#val-entries">entries</a> : document * section_key -&gt; entry list
  val <a href="#val-keys">keys</a> : document * section_key -&gt; string list
  val <a href="#val-haskey">hasKey</a> : document * section_key * string -&gt; bool
  val <a href="#val-get">get</a> : document * section_key * string -&gt; string option
  val <a href="#val-getraw">getRaw</a> : document * section_key * string -&gt; string option option
  val <a href="#val-getall">getAll</a> : document * section_key * string -&gt; string list
  val <a href="#val-getor">getOr</a> : document * section_key * string * string -&gt; string
  val <a href="#val-resolvewith">resolveWith</a> : IniInterp.options -&gt; document -&gt; document
  val <a href="#val-getbool">getBool</a> : document * section_key * string -&gt; bool option
  val <a href="#val-getint">getInt</a> : document * section_key * string -&gt; int option
  val <a href="#val-getintinf">getIntInf</a> : document * section_key * string -&gt; IntInf.int option
  val <a href="#val-getgitint">getGitInt</a> : document * section_key * string -&gt; IntInf.int option
  val <a href="#val-getreal">getReal</a> : document * section_key * string -&gt; real option
  val <a href="#val-getlist">getList</a> : char -&gt; document * section_key * string -&gt; string list option
  val <a href="#val-getlocalized">getLocalized</a> : document * section_key * string * string -&gt; string option
  val <a href="#val-set">set</a> : document * section_key * string * string -&gt; document
  val <a href="#val-setall">setAll</a> : document * section_key * string * string list -&gt; document
  val <a href="#val-add">add</a> : document * section_key * string * string -&gt; document
  val <a href="#val-remove">remove</a> : document * section_key * string -&gt; document
  val <a href="#val-removesection">removeSection</a> : document * section_key -&gt; document
  val <a href="#val-merge">merge</a> : document * document -&gt; document
  val <a href="#val-diff">diff</a> : document * document -&gt; diff_entry list
  val <a href="#val-tostring">toString</a> : document -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : IniConfig.emit_config -&gt; document -&gt; string
  val <a href="#val-tobytes">toBytes</a> : IniConfig.emit_config -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : IniConfig.emit_config -&gt; string -&gt; document -&gt; unit
  val <a href="#val-todoc">toDoc</a> : IniConfig.emit_config -&gt; document -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; document -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : IniConfig.emit_config -&gt; int -&gt; document -&gt; string
  val <a href="#val-tojson">toJson</a> : json_multi_policy -&gt; document -&gt; Json.value
  val <a href="#val-fromjson">fromJson</a> : IniConfig.config -&gt; Json.value -&gt; document
  val <a href="#val-equal">equal</a> : document * document -&gt; bool
  val <a href="#val-compare">compare</a> : document * document -&gt; order
end
</pre>

### <a name="type-section_key"></a>`section_key`

```sml
datatype section_key =
    Root
  | Section of {name : string, subsection : string option}
```

A logical section identifier ([`Root`](#con-root) for entries before the first `[section]`,
or [`Section`](#con-section) with optional Git-style `subsection`). Pure `eqtype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-root"></a>`Root` |  |  |
| <a name="con-section"></a>`Section` | `{name : string, subsection : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-section.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-section.subsection"></a>`subsection` | `string option` |  |

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  key : string,
  arrayKey : IniStream.array_key option,
  value : string option,
  rawValue : string option
}
```

A single key-value entry in an INI section. Pure `eqtype`.

Preserves original key spelling, optional PHP array key suffix, raw value,
and decoded value (`NONE` for valueless keys under `ValuelessAsNone`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.key"></a>`key` | `string` |  |
| <a name="fld-entry.arraykey"></a>`arrayKey` | `IniStream.array_key option` |  |
| <a name="fld-entry.value"></a>`value` | `string option` |  |
| <a name="fld-entry.rawvalue"></a>`rawValue` | `string option` |  |

### <a name="type-section"></a>`section`

```sml
type section = {
  header : section_key,
  entries : entry list
}
```

A section paired with its ordered entries. Pure `eqtype`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section.header"></a>`header` | `section_key` |  |
| <a name="fld-section.entries"></a>`entries` | `entry list` |  |

### <a name="type-json_multi_policy"></a>`json_multi_policy`

```sml
datatype json_multi_policy =
    JsonLastValue
  | JsonArrayOnMulti
  | JsonAlwaysArray
```

Policy mapping an INI document into [`Json.value`](../../json/sig/JSON.md#type-value).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-jsonlastvalue"></a>`JsonLastValue` |  | Map each key to its last string value (or `Json.Null` if valueless). |
| <a name="con-jsonarrayonmulti"></a>`JsonArrayOnMulti` |  | Emit a JSON string for single values and a JSON array for multi-values. |
| <a name="con-jsonalwaysarray"></a>`JsonAlwaysArray` |  | Always emit a JSON array of values for every key. |

### <a name="type-role"></a>`role`

```sml
datatype role =
    SectionRole
  | SubsectionRole
  | KeyRole
  | DelimiterRole
  | ValueRole
  | CommentRole
  | PunctRole
```

Semantic syntax roles for `lib/pretty`\-annotated INI rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sectionrole"></a>`SectionRole` |  |  |
| <a name="con-subsectionrole"></a>`SubsectionRole` |  |  |
| <a name="con-keyrole"></a>`KeyRole` |  |  |
| <a name="con-delimiterrole"></a>`DelimiterRole` |  |  |
| <a name="con-valuerole"></a>`ValueRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-punctrole"></a>`PunctRole` |  |  |

### <a name="type-diff_entry"></a>`diff_entry`

```sml
datatype diff_entry =
    AddedSection of section_key
  | RemovedSection of section_key
  | AddedKey of section_key * string * string list
  | RemovedKey of section_key * string * string list
  | ChangedKey of section_key * string * string list * string list
```

Structural differences produced by [`Ini.diff`](#val-diff). Pure `eqtype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-addedsection"></a>`AddedSection` | `section_key` |  |
| <a name="con-removedsection"></a>`RemovedSection` | `section_key` |  |
| <a name="con-addedkey"></a>`AddedKey` | `section_key * string * string list` |  |
| <a name="con-removedkey"></a>`RemovedKey` | `section_key * string * string list` |  |
| <a name="con-changedkey"></a>`ChangedKey` | `section_key * string * string list * string list` |  |

### <a name="type-document"></a>`document`

```sml
type document
```

A parsed INI document retaining its active [`IniConfig.config`](../sig/INI_CONFIG.md#type-config) semantics,
ordered sections, and ordered entries.

## Parsing &amp; empty construction

### <a name="val-empty"></a>`empty`

```sml
val empty : IniConfig.config -> document
```

`empty cfg` creates an empty INI document governed by `cfg`.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse s` parses a UTF-8 INI document from `s` under [`IniConfig.default`](../sig/INI_CONFIG.md#val-default).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on lexical, syntax, UTF-8, duplicate, or limit errors.

**Example** `Ini.get (Ini.parse "[db]\nhost = localhost\n", Ini.sec "db", "host") = SOME "localhost"`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : IniConfig.config -> string -> document
```

`parseWith cfg s` parses an INI document from `s` under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : IniConfig.config -> Word8Vector.vector -> document
```

`parseBytes cfg bytes` parses an INI document from encoded `bytes`
(auto-detecting UTF-8/UTF-16/UTF-32 BOM or using `cfg`'s encoding).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : IniConfig.config -> string -> document
```

`parseFile cfg path` reads and parses an INI document from `path`.

### <a name="val-configof"></a>`configOf`

```sml
val configOf : document -> IniConfig.config
```

`configOf d` returns the [`IniConfig.config`](../sig/INI_CONFIG.md#type-config) governing `d`.

## Section key helpers

### <a name="val-sec"></a>`sec`

```sml
val sec : string -> section_key
```

`sec name` constructs `Section {name = name, subsection = NONE}`.

### <a name="val-subsec"></a>`subsec`

```sml
val subsec : string * string -> section_key
```

`subsec (name, sub)` constructs `Section {name = name, subsection = SOME sub}`.

## Dialect-aware inspection &amp; lookup

### <a name="val-sections"></a>`sections`

```sml
val sections : document -> section_key list
```

`sections d` returns all section keys in document order.

### <a name="val-tolist"></a>`toList`

```sml
val toList : document -> section list
```

`toList d` returns every section and its ordered entries.

### <a name="val-hassection"></a>`hasSection`

```sml
val hasSection : document * section_key -> bool
```

`hasSection (d, s)` is `true` iff section `s` exists in `d` (honoring `d`'s case rules).

### <a name="val-entries"></a>`entries`

```sml
val entries : document * section_key -> entry list
```

`entries (d, s)` returns the ordered entries of section `s` (or `[]` if absent).

### <a name="val-keys"></a>`keys`

```sml
val keys : document * section_key -> string list
```

`keys (d, s)` returns the distinct key names in section `s` in first-seen order.

### <a name="val-haskey"></a>`hasKey`

```sml
val hasKey : document * section_key * string -> bool
```

`hasKey (d, s, k)` is `true` iff key `k` exists in section `s` (or `[DEFAULT]` if enabled).

### <a name="val-get"></a>`get`

```sml
val get : document * section_key * string -> string option
```

`get (d, s, k)` returns the effective string value of `(s, k)`, or `NONE`.

Uses the last occurrence for multi-valued keys, consults `[DEFAULT]` when
enabled, and applies [`IniInterp`](../str/IniInterp.md) when interpolation is enabled in `d`.

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on interpolation cycle/syntax/missing errors.

### <a name="val-getraw"></a>`getRaw`

```sml
val getRaw : document * section_key * string -> string option option
```

`getRaw (d, s, k)` returns the raw uninterpolated entry value (`SOME NONE`
for a valueless key, `SOME (SOME v)` for a valued key, `NONE` if absent).

### <a name="val-getall"></a>`getAll`

```sml
val getAll : document * section_key * string -> string list
```

`getAll (d, s, k)` returns every value bound to `(s, k)` in document order.

### <a name="val-getor"></a>`getOr`

```sml
val getOr : document * section_key * string * string -> string
```

`getOr (d, s, k, fallback)` returns `v` if `get (d, s, k) = SOME v`, else `fallback`.

### <a name="val-resolvewith"></a>`resolveWith`

```sml
val resolveWith : IniInterp.options -> document -> document
```

`resolveWith opts d` returns a new document with every entry interpolated
eagerly under `opts` (useful for freezing Python `Basic`/`Extended` configs).

## Typed value getters (dialect-aware)

### <a name="val-getbool"></a>`getBool`

```sml
val getBool : document * section_key * string -> bool option
```

`getBool (d, s, k)` parses a dialect-aware boolean at `(s, k)`.

In `Freedesktop` mode accepts strictly `"true"` / `"false"`. In other
dialects accepts case-insensitive `"true"`/`"yes"`/`"on"`/`"1"` and
`"false"`/`"no"`/`"off"`/`"0"` (plus PHP `"none"` and Git empty = `false`).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`TypeMismatch`) if present but not a valid boolean.

### <a name="val-getint"></a>`getInt`

```sml
val getInt : document * section_key * string -> int option
```

`getInt (d, s, k)` parses a signed decimal/hex/octal `int` at `(s, k)`.

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`TypeMismatch`) if present but unparseable or out of range.

### <a name="val-getintinf"></a>`getIntInf`

```sml
val getIntInf : document * section_key * string -> IntInf.int option
```

`getIntInf (d, s, k)` parses an arbitrary-precision signed [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-getgitint"></a>`getGitInt`

```sml
val getGitInt : document * section_key * string -> IntInf.int option
```

`getGitInt (d, s, k)` parses a Git integer with optional `k`/`m`/`g`
(1024^1 / 1024^2 / 1024^3) unit suffix as [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-getreal"></a>`getReal`

```sml
val getReal : document * section_key * string -> real option
```

`getReal (d, s, k)` parses an IEEE-754 floating-point number at `(s, k)`.

### <a name="val-getlist"></a>`getList`

```sml
val getList : char -> document * section_key * string -> string list option
```

`getList sep (d, s, k)` splits the value at `(s, k)` by separator `sep`
(honoring `\<sep>` escape in `Freedesktop` mode and trimming items).

### <a name="val-getlocalized"></a>`getLocalized`

```sml
val getLocalized : document * section_key * string * string -> string option
```

`getLocalized (d, s, k, locale)` looks up a localized Freedesktop key.

Follows Desktop Entry section 5 fallback order (`lang_COUNTRY@MOD` \-\>
`lang_COUNTRY` \-\> `lang@MOD` \-\> `lang` \-\> unlocalized `k`), stripping any
`.ENCODING` suffix.

## Pure functional document updates, merge &amp; diff

### <a name="val-set"></a>`set`

```sml
val set : document * section_key * string * string -> document
```

`set (d, s, k, v)` sets `(s, k)` to `SOME v` (replacing existing entries for `k`).

### <a name="val-setall"></a>`setAll`

```sml
val setAll : document * section_key * string * string list -> document
```

`setAll (d, s, k, vs)` replaces all entries for `(s, k)` with multi-values `vs`.

### <a name="val-add"></a>`add`

```sml
val add : document * section_key * string * string -> document
```

`add (d, s, k, v)` appends an entry `(k, SOME v)` to section `s`.

### <a name="val-remove"></a>`remove`

```sml
val remove : document * section_key * string -> document
```

`remove (d, s, k)` removes every entry for key `k` in section `s`.

### <a name="val-removesection"></a>`removeSection`

```sml
val removeSection : document * section_key -> document
```

`removeSection (d, s)` removes section `s` entirely.

### <a name="val-merge"></a>`merge`

```sml
val merge : document * document -> document
```

`merge (base, overlay)` merges `overlay` onto `base` (overlay sections and
keys override or append according to `base`'s config).

### <a name="val-diff"></a>`diff`

```sml
val diff : document * document -> diff_entry list
```

`diff (oldDoc, newDoc)` lists structural differences between two documents.

## Encoding, atomic file writing &amp; Pretty layout

### <a name="val-tostring"></a>`toString`

```sml
val toString : document -> string
```

`toString d` encodes `d` using `IniConfig.emitFor (IniConfig.dialectOf (configOf d))`.

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : IniConfig.emit_config -> document -> string
```

`toStringWith opts d` encodes `d` under explicit emission options `opts`.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : IniConfig.emit_config -> document -> Word8Vector.vector
```

`toBytes opts d` encodes `d` into bytes under `#encoding opts` (with optional BOM).

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : IniConfig.emit_config -> string -> document -> unit
```

`writeFile opts path d` atomically writes `d` to `path` via sibling temp
file, [`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : IniConfig.emit_config -> document -> role Pretty.doc
```

`toDoc opts d` constructs a syntax-annotated [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) for `d`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> document -> string
```

`pretty width d` renders `d` laid out at column width `width`.

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : IniConfig.emit_config -> int -> document -> string
```

`prettyWith opts width d` renders `d` under `opts` at width `width`.

## Bidirectional \`lib/json\` bridge

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : json_multi_policy -> document -> Json.value
```

`toJson policy d` converts `d` into a two-level [`Json.value`](../../json/sig/JSON.md#type-value) object.

Maps section names (using `"section.subsection"` for Git subsections and
`""` for root entries) to key-value objects under `policy`.

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : IniConfig.config -> Json.value -> document
```

`fromJson cfg j` constructs an [`Ini.document`](#type-document) governed by `cfg` from a
two-level [`Json.Object`](../../json/sig/JSON.md#con-object) (section -\> key -\> scalar or array of scalars).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`Serialization`) if `j` is not a valid INI shape.

## Deterministic equality &amp; total ordering

### <a name="val-equal"></a>`equal`

```sml
val equal : document * document -> bool
```

`equal (a, b)` tests semantic document equality honoring `a`'s case rules.

### <a name="val-compare"></a>`compare`

```sml
val compare : document * document -> order
```

`compare (a, b)` defines a deterministic total order over INI documents.

---

<sub>Generated by runedoc from lib/ini/ini\_sig.sml; do not edit.</sub>
