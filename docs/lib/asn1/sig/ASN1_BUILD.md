# signature ASN1_BUILD

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_build\_sig.sml](../../../../lib/asn1/asn1_build_sig.sml) |

## Synopsis

```sml
signature ASN1_BUILD
structure Asn1Build :> ASN1_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Build`](../str/Asn1Build.md) |  | [lib/asn1/asn1\_build.sml](../../../../lib/asn1/asn1_build.sml) |

Eagerly validating SML '97 combinators for building ASN.1 values and PEM blocks.

Supports canonical DER collections, named bit strings, validated restricted
character strings, tagged wrappers, and RFC 7468 PEM blocks.

## Interface

<pre>
signature ASN1_BUILD =
sig
  val <a href="#val-bool">bool</a> : bool -&gt; Asn1.value
  val <a href="#val-int">int</a> : int -&gt; Asn1.value
  val <a href="#val-intinf">intInf</a> : IntInf.int -&gt; Asn1.value
  val <a href="#val-enumerated">enumerated</a> : int -&gt; Asn1.value
  val <a href="#val-null">null</a> : Asn1.value
  val <a href="#val-octetstring">octetString</a> : Word8Vector.vector -&gt; Asn1.value
  val <a href="#val-octetstringfromascii">octetStringFromAscii</a> : string -&gt; Asn1.value
  val <a href="#val-real">real</a> : real -&gt; Asn1.value
  val <a href="#val-oid">oid</a> : int list -&gt; Asn1.value
  val <a href="#val-oidfromstring">oidFromString</a> : string -&gt; Asn1.value
  val <a href="#val-reloid">relOid</a> : int list -&gt; Asn1.value
  val <a href="#val-bitstring">bitString</a> : Word8Vector.vector * int -&gt; Asn1.value
  val <a href="#val-bitstringfrombools">bitStringFromBools</a> : bool list -&gt; Asn1.value
  val <a href="#val-namedbits">namedBits</a> : bool list -&gt; Asn1.value
  val <a href="#val-utf8string">utf8String</a> : string -&gt; Asn1.value
  val <a href="#val-printablestring">printableString</a> : string -&gt; Asn1.value
  val <a href="#val-numericstring">numericString</a> : string -&gt; Asn1.value
  val <a href="#val-ia5string">ia5String</a> : string -&gt; Asn1.value
  val <a href="#val-visiblestring">visibleString</a> : string -&gt; Asn1.value
  val <a href="#val-bmpstring">bmpString</a> : string -&gt; Asn1.value
  val <a href="#val-universalstring">universalString</a> : string -&gt; Asn1.value
  val <a href="#val-utctime">utcTime</a> : DateTime.instant -&gt; Asn1.value
  val <a href="#val-generalizedtime">generalizedTime</a> : DateTime.instant -&gt; Asn1.value
  val <a href="#val-date">date</a> : CivilDate.t -&gt; Asn1.value
  val <a href="#val-timeofday">timeOfDay</a> : TimeOfDay.t -&gt; Asn1.value
  val <a href="#val-datetime">dateTime</a> : DateTime.plain -&gt; Asn1.value
  val <a href="#val-duration">duration</a> : DateTime.duration -&gt; Asn1.value
  val <a href="#val-sequence">sequence</a> : Asn1.value list -&gt; Asn1.value
  val <a href="#val-set">set</a> : Asn1.value list -&gt; Asn1.value
  val <a href="#val-setofder">setOfDer</a> : Asn1.value list -&gt; Asn1.value
  val <a href="#val-explicit">explicit</a> : Asn1Tag.tag_class * int * Asn1.value -&gt; Asn1.value
  val <a href="#val-implicit">implicit</a> : Asn1Tag.tag_class * int * Asn1.value -&gt; Asn1.value
  val <a href="#val-contextexplicit">contextExplicit</a> : int * Asn1.value -&gt; Asn1.value
  val <a href="#val-contextimplicit">contextImplicit</a> : int * Asn1.value -&gt; Asn1.value
  val <a href="#val-opt">opt</a> : Asn1.value option -&gt; Asn1.value list
  val <a href="#val-pem">pem</a> : {<a href="#fld-pem.label">label</a> : string, <a href="#fld-pem.der">der</a> : Word8Vector.vector} -&gt; Asn1.pem_block
