# signature ASN1

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_sig.sml](../../../../lib/asn1/asn1_sig.sml) |

## Synopsis

```sml
signature ASN1
structure Asn1 :> ASN1
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1`](../str/Asn1.md) |  | [lib/asn1/asn1.sml](../../../../lib/asn1/asn1.sml) |

Primary ASN.1 facade for X.690 DER/BER/CER, RFC 7468 PEM, and Value Notation.

Provides raw TLV and typed universal value models, strict DER (default),
BER, and CER codecs, multi-block PEM, ITU-T X.680 Value Notation parsing and
`lib/pretty` rendering, deterministic ordering, atomic file I/O, and typed
accessors.

## Contents

[X.690 TLV Parsing and Encoding](#x690-tlv-parsing-and-encoding) &middot;
[Typed Universal X.690 Parsing and Encoding](#typed-universal-x690-parsing-and-encoding) &middot;
[RFC 7468 PEM Codecs](#rfc-7468-pem-codecs) &middot;
[ITU-T X.680 Value Notation and \`lib/pretty\` Rendering](#itu-t-x680-value-notation-and-libpretty-rendering) &middot;
[REAL IEEE-754 Bridge, Equality, Ordering and Typed Accessors](#real-ieee-754-bridge-equality-ordering-and-typed-accessors)

## Interface

<pre>
signature ASN1 =
sig
  datatype <a href="#type-real_val">real_val</a> =
      <a href="#con-realzero">RealZero</a>
    | <a href="#con-realnegzero">RealNegZero</a>
    | <a href="#con-realposinf">RealPosInf</a>
    | <a href="#con-realneginf">RealNegInf</a>
    | <a href="#con-realnan">RealNaN</a>
    | <a href="#con-realbinary">RealBinary</a> of {<a href="#fld-realbinary.mantissa">mantissa</a> : IntInf.int, <a href="#fld-realbinary.base">base</a> : int, <a href="#fld-realbinary.exp">exp</a> : IntInf.int}
    | <a href="#con-realdecimal">RealDecimal</a> of string
  type <a href="#type-bit_string">bit_string</a> = {
    <a href="#fld-bit_string.bytes">bytes</a> : Word8Vector.vector,
    <a href="#fld-bit_string.unusedbits">unusedBits</a> : int
  }
  datatype <a href="#type-tlv">tlv</a> =
      <a href="#con-tlvprimitive">TlvPrimitive</a> of {<a href="#fld-tlvprimitive.tag">tag</a> : Asn1Tag.tag, <a href="#fld-tlvprimitive.bytes">bytes</a> : Word8Vector.vector}
    | <a href="#con-tlvconstructed">TlvConstructed</a> of {<a href="#fld-tlvconstructed.tag">tag</a> : Asn1Tag.tag, <a href="#fld-tlvconstructed.children">children</a> : tlv list}
  datatype <a href="#type-value">value</a> =
      <a href="#con-bool">Bool</a> of bool
    | <a href="#con-integer">Integer</a> of IntInf.int
    | <a href="#con-enumerated">Enumerated</a> of IntInf.int
    | <a href="#con-bitstring">BitString</a> of bit_string
    | <a href="#con-octetstring">OctetString</a> of Word8Vector.vector
    | <a href="#con-null">Null</a>
    | <a href="#con-oid">Oid</a> of Asn1Oid.oid
    | <a href="#con-reloid">RelOid</a> of Asn1Oid.rel_oid
    | <a href="#con-real">Real</a> of real_val
    | <a href="#con-utf8string">Utf8String</a> of string
    | <a href="#con-numericstring">NumericString</a> of string
    | <a href="#con-printablestring">PrintableString</a> of string
    | <a href="#con-teletexstring">TeletexString</a> of Word8Vector.vector
    | <a href="#con-videotexstring">VideotexString</a> of Word8Vector.vector
    | <a href="#con-ia5string">IA5String</a> of string
    | <a href="#con-graphicstring">GraphicString</a> of Word8Vector.vector
    | <a href="#con-visiblestring">VisibleString</a> of string
    | <a href="#con-generalstring">GeneralString</a> of Word8Vector.vector
    | <a href="#con-universalstring">UniversalString</a> of string
    | <a href="#con-bmpstring">BmpString</a> of string
    | <a href="#con-objectdescriptor">ObjectDescriptor</a> of string
    | <a href="#con-utctime">UtcTime</a> of Asn1Time.utc_time
    | <a href="#con-generalizedtime">GeneralizedTime</a> of Asn1Time.generalized_time
    | <a href="#con-time">Time</a> of string
    | <a href="#con-date">Date</a> of CivilDate.t
    | <a href="#con-timeofday">TimeOfDay</a> of TimeOfDay.t
    | <a href="#con-datetime">DateTime</a> of DateTime.plain
    | <a href="#con-duration">Duration</a> of DateTime.duration
    | <a href="#con-sequence">Sequence</a> of value list
    | <a href="#con-set">Set</a> of value list
    | <a href="#con-tagged">Tagged</a> of {<a href="#fld-tagged.tag">tag</a> : Asn1Tag.tag, <a href="#fld-tagged.explicit">explicit</a> : bool, <a href="#fld-tagged.inner">inner</a> : value}
    | <a href="#con-rawtlv">RawTlv</a> of tlv
  type <a href="#type-pem_block">pem_block</a> = {
    <a href="#fld-pem_block.label">label</a> : string,
    <a href="#fld-pem_block.headers">headers</a> : (string * string) list,
    <a href="#fld-pem_block.bytes">bytes</a> : Word8Vector.vector
  }
  datatype <a href="#type-role">role</a> =
      <a href="#con-keyword">Keyword</a>
    | <a href="#con-tagrole">TagRole</a>
    | <a href="#con-fieldname">FieldName</a>
    | <a href="#con-numberrole">NumberRole</a>
    | <a href="#con-stringrole">StringRole</a>
    | <a href="#con-hexrole">HexRole</a>
    | <a href="#con-oidrole">OidRole</a>
    | <a href="#con-timerole">TimeRole</a>
    | <a href="#con-punctuation">Punctuation</a>
    | <a href="#con-commentrole">CommentRole</a>
  val <a href="#val-parsetlvder">parseTlvDer</a> : Word8Vector.vector -&gt; tlv
  val <a href="#val-parsetlvber">parseTlvBer</a> : Word8Vector.vector -&gt; tlv
  val <a href="#val-parsetlvcer">parseTlvCer</a> : Word8Vector.vector -&gt; tlv
  val <a href="#val-parsetlvwith">parseTlvWith</a> : Asn1Config.config -&gt; Word8Vector.vector -&gt; tlv
  val <a href="#val-encodetlvder">encodeTlvDer</a> : tlv -&gt; Word8Vector.vector
  val <a href="#val-encodetlvwith">encodeTlvWith</a> : Asn1Config.config -&gt; tlv -&gt; Word8Vector.vector
  val <a href="#val-parseder">parseDer</a> : Word8Vector.vector -&gt; value
  val <a href="#val-parseber">parseBer</a> : Word8Vector.vector -&gt; value
  val <a href="#val-parsecer">parseCer</a> : Word8Vector.vector -&gt; value
  val <a href="#val-parsewith">parseWith</a> : Asn1Config.config -&gt; Word8Vector.vector -&gt; value
  val <a href="#val-parsefile">parseFile</a> : Asn1Config.config -&gt; string -&gt; value
  val <a href="#val-fromtlv">fromTlv</a> : Asn1Config.config -&gt; tlv -&gt; value
  val <a href="#val-totlv">toTlv</a> : Asn1Config.config -&gt; value -&gt; tlv
  val <a href="#val-encodeder">encodeDer</a> : value -&gt; Word8Vector.vector
  val <a href="#val-encodeber">encodeBer</a> : value -&gt; Word8Vector.vector
  val <a href="#val-encodecer">encodeCer</a> : value -&gt; Word8Vector.vector
  val <a href="#val-encodewith">encodeWith</a> : Asn1Config.config -&gt; value -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : string * Word8Vector.vector -&gt; unit
  val <a href="#val-parsepem">parsePem</a> : string -&gt; pem_block
  val <a href="#val-parsepemwith">parsePemWith</a> : Asn1Config.config -&gt; string -&gt; pem_block
  val <a href="#val-parsepemall">parsePemAll</a> : Asn1Config.config -&gt; string -&gt; pem_block list
  val <a href="#val-parsepemfile">parsePemFile</a> : Asn1Config.config -&gt; string -&gt; pem_block list
  val <a href="#val-encodepem">encodePem</a> : pem_block -&gt; string
  val <a href="#val-encodepemwith">encodePemWith</a> : Asn1Config.emit_config -&gt; pem_block -&gt; string
  val <a href="#val-encodepemall">encodePemAll</a> : Asn1Config.emit_config -&gt; pem_block list -&gt; string
  val <a href="#val-writepemfile">writePemFile</a> : string * Asn1Config.emit_config * pem_block list -&gt; unit
  val <a href="#val-parsevaluenotation">parseValueNotation</a> : string -&gt; value
  val <a href="#val-todoc">toDoc</a> : Asn1Config.emit_config -&gt; value -&gt; role Pretty.doc
  val <a href="#val-tlvtodoc">tlvToDoc</a> : Asn1Config.emit_config -&gt; tlv -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; value -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : Asn1Config.emit_config -&gt; value -&gt; string
  val <a href="#val-realfromieee">realFromIeee</a> : real -&gt; real_val
  val <a href="#val-realtoieee">realToIeee</a> : real_val -&gt; real
  val <a href="#val-bitlength">bitLength</a> : bit_string -&gt; int
  val <a href="#val-getbit">getBit</a> : bit_string * int -&gt; bool
  val <a href="#val-equaltlv">equalTlv</a> : tlv * tlv -&gt; bool
  val <a href="#val-comparetlv">compareTlv</a> : tlv * tlv -&gt; order
  val <a href="#val-equal">equal</a> : value * value -&gt; bool
  val <a href="#val-compare">compare</a> : value * value -&gt; order
  val <a href="#val-tobool">toBool</a> : value -&gt; bool option
  val <a href="#val-toint">toInt</a> : value -&gt; int option
  val <a href="#val-tointinf">toIntInf</a> : value -&gt; IntInf.int option
  val <a href="#val-tobitstring">toBitString</a> : value -&gt; bit_string option
  val <a href="#val-tooctetstring">toOctetString</a> : value -&gt; Word8Vector.vector option
  val <a href="#val-tooid">toOid</a> : value -&gt; Asn1Oid.oid option
  val <a href="#val-tostringval">toStringVal</a> : value -&gt; string option
  val <a href="#val-tosequence">toSequence</a> : value -&gt; value list option
  val <a href="#val-toset">toSet</a> : value -&gt; value list option
end
</pre>

### <a name="type-real_val"></a>`real_val`

```sml
datatype real_val =
    RealZero
  | RealNegZero
  | RealPosInf
  | RealNegInf
  | RealNaN
  | RealBinary of {mantissa : IntInf.int, base : int, exp : IntInf.int}
  | RealDecimal of string
```

Exact ITU-T X.690 [`REAL`](../../basis/sig/REAL.md) representation preserving full symbolic precision.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-realzero"></a>`RealZero` |  |  |
| <a name="con-realnegzero"></a>`RealNegZero` |  |  |
| <a name="con-realposinf"></a>`RealPosInf` |  |  |
| <a name="con-realneginf"></a>`RealNegInf` |  |  |
| <a name="con-realnan"></a>`RealNaN` |  |  |
| <a name="con-realbinary"></a>`RealBinary` | `{mantissa : IntInf.int, base : int, exp : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-realbinary.mantissa"></a>`mantissa` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-realbinary.base"></a>`base` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-realbinary.exp"></a>`exp` | `IntInf.int` |  |
| <a name="con-realdecimal"></a>`RealDecimal` | `string` |  |

### <a name="type-bit_string"></a>`bit_string`

```sml
type bit_string = {
  bytes : Word8Vector.vector,
  unusedBits : int
}
```

An ASN.1 `BIT STRING` with `0 <= unusedBits <= 7`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bit_string.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-bit_string.unusedbits"></a>`unusedBits` | `int` |  |

### <a name="type-tlv"></a>`tlv`

```sml
datatype tlv =
    TlvPrimitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector}
  | TlvConstructed of {tag : Asn1Tag.tag, children : tlv list}
```

Raw X.690 Tag-Length-Value tree (schema-independent).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tlvprimitive"></a>`TlvPrimitive` | `{tag : Asn1Tag.tag, bytes : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tlvprimitive.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tlvprimitive.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="con-tlvconstructed"></a>`TlvConstructed` | `{tag : Asn1Tag.tag, children : tlv list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tlvconstructed.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tlvconstructed.children"></a>`children` | `tlv list` |  |

### <a name="type-value"></a>`value`

```sml
datatype value =
    Bool of bool
  | Integer of IntInf.int
  | Enumerated of IntInf.int
  | BitString of bit_string
  | OctetString of Word8Vector.vector
  | Null
  | Oid of Asn1Oid.oid
  | RelOid of Asn1Oid.rel_oid
  | Real of real_val
  | Utf8String of string
  | NumericString of string
  | PrintableString of string
  | TeletexString of Word8Vector.vector
  | VideotexString of Word8Vector.vector
  | IA5String of string
  | GraphicString of Word8Vector.vector
  | VisibleString of string
  | GeneralString of Word8Vector.vector
  | UniversalString of string
  | BmpString of string
  | ObjectDescriptor of string
  | UtcTime of Asn1Time.utc_time
  | GeneralizedTime of Asn1Time.generalized_time
  | Time of string
  | Date of CivilDate.t
  | TimeOfDay of TimeOfDay.t
  | DateTime of DateTime.plain
  | Duration of DateTime.duration
  | Sequence of value list
  | Set of value list
  | Tagged of {tag : Asn1Tag.tag, explicit : bool, inner : value}
  | RawTlv of tlv
```

Typed universal and tagged ASN.1 value model.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bool"></a>`Bool` | `bool` |  |
| <a name="con-integer"></a>`Integer` | `IntInf.int` |  |
| <a name="con-enumerated"></a>`Enumerated` | `IntInf.int` |  |
| <a name="con-bitstring"></a>`BitString` | `bit_string` |  |
| <a name="con-octetstring"></a>`OctetString` | `Word8Vector.vector` |  |
| <a name="con-null"></a>`Null` |  |  |
| <a name="con-oid"></a>`Oid` | `Asn1Oid.oid` |  |
| <a name="con-reloid"></a>`RelOid` | `Asn1Oid.rel_oid` |  |
| <a name="con-real"></a>`Real` | `real_val` |  |
| <a name="con-utf8string"></a>`Utf8String` | `string` |  |
| <a name="con-numericstring"></a>`NumericString` | `string` |  |
| <a name="con-printablestring"></a>`PrintableString` | `string` |  |
| <a name="con-teletexstring"></a>`TeletexString` | `Word8Vector.vector` |  |
| <a name="con-videotexstring"></a>`VideotexString` | `Word8Vector.vector` |  |
| <a name="con-ia5string"></a>`IA5String` | `string` |  |
| <a name="con-graphicstring"></a>`GraphicString` | `Word8Vector.vector` |  |
| <a name="con-visiblestring"></a>`VisibleString` | `string` |  |
| <a name="con-generalstring"></a>`GeneralString` | `Word8Vector.vector` |  |
| <a name="con-universalstring"></a>`UniversalString` | `string` |  |
| <a name="con-bmpstring"></a>`BmpString` | `string` |  |
| <a name="con-objectdescriptor"></a>`ObjectDescriptor` | `string` |  |
| <a name="con-utctime"></a>`UtcTime` | `Asn1Time.utc_time` |  |
| <a name="con-generalizedtime"></a>`GeneralizedTime` | `Asn1Time.generalized_time` |  |
| <a name="con-time"></a>`Time` | `string` |  |
| <a name="con-date"></a>`Date` | `CivilDate.t` |  |
| <a name="con-timeofday"></a>`TimeOfDay` | `TimeOfDay.t` |  |
| <a name="con-datetime"></a>`DateTime` | `DateTime.plain` |  |
| <a name="con-duration"></a>`Duration` | `DateTime.duration` |  |
| <a name="con-sequence"></a>`Sequence` | `value list` |  |
| <a name="con-set"></a>`Set` | `value list` |  |
| <a name="con-tagged"></a>`Tagged` | `{tag : Asn1Tag.tag, explicit : bool, inner : value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged.explicit"></a>`explicit` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged.inner"></a>`inner` | `value` |  |
| <a name="con-rawtlv"></a>`RawTlv` | `tlv` |  |

### <a name="type-pem_block"></a>`pem_block`

```sml
type pem_block = {
  label : string,
  headers : (string * string) list,
  bytes : Word8Vector.vector
}
```

A single RFC 7468 PEM block (`-----BEGIN <label>----- ... -----END <label>-----`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pem_block.label"></a>`label` | `string` |  |
| <a name="fld-pem_block.headers"></a>`headers` | `(string * string) list` |  |
| <a name="fld-pem_block.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="type-role"></a>`role`

```sml
datatype role =
    Keyword
  | TagRole
  | FieldName
  | NumberRole
  | StringRole
  | HexRole
  | OidRole
  | TimeRole
  | Punctuation
  | CommentRole
```

Syntax-highlighting roles for `lib/pretty` rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keyword"></a>`Keyword` |  |  |
| <a name="con-tagrole"></a>`TagRole` |  |  |
| <a name="con-fieldname"></a>`FieldName` |  |  |
| <a name="con-numberrole"></a>`NumberRole` |  |  |
| <a name="con-stringrole"></a>`StringRole` |  |  |
| <a name="con-hexrole"></a>`HexRole` |  |  |
| <a name="con-oidrole"></a>`OidRole` |  |  |
| <a name="con-timerole"></a>`TimeRole` |  |  |
| <a name="con-punctuation"></a>`Punctuation` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |

## X.690 TLV Parsing and Encoding

### <a name="val-parsetlvder"></a>`parseTlvDer`

```sml
val parseTlvDer : Word8Vector.vector -> tlv
```

`parseTlvDer bytes` strictly parses a DER TLV tree.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on any non-DER encoding or trailing bytes.

### <a name="val-parsetlvber"></a>`parseTlvBer`

```sml
val parseTlvBer : Word8Vector.vector -> tlv
```

`parseTlvBer bytes` parses a general BER TLV tree (definite or indefinite).

### <a name="val-parsetlvcer"></a>`parseTlvCer`

```sml
val parseTlvCer : Word8Vector.vector -> tlv
```

`parseTlvCer bytes` strictly parses a CER TLV tree.

### <a name="val-parsetlvwith"></a>`parseTlvWith`

```sml
val parseTlvWith : Asn1Config.config -> Word8Vector.vector -> tlv
```

`parseTlvWith cfg bytes` parses a TLV tree under `cfg`.

### <a name="val-encodetlvder"></a>`encodeTlvDer`

```sml
val encodeTlvDer : tlv -> Word8Vector.vector
```

`encodeTlvDer t` encodes `t` in canonical DER.

### <a name="val-encodetlvwith"></a>`encodeTlvWith`

```sml
val encodeTlvWith : Asn1Config.config -> tlv -> Word8Vector.vector
```

`encodeTlvWith cfg t` encodes `t` under `cfg` (`Der`, `Ber`, or `Cer`).

## Typed Universal X.690 Parsing and Encoding

### <a name="val-parseder"></a>`parseDer`

```sml
val parseDer : Word8Vector.vector -> value
```

`parseDer bytes` parses strict DER into a typed [`value`](#type-value).

**Example** `Asn1.equal (Asn1.parseDer (Asn1.encodeDer (Asn1.Integer (IntInf.fromInt 42))), Asn1.Integer (IntInf.fromInt 42))`

### <a name="val-parseber"></a>`parseBer`

```sml
val parseBer : Word8Vector.vector -> value
```

`parseBer bytes` parses BER into a typed [`value`](#type-value).

### <a name="val-parsecer"></a>`parseCer`

```sml
val parseCer : Word8Vector.vector -> value
```

`parseCer bytes` parses strict CER into a typed [`value`](#type-value).

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : Asn1Config.config -> Word8Vector.vector -> value
```

`parseWith cfg bytes` parses bytes under `cfg` into a typed [`value`](#type-value).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : Asn1Config.config -> string -> value
```

`parseFile cfg path` reads and parses a binary DER/BER/CER file.

### <a name="val-fromtlv"></a>`fromTlv`

```sml
val fromTlv : Asn1Config.config -> tlv -> value
```

`fromTlv cfg t` decodes a raw [`tlv`](#type-tlv) into a typed universal [`value`](#type-value).

### <a name="val-totlv"></a>`toTlv`

```sml
val toTlv : Asn1Config.config -> value -> tlv
```

`toTlv cfg v` converts a typed [`value`](#type-value) into a raw [`tlv`](#type-tlv).

### <a name="val-encodeder"></a>`encodeDer`

```sml
val encodeDer : value -> Word8Vector.vector
```

`encodeDer v` encodes `v` in strict canonical DER (sorting [`Set`](#con-set) by tag).

### <a name="val-encodeber"></a>`encodeBer`

```sml
val encodeBer : value -> Word8Vector.vector
```

`encodeBer v` encodes `v` in BER.

### <a name="val-encodecer"></a>`encodeCer`

```sml
val encodeCer : value -> Word8Vector.vector
```

`encodeCer v` encodes `v` in strict canonical CER (indefinite and 1000-byte chunks).

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : Asn1Config.config -> value -> Word8Vector.vector
```

`encodeWith cfg v` encodes `v` under `cfg` (`Der`, `Ber`, or `Cer`).

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * Word8Vector.vector -> unit
```

`writeFile (path, bytes)` writes `bytes` atomically via sibling temp, `fsync`, and `rename`.

## RFC 7468 PEM Codecs

### <a name="val-parsepem"></a>`parsePem`

```sml
val parsePem : string -> pem_block
```

`parsePem text` parses a single strict RFC 7468 PEM block.

### <a name="val-parsepemwith"></a>`parsePemWith`

```sml
val parsePemWith : Asn1Config.config -> string -> pem_block
```

`parsePemWith cfg text` parses a single PEM block under `cfg`.

### <a name="val-parsepemall"></a>`parsePemAll`

```sml
val parsePemAll : Asn1Config.config -> string -> pem_block list
```

`parsePemAll cfg text` parses all PEM blocks in a multi-block PEM bundle.

### <a name="val-parsepemfile"></a>`parsePemFile`

```sml
val parsePemFile : Asn1Config.config -> string -> pem_block list
```

`parsePemFile cfg path` reads and parses all PEM blocks from `path`.

### <a name="val-encodepem"></a>`encodePem`

```sml
val encodePem : pem_block -> string
```

`encodePem block` emits canonical RFC 7468 PEM (64-char lines, LF).

### <a name="val-encodepemwith"></a>`encodePemWith`

```sml
val encodePemWith : Asn1Config.emit_config -> pem_block -> string
```

`encodePemWith emit block` emits PEM using `emit` (`pemLineWidth`, `lineEnding`).

### <a name="val-encodepemall"></a>`encodePemAll`

```sml
val encodePemAll : Asn1Config.emit_config -> pem_block list -> string
```

`encodePemAll emit blocks` emits a multi-block PEM bundle.

### <a name="val-writepemfile"></a>`writePemFile`

```sml
val writePemFile : string * Asn1Config.emit_config * pem_block list -> unit
```

`writePemFile (path, emit, blocks)` writes a PEM bundle atomically to `path`.

## ITU-T X.680 Value Notation and \`lib/pretty\` Rendering

### <a name="val-parsevaluenotation"></a>`parseValueNotation`

```sml
val parseValueNotation : string -> value
```

`parseValueNotation text` parses ITU-T X.680 ASN.1 Value Notation into [`value`](#type-value).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : Asn1Config.emit_config -> value -> role Pretty.doc
```

`toDoc emit v` builds a syntax-annotated `role Pretty.doc` in ASN.1 Value Notation.

### <a name="val-tlvtodoc"></a>`tlvToDoc`

```sml
val tlvToDoc : Asn1Config.emit_config -> tlv -> role Pretty.doc
```

`tlvToDoc emit t` builds a syntax-annotated diagnostic `role Pretty.doc` of raw [`tlv`](#type-tlv).

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> value -> string
```

`pretty width v` renders `v` in ASN.1 Value Notation wrapped to line width `width`.

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : Asn1Config.emit_config -> value -> string
```

`prettyWith emit v` renders `v` in ASN.1 Value Notation using `emit`.

## REAL IEEE-754 Bridge, Equality, Ordering and Typed Accessors

### <a name="val-realfromieee"></a>`realFromIeee`

```sml
val realFromIeee : real -> real_val
```

`realFromIeee x` converts an IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint) into canonical base-2 [`real_val`](#type-real_val).

### <a name="val-realtoieee"></a>`realToIeee`

```sml
val realToIeee : real_val -> real
```

`realToIeee r` converts `r` to nearest IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-bitlength"></a>`bitLength`

```sml
val bitLength : bit_string -> int
```

`bitLength bs` returns the exact number of significant bits in `bs`.

### <a name="val-getbit"></a>`getBit`

```sml
val getBit : bit_string * int -> bool
```

`getBit (bs, i)` returns the `i`\-th MSB-first bit of `bs` (0-based).

### <a name="val-equaltlv"></a>`equalTlv`

```sml
val equalTlv : tlv * tlv -> bool
```

`equalTlv (a, b)` tests exact structural equality of raw TLVs.

### <a name="val-comparetlv"></a>`compareTlv`

```sml
val compareTlv : tlv * tlv -> order
```

`compareTlv (a, b)` defines a strict total order on raw TLVs.

### <a name="val-equal"></a>`equal`

```sml
val equal : value * value -> bool
```

`equal (a, b)` tests deterministic structural equality of typed values.

### <a name="val-compare"></a>`compare`

```sml
val compare : value * value -> order
```

`compare (a, b)` defines a strict total order on typed values.

### <a name="val-tobool"></a>`toBool`

```sml
val toBool : value -> bool option
```

`toBool v` projects `Bool b` to `SOME b`, else `NONE`.

### <a name="val-toint"></a>`toInt`

```sml
val toInt : value -> int option
```

`toInt v` projects `Integer i` fitting in `int` to `SOME n`, else `NONE`.

### <a name="val-tointinf"></a>`toIntInf`

```sml
val toIntInf : value -> IntInf.int option
```

`toIntInf v` projects `Integer i` to `SOME i`, else `NONE`.

### <a name="val-tobitstring"></a>`toBitString`

```sml
val toBitString : value -> bit_string option
```

`toBitString v` projects `BitString bs` to `SOME bs`, else `NONE`.

### <a name="val-tooctetstring"></a>`toOctetString`

```sml
val toOctetString : value -> Word8Vector.vector option
```

`toOctetString v` projects `OctetString bv` to `SOME bv`, else `NONE`.

### <a name="val-tooid"></a>`toOid`

```sml
val toOid : value -> Asn1Oid.oid option
```

`toOid v` projects `Oid o` to `SOME o`, else `NONE`.

### <a name="val-tostringval"></a>`toStringVal`

```sml
val toStringVal : value -> string option
```

`toStringVal v` projects any textual string value to `SOME s`, else `NONE`.

### <a name="val-tosequence"></a>`toSequence`

```sml
val toSequence : value -> value list option
```

`toSequence v` projects `Sequence vs` to `SOME vs`, else `NONE`.

### <a name="val-toset"></a>`toSet`

```sml
val toSet : value -> value list option
```

`toSet v` projects `Set vs` to `SOME vs`, else `NONE`.

---

<sub>Generated by runedoc from lib/asn1/asn1\_sig.sml; do not edit.</sub>
