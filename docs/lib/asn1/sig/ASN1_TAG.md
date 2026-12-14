# signature ASN1_TAG

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_TAG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_tag\_sig.sml](../../../../lib/asn1/asn1_tag_sig.sml) |

## Synopsis

```sml
signature ASN1_TAG
structure Asn1Tag :> ASN1_TAG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Tag`](../str/Asn1Tag.md) |  | [lib/asn1/asn1\_tag.sml](../../../../lib/asn1/asn1_tag.sml) |

ASN.1 tag classes, universal tag constants (ITU-T X.680 Table 1), canonical
DER/PER tag ordering, and ITU-T X.690 short/long tag wire encoding.

## Interface

<pre>
signature ASN1_TAG =
sig
  datatype <a href="#type-tag_class">tag_class</a> =
      <a href="#con-universal">Universal</a>
    | <a href="#con-application">Application</a>
    | <a href="#con-context">Context</a>
    | <a href="#con-private">Private</a>
  datatype <a href="#type-tag_mode">tag_mode</a> = <a href="#con-explicit">Explicit</a> | <a href="#con-implicit">Implicit</a>
  type <a href="#type-tag">tag</a> = {
    <a href="#fld-tag.tagclass">tagClass</a> : tag_class,
    <a href="#fld-tag.constructed">constructed</a> : bool,
    <a href="#fld-tag.number">number</a> : IntInf.int
  }
  val <a href="#val-make">make</a> : tag_class * bool * int -&gt; tag
  val <a href="#val-makeinf">makeInf</a> : tag_class * bool * IntInf.int -&gt; tag
  val <a href="#val-context">context</a> : bool * int -&gt; tag
  val <a href="#val-application">application</a> : bool * int -&gt; tag
  val <a href="#val-privatetag">privateTag</a> : bool * int -&gt; tag
  val <a href="#val-booltag">boolTag</a> : tag
  val <a href="#val-integertag">integerTag</a> : tag
  val <a href="#val-bitstringtag">bitStringTag</a> : tag
  val <a href="#val-octetstringtag">octetStringTag</a> : tag
  val <a href="#val-nulltag">nullTag</a> : tag
  val <a href="#val-oidtag">oidTag</a> : tag
  val <a href="#val-objectdescriptortag">objectDescriptorTag</a> : tag
  val <a href="#val-externaltag">externalTag</a> : tag
  val <a href="#val-realtag">realTag</a> : tag
  val <a href="#val-enumeratedtag">enumeratedTag</a> : tag
  val <a href="#val-embeddedpdvtag">embeddedPdvTag</a> : tag
  val <a href="#val-utf8stringtag">utf8StringTag</a> : tag
  val <a href="#val-reloidtag">relOidTag</a> : tag
  val <a href="#val-timetag">timeTag</a> : tag
  val <a href="#val-sequencetag">sequenceTag</a> : tag
  val <a href="#val-settag">setTag</a> : tag
  val <a href="#val-numericstringtag">numericStringTag</a> : tag
  val <a href="#val-printablestringtag">printableStringTag</a> : tag
  val <a href="#val-teletexstringtag">teletexStringTag</a> : tag
  val <a href="#val-videotexstringtag">videotexStringTag</a> : tag
  val <a href="#val-ia5stringtag">ia5StringTag</a> : tag
  val <a href="#val-utctimetag">utcTimeTag</a> : tag
  val <a href="#val-generalizedtimetag">generalizedTimeTag</a> : tag
  val <a href="#val-graphicstringtag">graphicStringTag</a> : tag
  val <a href="#val-visiblestringtag">visibleStringTag</a> : tag
  val <a href="#val-generalstringtag">generalStringTag</a> : tag
  val <a href="#val-universalstringtag">universalStringTag</a> : tag
  val <a href="#val-characterstringtag">characterStringTag</a> : tag
  val <a href="#val-bmpstringtag">bmpStringTag</a> : tag
  val <a href="#val-datetag">dateTag</a> : tag
  val <a href="#val-timeofdaytag">timeOfDayTag</a> : tag
  val <a href="#val-datetimetag">dateTimeTag</a> : tag
  val <a href="#val-durationtag">durationTag</a> : tag
  val <a href="#val-sameidentity">sameIdentity</a> : tag * tag -&gt; bool
  val <a href="#val-equal">equal</a> : tag * tag -&gt; bool
  val <a href="#val-comparecanonical">compareCanonical</a> : tag * tag -&gt; order
  val <a href="#val-encodetag">encodeTag</a> : tag -&gt; Word8Vector.vector
  val <a href="#val-decodetag">decodeTag</a> : Word8Vector.vector * int -&gt; tag * int
  val <a href="#val-tostring">toString</a> : tag -&gt; string
end
</pre>

### <a name="type-tag_class"></a>`tag_class`

