# signature JSON

[JSON](../README.md) &rsaquo; Data formats &rsaquo; **JSON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/json/json\_sig.sml](../../../../lib/json/json_sig.sml) |

## Synopsis

```sml
signature JSON
structure Json :> JSON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Json`](../str/Json.md) |  | [lib/json/json.sml](../../../../lib/json/json.sml) |

JSON (RFC 8259) with opt-in JSONC and JSON5 dialects, NDJSON and RFC 7464
sequences, RFC 8785 JCS canonicalization, `lib/pretty` layout, exact decimal
semantic equality, and typed accessors.

Default reading ([`decode`](#val-decode) and [`parse`](#val-parse)) is strict RFC 8259 in UTF-8: no
comments, no trailing commas, no single quotes, no NaN, and no lone
surrogates. Numbers preserve their exact lexical spelling in `Number of string`, and objects preserve source member order.

## Contents

[Core RFC 8259 decoding &amp; encoding (existing API, 100% preserved)](#core-rfc-8259-decoding--encoding-existing-api-100-preserved) &middot;
[Extended parsing (rich \`JsonPos\` errors, JSONC/JSON5, NDJSON/7464)](#extended-parsing-rich-jsonpos-errors-jsoncjson5-ndjson7464) &middot;
[Extended encoding, RFC 8785 JCS, \`lib/pretty\` &amp; atomic file writing](#extended-encoding-rfc-8785-jcs-libpretty--atomic-file-writing) &middot;
[Exact decimal semantic equality, ordering &amp; typed accessors](#exact-decimal-semantic-equality-ordering--typed-accessors)

## Interface

<pre>
signature JSON =
sig
  datatype <a href="#type-value">value</a> =
      <a href="#con-null">Null</a>
    | <a href="#con-bool">Bool</a> of bool
    | <a href="#con-number">Number</a> of string
    | <a href="#con-string">String</a> of string
    | <a href="#con-array">Array</a> of value list
    | <a href="#con-object">Object</a> of (string * value) list
  datatype <a href="#type-role">role</a> =
      <a href="#con-keyrole">KeyRole</a>
    | <a href="#con-stringrole">StringRole</a>
    | <a href="#con-numberrole">NumberRole</a>
    | <a href="#con-boolrole">BoolRole</a>
    | <a href="#con-nullrole">NullRole</a>
    | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-punctrole">PunctRole</a>
  exception <a href="#exn-syntax">Syntax</a> of int * string
  val <a href="#val-maxdepth">maxDepth</a> : int
  val <a href="#val-decode">decode</a> : string -&gt; value
  val <a href="#val-encode">encode</a> : value -&gt; string
  val <a href="#val-encodeindented">encodeIndented</a> : int -&gt; value -&gt; string
  val <a href="#val-int">int</a> : int -&gt; value
  val <a href="#val-intinf">intInf</a> : IntInf.int -&gt; value
  val <a href="#val-toint">toInt</a> : value -&gt; int option
  val <a href="#val-tointinf">toIntInf</a> : value -&gt; IntInf.int option
  val <a href="#val-member">member</a> : string * value -&gt; value option
  val <a href="#val-parse">parse</a> : string -&gt; value
  val <a href="#val-parsewith">parseWith</a> : JsonConfig.config -&gt; string -&gt; value
  val <a href="#val-parsebytes">parseBytes</a> : JsonConfig.config -&gt; Word8Vector.vector -&gt; value
  val <a href="#val-parsefile">parseFile</a> : JsonConfig.config -&gt; string -&gt; value
  val <a href="#val-parselines">parseLines</a> : JsonConfig.config -&gt; string -&gt; value list
  val <a href="#val-parseseq">parseSeq</a> : JsonConfig.config -&gt; string -&gt; value list
  val <a href="#val-encodewith">encodeWith</a> : JsonConfig.emit_config -&gt; value -&gt; string
  val <a href="#val-encodecanonical">encodeCanonical</a> : value -&gt; string
  val <a href="#val-encodelines">encodeLines</a> : value list -&gt; string
  val <a href="#val-encodeseq">encodeSeq</a> : value list -&gt; string
  val <a href="#val-writefile">writeFile</a> : JsonConfig.emit_config -&gt; string -&gt; value -&gt; unit
  val <a href="#val-todoc">toDoc</a> : JsonConfig.emit_config -&gt; value -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; value -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : JsonConfig.emit_config -&gt; int -&gt; value -&gt; string
  val <a href="#val-equalnumber">equalNumber</a> : string * string -&gt; bool
  val <a href="#val-comparenumber">compareNumber</a> : string * string -&gt; order
  val <a href="#val-equal">equal</a> : value * value -&gt; bool
  val <a href="#val-compare">compare</a> : value * value -&gt; order
  val <a href="#val-isnull">isNull</a> : value -&gt; bool
  val <a href="#val-tobool">toBool</a> : value -&gt; bool option
  val <a href="#val-toreal">toReal</a> : value -&gt; real option
  val <a href="#val-tostringval">toStringVal</a> : value -&gt; string option
  val <a href="#val-toarray">toArray</a> : value -&gt; value list option
  val <a href="#val-toobject">toObject</a> : value -&gt; (string * value) list option
  val <a href="#val-getfield">getField</a> : string * value -&gt; value option
  val <a href="#val-getindex">getIndex</a> : int * value -&gt; value option
  val <a href="#val-getin">getIn</a> : string list * value -&gt; value option
  val <a href="#val-keys">keys</a> : value -&gt; string list
end
</pre>

### <a name="type-value"></a>`value`

```sml
datatype value =
    Null
  | Bool of bool
  | Number of string
  | String of string
  | Array of value list
  | Object of (string * value) list
```

A JSON value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-null"></a>`Null` |  |  |
| <a name="con-bool"></a>`Bool` | `bool` |  |
| <a name="con-number"></a>`Number` | `string` | as written: `-? int frac? exp?` of the RFC's grammar |
| <a name="con-string"></a>`String` | `string` | UTF-8 |
| <a name="con-array"></a>`Array` | `value list` |  |
| <a name="con-object"></a>`Object` | `(string * value) list` |  |

### <a name="type-role"></a>`role`

```sml
datatype role =
    KeyRole
  | StringRole
  | NumberRole
  | BoolRole
  | NullRole
  | CommentRole
  | PunctRole
```

Semantic syntax roles for `lib/pretty`\-annotated JSON rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keyrole"></a>`KeyRole` |  |  |
| <a name="con-stringrole"></a>`StringRole` |  |  |
| <a name="con-numberrole"></a>`NumberRole` |  |  |
| <a name="con-boolrole"></a>`BoolRole` |  |  |
| <a name="con-nullrole"></a>`NullRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-punctrole"></a>`PunctRole` |  |  |

### <a name="exn-syntax"></a>`Syntax`

```sml
exception Syntax of int * string
```

What [`decode`](#val-decode) raises: the byte offset where the text stops being JSON,
and what is wrong there.

### <a name="val-maxdepth"></a>`maxDepth`

```sml
val maxDepth : int
```

How deeply arrays and objects may nest in a text [`decode`](#val-decode) reads.

**Example** `Json.maxDepth = 512`

## Core RFC 8259 decoding &amp; encoding (existing API, 100% preserved)

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> value
```

`decode s` is the value the JSON text `s` is.

**Raises** [`Syntax`](#exn-syntax) if `s` is not one JSON value with only blanks around
it, or nests deeper than [`maxDepth`](#val-maxdepth).

**Example** `Json.decode " [1, \"two\", null] " = Json.Array [Json.Number "1", Json.String "two", Json.Null]`

### <a name="val-encode"></a>`encode`

```sml
val encode : value -> string
```

`encode v` is `v` written as compact JSON text: no blank between
tokens, `"`, `\` and the control characters escaped, the rest of the
UTF-8 of strings left as it is.

A byte of a string that is not part of its UTF-8 is written as the
character of the same number, `\u00XX`, as Latin-1 would read it: JSON
text holds characters, not bytes, and so a file name or a message in
another encoding can still be written.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if a [`Number`](#con-number) is not a number of the RFC's grammar.

**Example** `Json.encode (Json.Object [("a", Json.Array [Json.Bool true, Json.String "\n"])]) = "{\"a\":[true,\"\\n\"]}"`

**Example** `Json.encode (Json.String "caf\233") = "\"caf\\u00E9\""`

### <a name="val-encodeindented"></a>`encodeIndented`

```sml
val encodeIndented : int -> value -> string
```

`encodeIndented n v` is `v` written as JSON text with each element and
member on a line of its own, indented by `n` blanks a level.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) where [`encode`](#val-encode) would.

**Example** `Json.encodeIndented 2 (Json.Array [Json.Null]) = "[\n  null\n]"`

### <a name="val-int"></a>`int`

```sml
val int : int -> value
```

`int i` is the number `i`.

**Example** `Json.int ~3 = Json.Number "-3"`

### <a name="val-intinf"></a>`intInf`

```sml
val intInf : IntInf.int -> value
```

`intInf i` is the integer `i`, without a host-width restriction.

**Example** `Json.intInf (IntInf.fromInt ~3) = Json.Number "-3"`

### <a name="val-toint"></a>`toInt`

```sml
val toInt : value -> int option
```

`toInt v` is the integer `v` is, when it is a [`Number`](#con-number) with no
fraction or exponent that fits an [`int`](#val-int); `NONE` otherwise.

**Example** `Json.toInt (Json.Number "-42") = SOME ~42 andalso Json.toInt (Json.Number "4.2") = NONE`

### <a name="val-tointinf"></a>`toIntInf`

```sml
val toIntInf : value -> IntInf.int option
```

`toIntInf v` is the integer of a number with no fraction or exponent.

**Example** `Json.toIntInf (Json.Number "2147483647") = IntInf.fromString "2147483647"`

### <a name="val-member"></a>`member`

```sml
val member : string * value -> value option
```

`member (name, v)` is the value of the first member called `name` of
the object `v`, or `NONE` when `v` is not an object or has none.

**Example** `Json.member ("b", Json.Object [("a", Json.Null), ("b", Json.Bool false)]) = SOME (Json.Bool false)`

## Extended parsing (rich \`JsonPos\` errors, JSONC/JSON5, NDJSON/7464)

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> value
```

`parse s` parses a single strict RFC 8259 JSON value with rich [`JsonPos`](../str/JsonPos.md) errors.

**Raises** [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) on syntax, UTF-8, or limit errors.

**Example** `Json.equal (Json.parse "{\"a\":1.0}", Json.Object [("a", Json.Number "1")])`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : JsonConfig.config -> string -> value
```

`parseWith cfg s` parses a single value from `s` under `cfg` (RFC 8259, JSONC, or JSON5).

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : JsonConfig.config -> Word8Vector.vector -> value
```

`parseBytes cfg bytes` parses a single value from UTF-8 `bytes` under `cfg`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : JsonConfig.config -> string -> value
```

`parseFile cfg path` reads and parses a JSON/JSONC/JSON5 file from `path`.

### <a name="val-parselines"></a>`parseLines`

```sml
val parseLines : JsonConfig.config -> string -> value list
```

`parseLines cfg s` parses an NDJSON / JSON Lines string into a value list.

### <a name="val-parseseq"></a>`parseSeq`

```sml
val parseSeq : JsonConfig.config -> string -> value list
```

`parseSeq cfg s` parses an RFC 7464 JSON Text Sequence (`0x1E` RS-delimited).

## Extended encoding, RFC 8785 JCS, \`lib/pretty\` &amp; atomic file writing

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : JsonConfig.emit_config -> value -> string
```

`encodeWith opts v` encodes `v` under explicit emission options `opts`.

### <a name="val-encodecanonical"></a>`encodeCanonical`

```sml
val encodeCanonical : value -> string
```

`encodeCanonical v` encodes `v` per RFC 8785 (JSON Canonicalization Scheme).

Sorts object keys by UTF-16 code units and formats numbers per ECMAScript
shortest-decimal rules. Raises [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) (`Canonical`) on
non-finite JSON5 numbers.

**Example** `Json.encodeCanonical (Json.Object [("b", Json.Number "1.00"), ("a", Json.Number "-0.0")]) = "{\"a\":0,\"b\":1}"`

### <a name="val-encodelines"></a>`encodeLines`

```sml
val encodeLines : value list -> string
```

`encodeLines vs` encodes `vs` as newline-delimited NDJSON.

### <a name="val-encodeseq"></a>`encodeSeq`

```sml
val encodeSeq : value list -> string
```

`encodeSeq vs` encodes `vs` as an RFC 7464 `0x1E` JSON Text Sequence.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : JsonConfig.emit_config -> string -> value -> unit
```

`writeFile opts path v` atomically writes `v` to `path` via a sibling
temporary file, [`BinIO.flushOut`](../../basis/sig/IMPERATIVE_IO.md#val-flushout), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : JsonConfig.emit_config -> value -> role Pretty.doc
```

`toDoc opts v` builds a syntax-annotated [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) for `v`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> value -> string
```

`pretty width v` renders `v` laid out cleanly at column width `width`.

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : JsonConfig.emit_config -> int -> value -> string
```

`prettyWith opts width v` renders `v` under `opts` at column width `width`.

## Exact decimal semantic equality, ordering &amp; typed accessors

### <a name="val-equalnumber"></a>`equalNumber`

```sml
val equalNumber : string * string -> bool
```

`equalNumber (a, b)` compares two JSON numeric lexemes exactly in decimal.

**Example** `Json.equalNumber ("1.00", "1e0") andalso Json.equalNumber ("-0.0", "0")`

### <a name="val-comparenumber"></a>`compareNumber`

```sml
val compareNumber : string * string -> order
```

`compareNumber (a, b)` orders two JSON numeric lexemes exactly in decimal.

### <a name="val-equal"></a>`equal`

```sml
val equal : value * value -> bool
```

`equal (a, b)` tests semantic JSON equality (exact decimal number equality
and key-order-independent object equality).

### <a name="val-compare"></a>`compare`

```sml
val compare : value * value -> order
```

`compare (a, b)` defines a strict total semantic order over [`value`](#type-value).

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

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : value -> real option
```

`toReal v` parses `Number s` as IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint), or `NONE`.

### <a name="val-tostringval"></a>`toStringVal`

```sml
val toStringVal : value -> string option
```

`toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`.

### <a name="val-toarray"></a>`toArray`

```sml
val toArray : value -> value list option
```

`toArray v` returns `SOME xs` if `v` is `Array xs`, or `NONE`.

### <a name="val-toobject"></a>`toObject`

```sml
val toObject : value -> (string * value) list option
```

`toObject v` returns `SOME ms` if `v` is `Object ms`, or `NONE`.

### <a name="val-getfield"></a>`getField`

```sml
val getField : string * value -> value option
```

`getField (k, v)` looks up member `k` in object `v`, or `NONE`.

### <a name="val-getindex"></a>`getIndex`

```sml
val getIndex : int * value -> value option
```

`getIndex (i, v)` returns element `i` (0-based) of array `v`, or `NONE`.

### <a name="val-getin"></a>`getIn`

```sml
val getIn : string list * value -> value option
```

`getIn (ks, v)` walks nested object keys `ks` inside `v`.

### <a name="val-keys"></a>`keys`

```sml
val keys : value -> string list
```

`keys v` returns member names in source order if `v` is [`Object`](#con-object), else `[]`.

---

<sub>Generated by runedoc from lib/json/json\_sig.sml; do not edit.</sub>
