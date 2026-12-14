# signature TOML

[TOML](../README.md) &rsaquo; TOML &rsaquo; **TOML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_sig.sml](../../../../lib/toml/toml_sig.sml) |

## Synopsis

```sml
signature TOML
structure Toml :> TOML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Toml`](../str/Toml.md) |  | [lib/toml/toml.sml](../../../../lib/toml/toml.sml) |

High-level TOML 1.1.0 / 1.0.0 data values, parsing, encoding, `lib/pretty`
syntax-annotated layout, `lib/json` interoperability, and native `toml-test`
tagged-JSON codecs.

Tables preserve key insertion order, integers are arbitrary-precision
[`IntInf.int`](../../basis/sig/INTEGER.md#type-int), floats are IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint), and all four TOML temporal types
bridge directly to `lib/calendar` via [`TomlDateTime`](../str/TomlDateTime.md). Because [`value`](#type-value)
contains [`real`](../../basis/sig/REAL.md#val-fromint), deterministic total [`equal`](#val-equal) and [`compare`](#val-compare) functions are
provided explicitly.

## Contents

[Parsing](#parsing) &middot;
[Encoding, atomic file writing, and Pretty layout](#encoding-atomic-file-writing-and-pretty-layout) &middot;
[JSON (RFC 8259) and official toml-test tagged-JSON bridges](#json-rfc-8259-and-official-toml-test-tagged-json-bridges) &middot;
[Total equality, ordering, and typed accessors](#total-equality-ordering-and-typed-accessors)

## Interface

<pre>
signature TOML =
sig
  datatype <a href="#type-value">value</a> =
      <a href="#con-bool">Bool</a> of bool
    | <a href="#con-int">Int</a> of IntInf.int
    | <a href="#con-float">Float</a> of real
    | <a href="#con-string">String</a> of string
    | <a href="#con-offsetdatetime">OffsetDateTime</a> of TomlDateTime.offset_datetime
    | <a href="#con-localdatetime">LocalDateTime</a> of TomlDateTime.local_datetime
    | <a href="#con-localdate">LocalDate</a> of TomlDateTime.local_date
    | <a href="#con-localtime">LocalTime</a> of TomlDateTime.local_time
    | <a href="#con-array">Array</a> of value list
    | <a href="#con-table">Table</a> of (string * value) list
  type <a href="#type-table">table</a> = (string * value) list
  datatype <a href="#type-null_policy">null_policy</a> =
      <a href="#con-rejectnull">RejectNull</a>
    | <a href="#con-omitnullfields">OmitNullFields</a>
    | <a href="#con-nullasemptystring">NullAsEmptyString</a>
  datatype <a href="#type-role">role</a> =
      <a href="#con-tableheaderrole">TableHeaderRole</a>
    | <a href="#con-keyrole">KeyRole</a>
    | <a href="#con-stringrole">StringRole</a>
    | <a href="#con-numberrole">NumberRole</a>
    | <a href="#con-boolrole">BoolRole</a>
    | <a href="#con-datetimerole">DateTimeRole</a>
    | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-punctrole">PunctRole</a>
  val <a href="#val-parse">parse</a> : string -&gt; value
  val <a href="#val-parsewith">parseWith</a> : TomlConfig.config -&gt; string -&gt; value
  val <a href="#val-parsetable">parseTable</a> : TomlConfig.config -&gt; string -&gt; table
  val <a href="#val-parsebytes">parseBytes</a> : TomlConfig.config -&gt; Word8Vector.vector -&gt; value
  val <a href="#val-parsefile">parseFile</a> : TomlConfig.config -&gt; string -&gt; value
  val <a href="#val-encode">encode</a> : value -&gt; string
  val <a href="#val-encodewith">encodeWith</a> : TomlConfig.emit_config -&gt; value -&gt; string
  val <a href="#val-encodetable">encodeTable</a> : TomlConfig.emit_config -&gt; table -&gt; string
  val <a href="#val-writefile">writeFile</a> : TomlConfig.emit_config -&gt; string -&gt; value -&gt; unit
  val <a href="#val-todoc">toDoc</a> : TomlConfig.emit_config -&gt; value -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; value -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : TomlConfig.emit_config -&gt; int -&gt; value -&gt; string
  val <a href="#val-tojson">toJson</a> : value -&gt; Json.value
  val <a href="#val-tojsonstrict">toJsonStrict</a> : value -&gt; Json.value
  val <a href="#val-fromjson">fromJson</a> : null_policy -&gt; Json.value -&gt; value
  val <a href="#val-fromjsonstrict">fromJsonStrict</a> : Json.value -&gt; value
  val <a href="#val-totaggedjson">toTaggedJson</a> : value -&gt; Json.value
  val <a href="#val-fromtaggedjson">fromTaggedJson</a> : Json.value -&gt; value
  val <a href="#val-equal">equal</a> : value * value -&gt; bool
  val <a href="#val-equalsemantic">equalSemantic</a> : value * value -&gt; bool
  val <a href="#val-compare">compare</a> : value * value -&gt; order
  val <a href="#val-tobool">toBool</a> : value -&gt; bool option
  val <a href="#val-toint">toInt</a> : value -&gt; int option
  val <a href="#val-tointinf">toIntInf</a> : value -&gt; IntInf.int option
  val <a href="#val-toreal">toReal</a> : value -&gt; real option
  val <a href="#val-tostringval">toStringVal</a> : value -&gt; string option
  val <a href="#val-tooffsetdatetime">toOffsetDateTime</a> : value -&gt; TomlDateTime.offset_datetime option
  val <a href="#val-tolocaldatetime">toLocalDateTime</a> : value -&gt; TomlDateTime.local_datetime option
  val <a href="#val-tolocaldate">toLocalDate</a> : value -&gt; TomlDateTime.local_date option
  val <a href="#val-tolocaltime">toLocalTime</a> : value -&gt; TomlDateTime.local_time option
  val <a href="#val-toarray">toArray</a> : value -&gt; value list option
  val <a href="#val-totable">toTable</a> : value -&gt; table option
  val <a href="#val-getfield">getField</a> : string * value -&gt; value option
  val <a href="#val-getindex">getIndex</a> : int * value -&gt; value option
  val <a href="#val-getin">getIn</a> : string list * value -&gt; value option
  val <a href="#val-keys">keys</a> : value -&gt; string list
end
</pre>

### <a name="type-value"></a>`value`

```sml
datatype value =
    Bool of bool
  | Int of IntInf.int
  | Float of real
  | String of string
  | OffsetDateTime of TomlDateTime.offset_datetime
  | LocalDateTime of TomlDateTime.local_datetime
  | LocalDate of TomlDateTime.local_date
  | LocalTime of TomlDateTime.local_time
  | Array of value list
  | Table of (string * value) list
```

A resolved TOML data value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bool"></a>`Bool` | `bool` |  |
| <a name="con-int"></a>`Int` | `IntInf.int` |  |
| <a name="con-float"></a>`Float` | `real` |  |
| <a name="con-string"></a>`String` | `string` |  |
| <a name="con-offsetdatetime"></a>`OffsetDateTime` | `TomlDateTime.offset_datetime` |  |
| <a name="con-localdatetime"></a>`LocalDateTime` | `TomlDateTime.local_datetime` |  |
| <a name="con-localdate"></a>`LocalDate` | `TomlDateTime.local_date` |  |
| <a name="con-localtime"></a>`LocalTime` | `TomlDateTime.local_time` |  |
| <a name="con-array"></a>`Array` | `value list` |  |
| <a name="con-table"></a>`Table` | `(string * value) list` |  |

### <a name="type-table"></a>`table`

```sml
type table = (string * value) list
```

Alias for a TOML table's ordered key-value entries.

### <a name="type-null_policy"></a>`null_policy`

```sml
datatype null_policy =
    RejectNull
  | OmitNullFields
  | NullAsEmptyString
```

Policy governing [`Json.Null`](../../json/sig/JSON.md#con-null) when converting from `lib/json` to TOML.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rejectnull"></a>`RejectNull` |  | Raise [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Serialization`) on any `Json.Null`. |
| <a name="con-omitnullfields"></a>`OmitNullFields` |  | Omit object fields whose value is `Json.Null`; reject null array items. |
| <a name="con-nullasemptystring"></a>`NullAsEmptyString` |  | Convert `Json.Null` to `Toml.String ""`. |

### <a name="type-role"></a>`role`

```sml
datatype role =
    TableHeaderRole
  | KeyRole
  | StringRole
  | NumberRole
  | BoolRole
  | DateTimeRole
  | CommentRole
  | PunctRole
```

Semantic syntax roles for `lib/pretty`\-annotated TOML rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tableheaderrole"></a>`TableHeaderRole` |  |  |
| <a name="con-keyrole"></a>`KeyRole` |  |  |
| <a name="con-stringrole"></a>`StringRole` |  |  |
| <a name="con-numberrole"></a>`NumberRole` |  |  |
| <a name="con-boolrole"></a>`BoolRole` |  |  |
| <a name="con-datetimerole"></a>`DateTimeRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-punctrole"></a>`PunctRole` |  |  |

## Parsing

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> value
```

`parse s` parses a TOML 1.1.0 document from `s` under [`TomlConfig.default`](../sig/TOML_CONFIG.md#val-default),
returning the root [`Table`](#con-table) value.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) on syntax, UTF-8, provenance, date-time, or
limit errors.

**Example** `Toml.equal (Toml.parse "port = 8080\n", Toml.Table [("port", Toml.Int (IntInf.fromInt 8080))])`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : TomlConfig.config -> string -> value
```

`parseWith cfg s` parses a TOML document from `s` under `cfg`.

### <a name="val-parsetable"></a>`parseTable`

```sml
val parseTable : TomlConfig.config -> string -> table
```

`parseTable cfg s` parses a TOML document under `cfg` and returns its root
table entries directly.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : TomlConfig.config -> Word8Vector.vector -> value
```

`parseBytes cfg bytes` parses a TOML document from UTF-8 `bytes`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : TomlConfig.config -> string -> value
```

`parseFile cfg path` reads and parses a TOML document from `path`.

## Encoding, atomic file writing, and Pretty layout

### <a name="val-encode"></a>`encode`

```sml
val encode : value -> string
```

`encode v` encodes a root [`Table`](#con-table) value `v` as a UTF-8 TOML 1.1.0 string
using [`TomlConfig.defaultEmit`](../sig/TOML_CONFIG.md#val-defaultemit).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Serialization`) if `v` is not a [`Table`](#con-table) or
contains ill-formed UTF-8 strings or duplicate keys.

**Example** `Toml.equal (Toml.parse (Toml.encode (Toml.Table [("a", Toml.Bool true)])), Toml.Table [("a", Toml.Bool true)])`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : TomlConfig.emit_config -> value -> string
```

`encodeWith opts v` encodes `v` under explicit emission options `opts`.

### <a name="val-encodetable"></a>`encodeTable`

```sml
val encodeTable : TomlConfig.emit_config -> table -> string
```

`encodeTable opts tbl` encodes top-level table entries `tbl` under `opts`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : TomlConfig.emit_config -> string -> value -> unit
```

`writeFile opts path v` atomically writes `v` to `path` via sibling temp
file, [`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : TomlConfig.emit_config -> value -> role Pretty.doc
```

`toDoc opts v` builds a syntax-annotated [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) for `v`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> value -> string
```

`pretty width v` renders `v` laid out cleanly at column width `width`.

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : TomlConfig.emit_config -> int -> value -> string
```

`prettyWith opts width v` renders `v` under `opts` at column width `width`.

## JSON (RFC 8259) and official toml-test tagged-JSON bridges

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : value -> Json.value
```

`toJson v` converts `v` into a plain [`Json.value`](../../json/sig/JSON.md#type-value) (ISO-formatting temporal
values as strings and mapping non-finite floats to [`Json.Null`](../../json/sig/JSON.md#con-null)).

### <a name="val-tojsonstrict"></a>`toJsonStrict`

```sml
val toJsonStrict : value -> Json.value
```

`toJsonStrict v` converts `v` into a [`Json.value`](../../json/sig/JSON.md#type-value), raising
[`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Serialization`) on non-finite floats or temporal
values that have no native JSON type.

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : null_policy -> Json.value -> value
```

`fromJson policy j` converts a [`Json.value`](../../json/sig/JSON.md#type-value) into a [`Toml.value`](#type-value) under
`policy` (preserving integer vs. float distinction from [`Json.Number`](../../json/sig/JSON.md#con-number)).

### <a name="val-fromjsonstrict"></a>`fromJsonStrict`

```sml
val fromJsonStrict : Json.value -> value
```

`fromJsonStrict j` converts a root [`Json.Object`](../../json/sig/JSON.md#con-object) with no [`Json.Null`](../../json/sig/JSON.md#con-null)
descendants into a [`Toml.value`](#type-value).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Serialization`) if `j` is not a [`Json.Object`](../../json/sig/JSON.md#con-object)
or contains any [`Json.Null`](../../json/sig/JSON.md#con-null).

### <a name="val-totaggedjson"></a>`toTaggedJson`

```sml
val toTaggedJson : value -> Json.value
```

`toTaggedJson v` converts `v` into the official `toml-test` v2 tagged JSON
representation (`{"type": "...", "value": "..."}` leaves).

### <a name="val-fromtaggedjson"></a>`fromTaggedJson`

```sml
val fromTaggedJson : Json.value -> value
```

`fromTaggedJson j` decodes an official `toml-test` v2 tagged JSON document
into a [`Toml.value`](#type-value).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Syntax` or `DateTimeError`) on invalid
tagged-JSON structure or values.

## Total equality, ordering, and typed accessors

### <a name="val-equal"></a>`equal`

```sml
val equal : value * value -> bool
```

`equal (a, b)` tests deterministic structural TOML value equality.

Treats `NaN = NaN`, distinguishes [`Int`](#con-int) from [`Float`](#con-float), compares temporal
kinds and offset styles strictly, and ignores table key order.

### <a name="val-equalsemantic"></a>`equalSemantic`

```sml
val equalSemantic : value * value -> bool
```

`equalSemantic (a, b)` tests `toml-test` semantic value equivalence.

Compares [`OffsetDateTime`](#con-offsetdatetime) by UTC instant, treats `NaN = NaN` and
`-0.0 = +0.0`, and ignores table key order.

### <a name="val-compare"></a>`compare`

```sml
val compare : value * value -> order
```

`compare (a, b)` defines a strict total order over all TOML values.

### <a name="val-tobool"></a>`toBool`

```sml
val toBool : value -> bool option
```

`toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`.

### <a name="val-toint"></a>`toInt`

```sml
val toInt : value -> int option
```

`toInt v` returns `SOME n` if `v` is `Int i` fitting in `int`, or `NONE`.

### <a name="val-tointinf"></a>`toIntInf`

```sml
val toIntInf : value -> IntInf.int option
```

`toIntInf v` returns `SOME i` if `v` is `Int i`, or `NONE`.

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : value -> real option
```

`toReal v` returns `SOME x` if `v` is `Float x`, or `NONE`.

### <a name="val-tostringval"></a>`toStringVal`

```sml
val toStringVal : value -> string option
```

`toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`.

### <a name="val-tooffsetdatetime"></a>`toOffsetDateTime`

```sml
val toOffsetDateTime : value -> TomlDateTime.offset_datetime option
```

`toOffsetDateTime v` returns `SOME dt` if `v` is `OffsetDateTime dt`, or `NONE`.

### <a name="val-tolocaldatetime"></a>`toLocalDateTime`

```sml
val toLocalDateTime : value -> TomlDateTime.local_datetime option
```

`toLocalDateTime v` returns `SOME dt` if `v` is `LocalDateTime dt`, or `NONE`.

### <a name="val-tolocaldate"></a>`toLocalDate`

```sml
val toLocalDate : value -> TomlDateTime.local_date option
```

`toLocalDate v` returns `SOME d` if `v` is `LocalDate d`, or `NONE`.

### <a name="val-tolocaltime"></a>`toLocalTime`

```sml
val toLocalTime : value -> TomlDateTime.local_time option
```

`toLocalTime v` returns `SOME t` if `v` is `LocalTime t`, or `NONE`.

### <a name="val-toarray"></a>`toArray`

```sml
val toArray : value -> value list option
```

`toArray v` returns `SOME xs` if `v` is `Array xs`, or `NONE`.

### <a name="val-totable"></a>`toTable`

```sml
val toTable : value -> table option
```

`toTable v` returns `SOME kvs` if `v` is `Table kvs`, or `NONE`.

### <a name="val-getfield"></a>`getField`

```sml
val getField : string * value -> value option
```

`getField (k, v)` looks up key `k` in table `v`, or `NONE`.

### <a name="val-getindex"></a>`getIndex`

```sml
val getIndex : int * value -> value option
```

`getIndex (i, v)` returns element `i` (0-based) of array `v`, or `NONE`.

### <a name="val-getin"></a>`getIn`

```sml
val getIn : string list * value -> value option
```

`getIn (ks, v)` walks nested table keys `ks` inside `v`.

### <a name="val-keys"></a>`keys`

```sml
val keys : value -> string list
```

`keys v` returns the key names in insertion order if `v` is a [`Table`](#con-table), or `[]`.

---

<sub>Generated by runedoc from lib/toml/toml\_sig.sml; do not edit.</sub>