```sml
datatype tag_class =
    Universal
  | Application
  | Context
  | Private
```

The four ITU-T X.680 tag classes in canonical DER/PER order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-universal"></a>`Universal` |  | Bits 8..7 = 00 |
| <a name="con-application"></a>`Application` |  | Bits 8..7 = 01 |
| <a name="con-context"></a>`Context` |  | Bits 8..7 = 10 |
| <a name="con-private"></a>`Private` |  | Bits 8..7 = 11 |

### <a name="type-tag_mode"></a>`tag_mode`

```sml
datatype tag_mode = Explicit | Implicit
```

Tagging mode in ASN.1 type definitions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-explicit"></a>`Explicit` |  |  |
| <a name="con-implicit"></a>`Implicit` |  |  |

### <a name="type-tag"></a>`tag`

```sml
type tag = {
  tagClass : tag_class,
  constructed : bool,
  number : IntInf.int
}
```

An ASN.1 tag identifying class, constructed bit, and arbitrary non-negative number.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tag.tagclass"></a>`tagClass` | `tag_class` |  |
| <a name="fld-tag.constructed"></a>`constructed` | `bool` |  |
| <a name="fld-tag.number"></a>`number` | `IntInf.int` |  |

### <a name="val-make"></a>`make`

```sml
val make : tag_class * bool * int -> tag
```

`make (cls, constructed, n)` constructs a tag after verifying `n >= 0`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Tag`) if `n < 0`.

### <a name="val-makeinf"></a>`makeInf`

```sml
val makeInf : tag_class * bool * IntInf.int -> tag
```

`makeInf (cls, constructed, n)` constructs a tag with arbitrary-precision `n >= 0`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Tag`) if `n < 0`.

### <a name="val-context"></a>`context`

```sml
val context : bool * int -> tag
```

`context (constructed, n)` builds a context-specific tag `[n]`.

### <a name="val-application"></a>`application`

```sml
val application : bool * int -> tag
```

`application (constructed, n)` builds an application tag `[APPLICATION n]`.

### <a name="val-privatetag"></a>`privateTag`

```sml
val privateTag : bool * int -> tag
```

`privateTag (constructed, n)` builds a private tag `[PRIVATE n]`.

### <a name="val-booltag"></a>`boolTag`

```sml
val boolTag : tag
```

Universal tag 1 (`BOOLEAN`, primitive).

### <a name="val-integertag"></a>`integerTag`

```sml
val integerTag : tag
```

Universal tag 2 ([`INTEGER`](../../basis/sig/INTEGER.md), primitive).

### <a name="val-bitstringtag"></a>`bitStringTag`

```sml
val bitStringTag : tag
```

Universal tag 3 (`BIT STRING`, primitive).

### <a name="val-octetstringtag"></a>`octetStringTag`

```sml
val octetStringTag : tag
```

Universal tag 4 (`OCTET STRING`, primitive).

### <a name="val-nulltag"></a>`nullTag`

```sml
val nullTag : tag
```

Universal tag 5 (`NULL`, primitive).

### <a name="val-oidtag"></a>`oidTag`

```sml
val oidTag : tag
```

Universal tag 6 (`OBJECT IDENTIFIER`, primitive).

### <a name="val-objectdescriptortag"></a>`objectDescriptorTag`

```sml
val objectDescriptorTag : tag
```

Universal tag 7 (`ObjectDescriptor`, primitive).

### <a name="val-externaltag"></a>`externalTag`

```sml
val externalTag : tag
```

Universal tag 8 (`EXTERNAL`, constructed).

### <a name="val-realtag"></a>`realTag`

```sml
val realTag : tag
```

Universal tag 9 ([`REAL`](../../basis/sig/REAL.md), primitive).

### <a name="val-enumeratedtag"></a>`enumeratedTag`

```sml
val enumeratedTag : tag
```

Universal tag 10 (`ENUMERATED`, primitive).

### <a name="val-embeddedpdvtag"></a>`embeddedPdvTag`

```sml
val embeddedPdvTag : tag
```

Universal tag 11 (`EMBEDDED PDV`, constructed).

### <a name="val-utf8stringtag"></a>`utf8StringTag`

```sml
val utf8StringTag : tag
```

Universal tag 12 (`UTF8String`, primitive).

### <a name="val-reloidtag"></a>`relOidTag`

```sml
val relOidTag : tag
```

Universal tag 13 (`RELATIVE-OID`, primitive).

### <a name="val-timetag"></a>`timeTag`

```sml
val timeTag : tag
```

Universal tag 14 ([`TIME`](../../basis/sig/TIME.md), primitive).

### <a name="val-sequencetag"></a>`sequenceTag`

```sml
val sequenceTag : tag
```

Universal tag 16 (`SEQUENCE` / `SEQUENCE OF`, constructed).