end
</pre>

### <a name="val-bool"></a>`bool`

```sml
val bool : bool -> Asn1.value
```

`bool b` constructs `Asn1.Bool b`.

### <a name="val-int"></a>`int`

```sml
val int : int -> Asn1.value
```

`int n` constructs `Asn1.Integer (IntInf.fromInt n)`.

**Example** `Asn1.toInt (Asn1Build.int 42) = SOME 42`

### <a name="val-intinf"></a>`intInf`

```sml
val intInf : IntInf.int -> Asn1.value
```

`intInf n` constructs `Asn1.Integer n`.

### <a name="val-enumerated"></a>`enumerated`

```sml
val enumerated : int -> Asn1.value
```

`enumerated n` constructs `Asn1.Enumerated (IntInf.fromInt n)`.

### <a name="val-null"></a>`null`

```sml
val null : Asn1.value
```

The ASN.1 `NULL` value.

### <a name="val-octetstring"></a>`octetString`

```sml
val octetString : Word8Vector.vector -> Asn1.value
```

`octetString bv` constructs `Asn1.OctetString bv`.

### <a name="val-octetstringfromascii"></a>`octetStringFromAscii`

```sml
val octetStringFromAscii : string -> Asn1.value
```

`octetStringFromAscii s` wraps the raw bytes of `s` as an `OctetString`.

### <a name="val-real"></a>`real`

```sml
val real : real -> Asn1.value
```

