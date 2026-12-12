# signature YAML

[YAML](../README.md) &rsaquo; YAML &rsaquo; **YAML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_sig.sml](../../../../lib/yaml/yaml_sig.sml) |

## Synopsis

```sml
signature YAML
structure Yaml :> YAML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Yaml`](../str/Yaml.md) |  | [lib/yaml/yaml.sml](../../../../lib/yaml/yaml.sml) |

High-level YAML 1.2.2 / 1.1 data values, parsing, encoding, `lib/pretty`
syntax-annotated layout, and strict RFC 8259 `lib/json` interoperability.

Mapping keys may be arbitrary YAML values (preserving source order), integers
are arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int), binary blobs use [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector),
and YAML 1.1 timestamps bridge cleanly to `lib/calendar`. Because [`value`](#type-value)
contains IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint), total deterministic [`equal`](#val-equal) and [`compare`](#val-compare) functions
are provided explicitly.

## Contents

[Parsing](#parsing) &middot;
[Encoding, atomic file writing, and Pretty layout](#encoding-atomic-file-writing-and-pretty-layout) &middot;
[JSON (RFC 8259) interoperability over lib/json](#json-rfc-8259-interoperability-over-libjson) &middot;
[Total equality, ordering, and typed accessors](#total-equality-ordering-and-typed-accessors)

## Interface

<pre>
signature YAML =
sig
  datatype <a href="#type-timestamp">timestamp</a> =
      <a href="#con-date">Date</a> of CivilDate.t
    | <a href="#con-plaindatetime">PlainDateTime</a> of DateTime.plain
    | <a href="#con-zoneddatetime">ZonedDateTime</a> of {<a href="#fld-zoneddatetime.instant">instant</a> : DateTime.instant, <a href="#fld-zoneddatetime.offsetsec">offsetSec</a> : int}
  datatype <a href="#type-value">value</a> =
      <a href="#con-null">Null</a>
    | <a href="#con-bool">Bool</a> of bool
    | <a href="#con-int">Int</a> of IntInf.int
    | <a href="#con-float">Float</a> of real
    | <a href="#con-string">String</a> of string
    | <a href="#con-bytes">Bytes</a> of Word8Vector.vector
    | <a href="#con-timestamp">Timestamp</a> of timestamp
    | <a href="#con-seq">Seq</a> of value list
    | <a href="#con-map">Map</a> of (value * value) list
  datatype <a href="#type-role">role</a> =
      <a href="#con-keyrole">KeyRole</a>
    | <a href="#con-stringrole">StringRole</a>
    | <a href="#con-numberrole">NumberRole</a>
    | <a href="#con-boolrole">BoolRole</a>
    | <a href="#con-nullrole">NullRole</a>
    | <a href="#con-tagrole">TagRole</a>
    | <a href="#con-anchorrole">AnchorRole</a>
    | <a href="#con-aliasrole">AliasRole</a>
    | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-punctrole">PunctRole</a>
    | <a href="#con-directiverole">DirectiveRole</a>
  val <a href="#val-parse">parse</a> : string -&gt; value
  val <a href="#val-parsewith">parseWith</a> : YamlConfig.config -&gt; string -&gt; value
  val <a href="#val-parseall">parseAll</a> : string -&gt; value list
  val <a href="#val-parseallwith">parseAllWith</a> : YamlConfig.config -&gt; string -&gt; value list
  val <a href="#val-parsebytes">parseBytes</a> : YamlConfig.config -&gt; Word8Vector.vector -&gt; value
  val <a href="#val-parseallbytes">parseAllBytes</a> : YamlConfig.config -&gt; Word8Vector.vector -&gt; value list
  val <a href="#val-parsefile">parseFile</a> : YamlConfig.config -&gt; string -&gt; value
  val <a href="#val-parseallfile">parseAllFile</a> : YamlConfig.config -&gt; string -&gt; value list
  val <a href="#val-fromnode">fromNode</a> : YamlConfig.config -&gt; YamlNode.document -&gt; value
  val <a href="#val-tonode">toNode</a> : value -&gt; YamlNode.node
  val <a href="#val-encode">encode</a> : value -&gt; string
  val <a href="#val-encodewith">encodeWith</a> : YamlConfig.emit_config -&gt; value -&gt; string
  val <a href="#val-encodeall">encodeAll</a> : value list -&gt; string
  val <a href="#val-encodeallwith">encodeAllWith</a> : YamlConfig.emit_config -&gt; value list -&gt; string
  val <a href="#val-writefile">writeFile</a> : YamlConfig.emit_config -&gt; string -&gt; value -&gt; unit
  val <a href="#val-writeallfile">writeAllFile</a> : YamlConfig.emit_config -&gt; string -&gt; value list -&gt; unit
  val <a href="#val-todoc">toDoc</a> : YamlConfig.emit_config -&gt; value -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; value -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : YamlConfig.emit_config -&gt; int -&gt; value -&gt; string
  val <a href="#val-fromjson">fromJson</a> : Json.value -&gt; value
  val <a href="#val-tojson">toJson</a> : value -&gt; Json.value
  val <a href="#val-tojsonstrict">toJsonStrict</a> : value -&gt; Json.value
  val <a href="#val-equal">equal</a> : value * value -&gt; bool
  val <a href="#val-compare">compare</a> : value * value -&gt; order
  val <a href="#val-isnull">isNull</a> : value -&gt; bool
  val <a href="#val-tobool">toBool</a> : value -&gt; bool option
  val <a href="#val-toint">toInt</a> : value -&gt; int option
  val <a href="#val-tointinf">toIntInf</a> : value -&gt; IntInf.int option
  val <a href="#val-toreal">toReal</a> : value -&gt; real option
  val <a href="#val-tostringval">toStringVal</a> : value -&gt; string option
  val <a href="#val-tobytes">toBytes</a> : value -&gt; Word8Vector.vector option
  val <a href="#val-totimestamp">toTimestamp</a> : value -&gt; timestamp option
  val <a href="#val-toseq">toSeq</a> : value -&gt; value list option
  val <a href="#val-tomap">toMap</a> : value -&gt; (value * value) list option
  val <a href="#val-getfield">getField</a> : string * value -&gt; value option
  val <a href="#val-getkey">getKey</a> : value * value -&gt; value option
  val <a href="#val-getindex">getIndex</a> : int * value -&gt; value option
  val <a href="#val-getin">getIn</a> : string list * value -&gt; value option
  val <a href="#val-keys">keys</a> : value -&gt; value list
end
</pre>

### <a name="type-timestamp"></a>`timestamp`

```sml
datatype timestamp =
    Date of CivilDate.t
  | PlainDateTime of DateTime.plain
  | ZonedDateTime of {instant : DateTime.instant, offsetSec : int}
```

A YAML 1.1 `!!timestamp` value backed by `lib/calendar`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-date"></a>`Date` | `CivilDate.t` |  |
| <a name="con-plaindatetime"></a>`PlainDateTime` | `DateTime.plain` |  |
| <a name="con-zoneddatetime"></a>`ZonedDateTime` | `{instant : DateTime.instant, offsetSec : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zoneddatetime.instant"></a>`instant` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zoneddatetime.offsetsec"></a>`offsetSec` | `int` |  |

### <a name="type-value"></a>`value`

```sml
datatype value =
    Null
  | Bool of bool
  | Int of IntInf.int
  | Float of real
  | String of string
  | Bytes of Word8Vector.vector
  | Timestamp of timestamp
  | Seq of value list
  | Map of (value * value) list
```

A resolved YAML data value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-null"></a>`Null` |  |  |
| <a name="con-bool"></a>`Bool` | `bool` |  |
| <a name="con-int"></a>`Int` | `IntInf.int` |  |
| <a name="con-float"></a>`Float` | `real` |  |
| <a name="con-string"></a>`String` | `string` |  |
| <a name="con-bytes"></a>`Bytes` | `Word8Vector.vector` |  |
| <a name="con-timestamp"></a>`Timestamp` | `timestamp` |  |
| <a name="con-seq"></a>`Seq` | `value list` |  |
| <a name="con-map"></a>`Map` | `(value * value) list` |  |

### <a name="type-role"></a>`role`

```sml
datatype role =
    KeyRole
  | StringRole
  | NumberRole
  | BoolRole
  | NullRole
  | TagRole
  | AnchorRole
  | AliasRole
  | CommentRole
  | PunctRole
  | DirectiveRole
```

Semantic syntax roles for `lib/pretty`\-annotated YAML rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keyrole"></a>`KeyRole` |  |  |
| <a name="con-stringrole"></a>`StringRole` |  |  |
| <a name="con-numberrole"></a>`NumberRole` |  |  |
| <a name="con-boolrole"></a>`BoolRole` |  |  |
| <a name="con-nullrole"></a>`NullRole` |  |  |
| <a name="con-tagrole"></a>`TagRole` |  |  |
| <a name="con-anchorrole"></a>`AnchorRole` |  |  |
| <a name="con-aliasrole"></a>`AliasRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-punctrole"></a>`PunctRole` |  |  |
| <a name="con-directiverole"></a>`DirectiveRole` |  |  |

## Parsing

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> value
```

`parse s` parses a single YAML 1.2.2 document from `s` under [`YamlConfig.default`](../sig/YAML_CONFIG.md#val-default).

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) on syntax, schema, cyclic-alias, duplicate-key,
multi-document, or limit errors.

**Example** `Yaml.equal (Yaml.parse "a: 1\nb: true\n", Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1)), (Yaml.String "b", Yaml.Bool true)])`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : YamlConfig.config -> string -> value
```

`parseWith cfg s` parses a single YAML document from `s` under `cfg`.

### <a name="val-parseall"></a>`parseAll`

```sml
val parseAll : string -> value list
```

`parseAll s` parses all documents in multi-document YAML stream `s`.

### <a name="val-parseallwith"></a>`parseAllWith`

```sml
val parseAllWith : YamlConfig.config -> string -> value list
```

`parseAllWith cfg s` parses all documents in `s` under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : YamlConfig.config -> Word8Vector.vector -> value
```

`parseBytes cfg bytes` parses a single YAML document from raw `bytes`.

### <a name="val-parseallbytes"></a>`parseAllBytes`

```sml
val parseAllBytes : YamlConfig.config -> Word8Vector.vector -> value list
```

`parseAllBytes cfg bytes` parses all YAML documents from raw `bytes`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : YamlConfig.config -> string -> value
```

`parseFile cfg path` parses a single YAML document from file `path`.

### <a name="val-parseallfile"></a>`parseAllFile`

```sml
val parseAllFile : YamlConfig.config -> string -> value list
```

`parseAllFile cfg path` parses all YAML documents from file `path`.

### <a name="val-fromnode"></a>`fromNode`

```sml
val fromNode : YamlConfig.config -> YamlNode.document -> value
```

`fromNode cfg doc` resolves a [`YamlNode.document`](../sig/YAML_NODE.md#type-document) into a [`value`](#type-value),
applying schema resolution, bounded alias expansion, and opt-in `<<` merges.

### <a name="val-tonode"></a>`toNode`

```sml
val toNode : value -> YamlNode.node
```

`toNode v` converts `v` into a clean [`YamlNode.node`](../sig/YAML_NODE.md#type-node) with optimal styles.

## Encoding, atomic file writing, and Pretty layout

### <a name="val-encode"></a>`encode`

```sml
val encode : value -> string
```

`encode v` encodes `v` as a UTF-8 YAML 1.2.2 string using [`YamlConfig.defaultEmit`](../sig/YAML_CONFIG.md#val-defaultemit).

**Example** `Yaml.equal (Yaml.parse (Yaml.encode (Yaml.String "true")), Yaml.String "true")`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : YamlConfig.emit_config -> value -> string
```

`encodeWith opts v` encodes `v` using explicit emission options `opts`.

### <a name="val-encodeall"></a>`encodeAll`

```sml
val encodeAll : value list -> string
```

`encodeAll vs` encodes a list of documents separated by `---` markers.

### <a name="val-encodeallwith"></a>`encodeAllWith`

```sml
val encodeAllWith : YamlConfig.emit_config -> value list -> string
```

`encodeAllWith opts vs` encodes `vs` under explicit emission options `opts`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : YamlConfig.emit_config -> string -> value -> unit
```

`writeFile opts path v` atomically writes `v` to `path` via temp file,
[`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-writeallfile"></a>`writeAllFile`

```sml
val writeAllFile : YamlConfig.emit_config -> string -> value list -> unit
```

`writeAllFile opts path vs` atomically writes multi-document stream `vs` to `path`.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : YamlConfig.emit_config -> value -> role Pretty.doc
```

`toDoc opts v` builds a syntax-annotated [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) for `v`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> value -> string
```

`pretty width v` renders `v` laid out cleanly at column width `width`.

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : YamlConfig.emit_config -> int -> value -> string
```

`prettyWith opts width v` renders `v` under `opts` at column width `width`.

## JSON (RFC 8259) interoperability over lib/json

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : Json.value -> value
```

`fromJson j` converts a [`Json.value`](../../json/sig/JSON.md#type-value) losslessly into a [`Yaml.value`](#type-value).

**Example** `Yaml.equal (Yaml.fromJson (Json.Bool true), Yaml.Bool true)`

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : value -> Json.value
```

`toJson v` converts `v` into a [`Json.value`](../../json/sig/JSON.md#type-value).

Stringifies non-string keys, Base64-encodes [`Bytes`](#con-bytes), ISO-formats
[`Timestamp`](#con-timestamp), and maps non-finite floats to [`Json.Null`](../../json/sig/JSON.md#con-null).

### <a name="val-tojsonstrict"></a>`toJsonStrict`

```sml
val toJsonStrict : value -> Json.value
```

`toJsonStrict v` converts `v` into a [`Json.value`](../../json/sig/JSON.md#type-value) strictly.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Serialization`) on non-string mapping keys,
non-finite floats, [`Bytes`](#con-bytes), or [`Timestamp`](#con-timestamp) values.

## Total equality, ordering, and typed accessors

### <a name="val-equal"></a>`equal`

```sml
val equal : value * value -> bool
```

`equal (a, b)` is deterministic YAML value equality (`NaN = NaN`, exact
[`IntInf`](../../basis/str/IntInf.md) vs [`Float`](#con-float) distinction, ordered mapping equality).

### <a name="val-compare"></a>`compare`

```sml
val compare : value * value -> order
```

`compare (a, b)` defines a strict total order over all YAML values.

### <a name="val-isnull"></a>`isNull`

```sml
val isNull : value -> bool
```

`isNull v` is `true` iff `v` is [`Null`](#con-null).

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

`toReal v` returns `SOME x` if `v` is `Float x` (or exact [`Int`](#con-int) convertible to [`real`](../../basis/sig/REAL.md#val-fromint)), or `NONE`.

### <a name="val-tostringval"></a>`toStringVal`

```sml
val toStringVal : value -> string option
```

`toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : value -> Word8Vector.vector option
```

`toBytes v` returns `SOME b` if `v` is `Bytes b`, or `NONE`.

### <a name="val-totimestamp"></a>`toTimestamp`

```sml
val toTimestamp : value -> timestamp option
```

`toTimestamp v` returns `SOME ts` if `v` is `Timestamp ts`, or `NONE`.

### <a name="val-toseq"></a>`toSeq`

```sml
val toSeq : value -> value list option
```

`toSeq v` returns `SOME xs` if `v` is `Seq xs`, or `NONE`.

### <a name="val-tomap"></a>`toMap`

```sml
val toMap : value -> (value * value) list option
```

`toMap v` returns `SOME kvs` if `v` is `Map kvs`, or `NONE`.

### <a name="val-getfield"></a>`getField`

```sml
val getField : string * value -> value option
```

`getField (k, v)` looks up string key `k` in mapping `v`.

### <a name="val-getkey"></a>`getKey`

```sml
val getKey : value * value -> value option
```

`getKey (k, v)` looks up arbitrary YAML key `k` in mapping `v` via [`equal`](#val-equal).

### <a name="val-getindex"></a>`getIndex`

```sml
val getIndex : int * value -> value option
```

`getIndex (i, v)` returns element `i` (0-based) of sequence `v`, or `NONE`.

### <a name="val-getin"></a>`getIn`

```sml
val getIn : string list * value -> value option
```

`getIn (ks, v)` walks nested string mapping keys `ks` inside `v`.

### <a name="val-keys"></a>`keys`

```sml
val keys : value -> value list
```

`keys v` returns the list of keys if `v` is a [`Map`](#con-map), or `[]` otherwise.

---

<sub>Generated by runedoc from lib/yaml/yaml\_sig.sml; do not edit.</sub>
