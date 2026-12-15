# signature ASN1_CODEC

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_codec\_sig.sml](../../../../lib/asn1/asn1_codec_sig.sml) |

## Synopsis

```sml
signature ASN1_CODEC
structure Asn1Codec :> ASN1_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Codec`](../str/Asn1Codec.md) |  | [lib/asn1/asn1\_codec.sml](../../../../lib/asn1/asn1_codec.sml) |

Schema-driven multi-transfer-syntax encoder, decoder, and transcoder
implementing ITU-T X.690 (DER/BER/CER), X.696 (OER/COER), X.691
(UPER/CUPER/APER/CAPER), X.693 (XER/CXER over `lib/xml`), and X.697
(JER over `lib/json`) over a compiled [`Asn1Schema.schema`](../sig/ASN1_SCHEMA.md#type-schema).

## Contents

[Generic Rule-Parameterized Decode and Encode](#generic-rule-parameterized-decode-and-encode) &middot;
[Explicit Transfer-Syntax Shortcuts](#explicit-transfer-syntax-shortcuts) &middot;
[ITU-T X.693 XER / CXER (\`lib/xml\` Bridge)](#itu-t-x693-xer--cxer-libxml-bridge) &middot;
[ITU-T X.697 JER (\`lib/json\` Bridge)](#itu-t-x697-jer-libjson-bridge) &middot;
[Cross-Syntax Transcoding, Value Notation and Equality](#cross-syntax-transcoding-value-notation-and-equality)

## Interface

<pre>
signature ASN1_CODEC =
sig
  datatype <a href="#type-typed_value">typed_value</a> =
      <a href="#con-vbool">VBool</a> of bool
    | <a href="#con-vint">VInt</a> of IntInf.int
    | <a href="#con-venum">VEnum</a> of {<a href="#fld-venum.name">name</a> : string option, <a href="#fld-venum.value">value</a> : IntInf.int}
    | <a href="#con-vbitstring">VBitString</a> of Asn1.bit_string
    | <a href="#con-voctetstring">VOctetString</a> of Word8Vector.vector
    | <a href="#con-vnull">VNull</a>
    | <a href="#con-void">VOid</a> of Asn1Oid.oid
    | <a href="#con-vreloid">VRelOid</a> of Asn1Oid.rel_oid
    | <a href="#con-vreal">VReal</a> of Asn1.real_val
    | <a href="#con-vstring">VString</a> of string
    | <a href="#con-vrawstring">VRawString</a> of Word8Vector.vector
    | <a href="#con-vutctime">VUtcTime</a> of Asn1Time.utc_time
    | <a href="#con-vgeneralizedtime">VGeneralizedTime</a> of Asn1Time.generalized_time
    | <a href="#con-vdate">VDate</a> of CivilDate.t
    | <a href="#con-vtimeofday">VTimeOfDay</a> of TimeOfDay.t
    | <a href="#con-vdatetime">VDateTime</a> of DateTime.plain
    | <a href="#con-vduration">VDuration</a> of DateTime.duration
    | <a href="#con-vsequence">VSequence</a> of {<a href="#fld-vsequence.fields">fields</a> : (string * typed_value) list, <a href="#fld-vsequence.unknownextensions">unknownExtensions</a> : Word8Vector.vector list}
    | <a href="#con-vset">VSet</a> of {<a href="#fld-vset.fields">fields</a> : (string * typed_value) list, <a href="#fld-vset.unknownextensions">unknownExtensions</a> : Word8Vector.vector list}
    | <a href="#con-vsequenceof">VSequenceOf</a> of typed_value list
    | <a href="#con-vsetof">VSetOf</a> of typed_value list
    | <a href="#con-vchoice">VChoice</a> of {<a href="#fld-vchoice.alternative">alternative</a> : string, <a href="#fld-vchoice.value">value</a> : typed_value}
    | <a href="#con-vopen">VOpen</a> of {<a href="#fld-vopen.resolved">resolved</a> : typed_value option, <a href="#fld-vopen.raw">raw</a> : Word8Vector.vector}
  type <a href="#type-target">target</a> = {
    <a href="#fld-target.schema">schema</a> : Asn1Schema.schema,
    <a href="#fld-target.typename">typeName</a> : string
  }
  val <a href="#val-decode">decode</a> : Asn1Config.config -&gt; target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encode">encode</a> : Asn1Config.config -&gt; target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodeder">decodeDer</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodeder">encodeDer</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodeber">decodeBer</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodeber">encodeBer</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodecer">decodeCer</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodecer">encodeCer</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodeoer">decodeOer</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodeoer">encodeOer</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodecoer">decodeCoer</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodecoer">encodeCoer</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodeuper">decodeUper</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodeuper">encodeUper</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodecuper">decodeCuper</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodecuper">encodeCuper</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodeaper">decodeAper</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodeaper">encodeAper</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-decodecaper">decodeCaper</a> : target -&gt; Word8Vector.vector -&gt; typed_value
  val <a href="#val-encodecaper">encodeCaper</a> : target -&gt; typed_value -&gt; Word8Vector.vector
  val <a href="#val-toxml">toXml</a> : target -&gt; typed_value -&gt; Xml.document
  val <a href="#val-tocanonicalxml">toCanonicalXml</a> : target -&gt; typed_value -&gt; Xml.document
  val <a href="#val-fromxml">fromXml</a> : target -&gt; Xml.document -&gt; typed_value
  val <a href="#val-tojson">toJson</a> : target -&gt; typed_value -&gt; Json.value
  val <a href="#val-fromjson">fromJson</a> : target -&gt; Json.value -&gt; typed_value
  val <a href="#val-transcode">transcode</a> : {
    <a href="#fld-transcode.target">target</a> : target,
    <a href="#fld-transcode.from">from</a> : Asn1Config.config,
    <a href="#fld-transcode.to">to</a> : Asn1Config.config,
    <a href="#fld-transcode.bytes">bytes</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-tovaluenotation">toValueNotation</a> : Asn1Config.emit_config -&gt; target -&gt; typed_value -&gt; string
  val <a href="#val-parsevaluenotation">parseValueNotation</a> : target -&gt; string -&gt; typed_value
  val <a href="#val-equal">equal</a> : typed_value * typed_value -&gt; bool
end
</pre>

### <a name="type-typed_value"></a>`typed_value`

```sml
datatype typed_value =
    VBool of bool
  | VInt of IntInf.int
  | VEnum of {name : string option, value : IntInf.int}
  | VBitString of Asn1.bit_string
  | VOctetString of Word8Vector.vector
  | VNull
  | VOid of Asn1Oid.oid
  | VRelOid of Asn1Oid.rel_oid
  | VReal of Asn1.real_val
  | VString of string
  | VRawString of Word8Vector.vector
  | VUtcTime of Asn1Time.utc_time
  | VGeneralizedTime of Asn1Time.generalized_time
  | VDate of CivilDate.t
  | VTimeOfDay of TimeOfDay.t
  | VDateTime of DateTime.plain
  | VDuration of DateTime.duration
  | VSequence of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
  | VSet of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
  | VSequenceOf of typed_value list
  | VSetOf of typed_value list
  | VChoice of {alternative : string, value : typed_value}
  | VOpen of {resolved : typed_value option, raw : Word8Vector.vector}
```

Schema-resolved typed ASN.1 value carrying field names, chosen `CHOICE`
alternative names, enum/bit names, and preserved unknown extensions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vbool"></a>`VBool` | `bool` |  |
| <a name="con-vint"></a>`VInt` | `IntInf.int` |  |
| <a name="con-venum"></a>`VEnum` | `{name : string option, value : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-venum.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-venum.value"></a>`value` | `IntInf.int` |  |
| <a name="con-vbitstring"></a>`VBitString` | `Asn1.bit_string` |  |
| <a name="con-voctetstring"></a>`VOctetString` | `Word8Vector.vector` |  |
| <a name="con-vnull"></a>`VNull` |  |  |
| <a name="con-void"></a>`VOid` | `Asn1Oid.oid` |  |
| <a name="con-vreloid"></a>`VRelOid` | `Asn1Oid.rel_oid` |  |
| <a name="con-vreal"></a>`VReal` | `Asn1.real_val` |  |
| <a name="con-vstring"></a>`VString` | `string` |  |
| <a name="con-vrawstring"></a>`VRawString` | `Word8Vector.vector` |  |
| <a name="con-vutctime"></a>`VUtcTime` | `Asn1Time.utc_time` |  |
| <a name="con-vgeneralizedtime"></a>`VGeneralizedTime` | `Asn1Time.generalized_time` |  |
| <a name="con-vdate"></a>`VDate` | `CivilDate.t` |  |
| <a name="con-vtimeofday"></a>`VTimeOfDay` | `TimeOfDay.t` |  |
| <a name="con-vdatetime"></a>`VDateTime` | `DateTime.plain` |  |
| <a name="con-vduration"></a>`VDuration` | `DateTime.duration` |  |
| <a name="con-vsequence"></a>`VSequence` | `{fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vsequence.fields"></a>`fields` | `(string * typed_value) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vsequence.unknownextensions"></a>`unknownExtensions` | `Word8Vector.vector list` |  |
| <a name="con-vset"></a>`VSet` | `{fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vset.fields"></a>`fields` | `(string * typed_value) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vset.unknownextensions"></a>`unknownExtensions` | `Word8Vector.vector list` |  |
| <a name="con-vsequenceof"></a>`VSequenceOf` | `typed_value list` |  |
| <a name="con-vsetof"></a>`VSetOf` | `typed_value list` |  |
| <a name="con-vchoice"></a>`VChoice` | `{alternative : string, value : typed_value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vchoice.alternative"></a>`alternative` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vchoice.value"></a>`value` | `typed_value` |  |
| <a name="con-vopen"></a>`VOpen` | `{resolved : typed_value option, raw : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vopen.resolved"></a>`resolved` | `typed_value option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vopen.raw"></a>`raw` | `Word8Vector.vector` |  |

### <a name="type-target"></a>`target`

```sml
type target = {
  schema : Asn1Schema.schema,
  typeName : string
}
```

Target selector pairing a compiled schema with a root type name
(`"TypeName"` or `"ModuleName.TypeName"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-target.schema"></a>`schema` | `Asn1Schema.schema` |  |
| <a name="fld-target.typename"></a>`typeName` | `string` |  |

## Generic Rule-Parameterized Decode and Encode

### <a name="val-decode"></a>`decode`

```sml
val decode : Asn1Config.config -> target -> Word8Vector.vector -> typed_value
```

`decode cfg target bytes` decodes `bytes` using `Asn1Config.rule cfg` into [`typed_value`](#type-typed_value).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on malformed wire bytes or schema mismatch.

### <a name="val-encode"></a>`encode`

```sml
val encode : Asn1Config.config -> target -> typed_value -> Word8Vector.vector
```

`encode cfg target v` encodes `v` under `Asn1Config.rule cfg`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on schema or constraint violation.

## Explicit Transfer-Syntax Shortcuts

### <a name="val-decodeder"></a>`decodeDer`

```sml
val decodeDer : target -> Word8Vector.vector -> typed_value
```

`decodeDer target bytes` decodes strict DER against `target`.

### <a name="val-encodeder"></a>`encodeDer`

```sml
val encodeDer : target -> typed_value -> Word8Vector.vector
```

`encodeDer target v` encodes `v` as strict canonical DER against `target`.

### <a name="val-decodeber"></a>`decodeBer`

```sml
val decodeBer : target -> Word8Vector.vector -> typed_value
```

`decodeBer target bytes` decodes BER against `target`.

### <a name="val-encodeber"></a>`encodeBer`

```sml
val encodeBer : target -> typed_value -> Word8Vector.vector
```

`encodeBer target v` encodes `v` as BER against `target`.

### <a name="val-decodecer"></a>`decodeCer`

```sml
val decodeCer : target -> Word8Vector.vector -> typed_value
```

`decodeCer target bytes` decodes strict CER against `target`.

### <a name="val-encodecer"></a>`encodeCer`

```sml
val encodeCer : target -> typed_value -> Word8Vector.vector
```

`encodeCer target v` encodes `v` as strict CER against `target`.

### <a name="val-decodeoer"></a>`decodeOer`

```sml
val decodeOer : target -> Word8Vector.vector -> typed_value
```

`decodeOer target bytes` decodes ITU-T X.696 Basic OER against `target`.

### <a name="val-encodeoer"></a>`encodeOer`

```sml
val encodeOer : target -> typed_value -> Word8Vector.vector
```

`encodeOer target v` encodes `v` as ITU-T X.696 Basic OER.

### <a name="val-decodecoer"></a>`decodeCoer`

```sml
val decodeCoer : target -> Word8Vector.vector -> typed_value
```

`decodeCoer target bytes` decodes ITU-T X.696 Canonical OER against `target`.

### <a name="val-encodecoer"></a>`encodeCoer`

```sml
val encodeCoer : target -> typed_value -> Word8Vector.vector
```

`encodeCoer target v` encodes `v` as ITU-T X.696 Canonical OER.

### <a name="val-decodeuper"></a>`decodeUper`

```sml
val decodeUper : target -> Word8Vector.vector -> typed_value
```

`decodeUper target bytes` decodes ITU-T X.691 Basic Unaligned PER against `target`.

### <a name="val-encodeuper"></a>`encodeUper`

```sml
val encodeUper : target -> typed_value -> Word8Vector.vector
```

`encodeUper target v` encodes `v` as ITU-T X.691 Basic Unaligned PER.

### <a name="val-decodecuper"></a>`decodeCuper`

```sml
val decodeCuper : target -> Word8Vector.vector -> typed_value
```

`decodeCuper target bytes` decodes ITU-T X.691 Canonical Unaligned PER.

### <a name="val-encodecuper"></a>`encodeCuper`

```sml
val encodeCuper : target -> typed_value -> Word8Vector.vector
```

`encodeCuper target v` encodes `v` as ITU-T X.691 Canonical Unaligned PER.

### <a name="val-decodeaper"></a>`decodeAper`

```sml
val decodeAper : target -> Word8Vector.vector -> typed_value
```

`decodeAper target bytes` decodes ITU-T X.691 Basic Aligned PER.

### <a name="val-encodeaper"></a>`encodeAper`

```sml
val encodeAper : target -> typed_value -> Word8Vector.vector
```

`encodeAper target v` encodes `v` as ITU-T X.691 Basic Aligned PER.

### <a name="val-decodecaper"></a>`decodeCaper`

```sml
val decodeCaper : target -> Word8Vector.vector -> typed_value
```

`decodeCaper target bytes` decodes ITU-T X.691 Canonical Aligned PER.

### <a name="val-encodecaper"></a>`encodeCaper`

```sml
val encodeCaper : target -> typed_value -> Word8Vector.vector
```

`encodeCaper target v` encodes `v` as ITU-T X.691 Canonical Aligned PER.

## ITU-T X.693 XER / CXER (\`lib/xml\` Bridge)

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : target -> typed_value -> Xml.document
```

`toXml target v` encodes `v` into an ITU-T X.693 XER [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-tocanonicalxml"></a>`toCanonicalXml`

```sml
val toCanonicalXml : target -> typed_value -> Xml.document
```

`toCanonicalXml target v` encodes `v` into an ITU-T X.693 CXER [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-fromxml"></a>`fromXml`

```sml
val fromXml : target -> Xml.document -> typed_value
```

`fromXml target doc` decodes an XER/CXER [`Xml.document`](../../xml/sig/XML.md#type-document) into [`typed_value`](#type-typed_value).

## ITU-T X.697 JER (\`lib/json\` Bridge)

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : target -> typed_value -> Json.value
```

`toJson target v` encodes `v` into an ITU-T X.697 JER [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : target -> Json.value -> typed_value
```

`fromJson target j` decodes a JER [`Json.value`](../../json/sig/JSON.md#type-value) into [`typed_value`](#type-typed_value).

## Cross-Syntax Transcoding, Value Notation and Equality

### <a name="val-transcode"></a>`transcode`

```sml
val transcode : {
  target : target,
  from : Asn1Config.config,
  to : Asn1Config.config,
  bytes : Word8Vector.vector
} -> Word8Vector.vector
```

`transcode {target, from, to, bytes}` decodes `bytes` under `from` and
re-encodes under `to` across any pair of transfer syntaxes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transcode.target"></a>`target` | `target` |  |
| <a name="fld-transcode.from"></a>`from` | `Asn1Config.config` |  |
| <a name="fld-transcode.to"></a>`to` | `Asn1Config.config` |  |
| <a name="fld-transcode.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-tovaluenotation"></a>`toValueNotation`

```sml
val toValueNotation : Asn1Config.emit_config -> target -> typed_value -> string
```

`toValueNotation emit target v` renders `v` as labeled ITU-T X.680 Value Notation.

### <a name="val-parsevaluenotation"></a>`parseValueNotation`

```sml
val parseValueNotation : target -> string -> typed_value
```

`parseValueNotation target text` parses labeled X.680 Value Notation using `target`.

### <a name="val-equal"></a>`equal`

```sml
val equal : typed_value * typed_value -> bool
```

`equal (a, b)` tests deterministic structural equality of [`typed_value`](#type-typed_value).

---

<sub>Generated by runedoc from lib/asn1/asn1\_codec\_sig.sml; do not edit.</sub>