`real x` converts IEEE-754 `x` to canonical base-2 [`Asn1.Real`](../sig/ASN1.md#con-real).

### <a name="val-oid"></a>`oid`

```sml
val oid : int list -> Asn1.value
```

`oid arcs` validates `arcs` and builds [`Asn1.Oid`](../sig/ASN1.md#con-oid).

### <a name="val-oidfromstring"></a>`oidFromString`

```sml
val oidFromString : string -> Asn1.value
```

`oidFromString s` parses dotted or brace OID text into [`Asn1.Oid`](../sig/ASN1.md#con-oid).

### <a name="val-reloid"></a>`relOid`

```sml
val relOid : int list -> Asn1.value
```

`relOid arcs` validates `arcs` and builds [`Asn1.RelOid`](../sig/ASN1.md#con-reloid).

### <a name="val-bitstring"></a>`bitString`

```sml
val bitString : Word8Vector.vector * int -> Asn1.value
```

`bitString (bytes, unusedBits)` validates `0 <= unusedBits <= 7`, non-empty
when `unusedBits > 0`, and zeroed trailing unused bits.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid `unusedBits` or non-zero pad bits.

### <a name="val-bitstringfrombools"></a>`bitStringFromBools`

```sml
val bitStringFromBools : bool list -> Asn1.value
```

`bitStringFromBools bits` packs MSB-first boolean flags into a canonical `BitString`.

### <a name="val-namedbits"></a>`namedBits`

```sml
val namedBits : bool list -> Asn1.value
```

`namedBits bits` encodes a DER `NamedBitList`, stripping trailing `false` bits.

### <a name="val-utf8string"></a>`utf8String`

```sml
val utf8String : string -> Asn1.value
```

`utf8String s` validates UTF-8 and builds `Asn1.Utf8String s`.

### <a name="val-printablestring"></a>`printableString`

```sml
val printableString : string -> Asn1.value
```

`printableString s` validates PrintableString charset and builds `Asn1.PrintableString s`.

### <a name="val-numericstring"></a>`numericString`

```sml
val numericString : string -> Asn1.value
```

`numericString s` validates NumericString charset and builds `Asn1.NumericString s`.

### <a name="val-ia5string"></a>`ia5String`

```sml
val ia5String : string -> Asn1.value
```

`ia5String s` validates 7-bit IA5String charset and builds `Asn1.IA5String s`.

### <a name="val-visiblestring"></a>`visibleString`

```sml
val visibleString : string -> Asn1.value
```

`visibleString s` validates VisibleString charset and builds `Asn1.VisibleString s`.

### <a name="val-bmpstring"></a>`bmpString`

```sml
val bmpString : string -> Asn1.value
```

`bmpString s` validates BMP (UCS-2) scalars and builds `Asn1.BmpString s`.

### <a name="val-universalstring"></a>`universalString`

```sml
val universalString : string -> Asn1.value
```

`universalString s` validates UTF-8 scalars and builds `Asn1.UniversalString s`.

### <a name="val-utctime"></a>`utcTime`

```sml
val utcTime : DateTime.instant -> Asn1.value
```

`utcTime inst` builds a canonical UTC [`Asn1.UtcTime`](../sig/ASN1.md#con-utctime).

### <a name="val-generalizedtime"></a>`generalizedTime`

```sml
val generalizedTime : DateTime.instant -> Asn1.value
```

`generalizedTime inst` builds a canonical UTC [`Asn1.GeneralizedTime`](../sig/ASN1.md#con-generalizedtime).

### <a name="val-date"></a>`date`

```sml
val date : CivilDate.t -> Asn1.value
```

`date d` builds `Asn1.Date d`.

### <a name="val-timeofday"></a>`timeOfDay`

```sml
val timeOfDay : TimeOfDay.t -> Asn1.value
```

`timeOfDay t` builds `Asn1.TimeOfDay t`.

### <a name="val-datetime"></a>`dateTime`

```sml
val dateTime : DateTime.plain -> Asn1.value
```

`dateTime p` builds `Asn1.DateTime p`.

### <a name="val-duration"></a>`duration`

```sml
val duration : DateTime.duration -> Asn1.value
```

`duration d` builds `Asn1.Duration d`.

### <a name="val-sequence"></a>`sequence`

```sml
val sequence : Asn1.value list -> Asn1.value
```

`sequence vs` constructs `Asn1.Sequence vs`.

### <a name="val-set"></a>`set`

```sml
val set : Asn1.value list -> Asn1.value
```

`set vs` constructs `Asn1.Set vs`.

### <a name="val-setofder"></a>`setOfDer`

```sml
val setOfDer : Asn1.value list -> Asn1.value
```

`setOfDer vs` constructs [`Asn1.Set`](../sig/ASN1.md#con-set) with elements sorted by DER encoding.

### <a name="val-explicit"></a>`explicit`

```sml
val explicit : Asn1Tag.tag_class * int * Asn1.value -> Asn1.value
```

`explicit (cls, num, v)` wraps `v` in an explicit constructed tag.

### <a name="val-implicit"></a>`implicit`

```sml
val implicit : Asn1Tag.tag_class * int * Asn1.value -> Asn1.value
```

`implicit (cls, num, v)` wraps `v` in an implicit tag.

### <a name="val-contextexplicit"></a>`contextExplicit`

```sml
val contextExplicit : int * Asn1.value -> Asn1.value
```

`contextExplicit (num, v)` wraps `v` in explicit context tag `[num]`.

### <a name="val-contextimplicit"></a>`contextImplicit`

```sml
val contextImplicit : int * Asn1.value -> Asn1.value
```

`contextImplicit (num, v)` wraps `v` in implicit context tag `[num]`.

### <a name="val-opt"></a>`opt`

```sml
val opt : Asn1.value option -> Asn1.value list
```

`opt vo` converts `SOME v` to `[v]` and `NONE` to `[]` for [`sequence`](#val-sequence) building.

### <a name="val-pem"></a>`pem`

```sml
val pem : {label : string, der : Word8Vector.vector} -> Asn1.pem_block
```

`pem {label, der}` validates RFC 7468 label characters and wraps `der`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pem.label"></a>`label` | `string` |  |
| <a name="fld-pem.der"></a>`der` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/asn1/asn1\_build\_sig.sml; do not edit.</sub>