### <a name="val-settag"></a>`setTag`

```sml
val setTag : tag
```

Universal tag 17 (`SET` / `SET OF`, constructed).

### <a name="val-numericstringtag"></a>`numericStringTag`

```sml
val numericStringTag : tag
```

Universal tag 18 (`NumericString`, primitive).

### <a name="val-printablestringtag"></a>`printableStringTag`

```sml
val printableStringTag : tag
```

Universal tag 19 (`PrintableString`, primitive).

### <a name="val-teletexstringtag"></a>`teletexStringTag`

```sml
val teletexStringTag : tag
```

Universal tag 20 (`TeletexString` / `T61String`, primitive).

### <a name="val-videotexstringtag"></a>`videotexStringTag`

```sml
val videotexStringTag : tag
```

Universal tag 21 (`VideotexString`, primitive).

### <a name="val-ia5stringtag"></a>`ia5StringTag`

```sml
val ia5StringTag : tag
```

Universal tag 22 (`IA5String`, primitive).

### <a name="val-utctimetag"></a>`utcTimeTag`

```sml
val utcTimeTag : tag
```

Universal tag 23 (`UTCTime`, primitive).

### <a name="val-generalizedtimetag"></a>`generalizedTimeTag`

```sml
val generalizedTimeTag : tag
```

Universal tag 24 (`GeneralizedTime`, primitive).

### <a name="val-graphicstringtag"></a>`graphicStringTag`

```sml
val graphicStringTag : tag
```

Universal tag 25 (`GraphicString`, primitive).

### <a name="val-visiblestringtag"></a>`visibleStringTag`

```sml
val visibleStringTag : tag
```

Universal tag 26 (`VisibleString` / `ISO646String`, primitive).

### <a name="val-generalstringtag"></a>`generalStringTag`

```sml
val generalStringTag : tag
```

Universal tag 27 (`GeneralString`, primitive).

### <a name="val-universalstringtag"></a>`universalStringTag`

```sml
val universalStringTag : tag
```

Universal tag 28 (`UniversalString`, primitive).

### <a name="val-characterstringtag"></a>`characterStringTag`

```sml
val characterStringTag : tag
```

Universal tag 29 (`CHARACTER STRING`, constructed).

### <a name="val-bmpstringtag"></a>`bmpStringTag`

```sml
val bmpStringTag : tag
```

Universal tag 30 (`BMPString`, primitive).

### <a name="val-datetag"></a>`dateTag`

```sml
val dateTag : tag
```

Universal tag 31 ([`DATE`](../../basis/sig/DATE.md), primitive).

### <a name="val-timeofdaytag"></a>`timeOfDayTag`

```sml
val timeOfDayTag : tag
```

Universal tag 32 (`TIME-OF-DAY`, primitive).

### <a name="val-datetimetag"></a>`dateTimeTag`

```sml
val dateTimeTag : tag
```

Universal tag 33 (`DATE-TIME`, primitive).

### <a name="val-durationtag"></a>`durationTag`

```sml
val durationTag : tag
```

Universal tag 34 (`DURATION`, primitive).

### <a name="val-sameidentity"></a>`sameIdentity`

```sml
val sameIdentity : tag * tag -> bool
```

`sameIdentity (a, b)` tests equality of `(tagClass, number)` ignoring `constructed`.

### <a name="val-equal"></a>`equal`

```sml
val equal : tag * tag -> bool
```

`equal (a, b)` tests exact equality of class, constructed bit, and number.

### <a name="val-comparecanonical"></a>`compareCanonical`

```sml
val compareCanonical : tag * tag -> order
```

`compareCanonical (a, b)` orders tags per X.690 section 6.4 / 11.5:
`Universal < Application < Context < Private`, then ascending `number`.

### <a name="val-encodetag"></a>`encodeTag`

```sml
val encodeTag : tag -> Word8Vector.vector
```

`encodeTag t` encodes `t` in minimal ITU-T X.690 short or long form.

**Example** `Word8Vector.sub (Asn1Tag.encodeTag Asn1Tag.sequenceTag, 0) = 0wx30`

### <a name="val-decodetag"></a>`decodeTag`

```sml
val decodeTag : Word8Vector.vector * int -> tag * int
```

`decodeTag (bytes, offset)` decodes an X.690 tag starting at `offset`,
returning `(tag, nextOffset)`. Rejects non-minimal long forms and leading `0x80`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Tag`) on truncation or invalid tag octets.

### <a name="val-tostring"></a>`toString`

```sml
val toString : tag -> string
```

`toString t` formats `t` for diagnostics (for example `"UNIVERSAL 16 (SEQUENCE)"`
or `"[0] CONSTRUCTED"`).

---

<sub>Generated by runedoc from lib/asn1/asn1\_tag\_sig.sml; do not edit.</sub>
