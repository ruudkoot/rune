# signature ASN1_OID

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_OID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_oid\_sig.sml](../../../../lib/asn1/asn1_oid_sig.sml) |

## Synopsis

```sml
signature ASN1_OID
structure Asn1Oid :> ASN1_OID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Oid`](../str/Asn1Oid.md) |  | [lib/asn1/asn1\_oid.sml](../../../../lib/asn1/asn1_oid.sml) |

Validated ITU-T X.680 `OBJECT IDENTIFIER` and `RELATIVE-OID` codecs.

Uses arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) arcs with strict minimal X.690
base-128 VLQ codecs, ASN.1 brace notation, and an extensible well-known OID
name registry.

## Contents

[RELATIVE-OID](#relative-oid) &middot;
[Extensible Well-Known OID Registry](#extensible-well-known-oid-registry)

## Interface

<pre>
signature ASN1_OID =
sig
  eqtype <a href="#type-oid">oid</a>
  eqtype <a href="#type-rel_oid">rel_oid</a>
  val <a href="#val-fromints">fromInts</a> : int list -&gt; oid
  val <a href="#val-fromintinfs">fromIntInfs</a> : IntInf.int list -&gt; oid
  val <a href="#val-toarcs">toArcs</a> : oid -&gt; IntInf.int list
  val <a href="#val-parse">parse</a> : string -&gt; oid
  val <a href="#val-tostring">toString</a> : oid -&gt; string
  val <a href="#val-tobracenotation">toBraceNotation</a> : oid -&gt; string
  val <a href="#val-encodecontent">encodeContent</a> : oid -&gt; Word8Vector.vector
  val <a href="#val-decodecontent">decodeContent</a> : Word8Vector.vector -&gt; oid
  val <a href="#val-decodecontentwith">decodeContentWith</a> : Asn1Config.config -&gt; Word8Vector.vector -&gt; oid
  val <a href="#val-isprefixof">isPrefixOf</a> : oid * oid -&gt; bool
  val <a href="#val-appendrel">appendRel</a> : oid * rel_oid -&gt; oid
  val <a href="#val-compare">compare</a> : oid * oid -&gt; order
  val <a href="#val-relfromintinfs">relFromIntInfs</a> : IntInf.int list -&gt; rel_oid
  val <a href="#val-reltoarcs">relToArcs</a> : rel_oid -&gt; IntInf.int list
  val <a href="#val-parserel">parseRel</a> : string -&gt; rel_oid
  val <a href="#val-reltostring">relToString</a> : rel_oid -&gt; string
  val <a href="#val-encoderelcontent">encodeRelContent</a> : rel_oid -&gt; Word8Vector.vector
  val <a href="#val-decoderelcontentwith">decodeRelContentWith</a> : Asn1Config.config -&gt; Word8Vector.vector -&gt; rel_oid
  val <a href="#val-comparerel">compareRel</a> : rel_oid * rel_oid -&gt; order
  type <a href="#type-registry">registry</a>
  val <a href="#val-standardregistry">standardRegistry</a> : registry
  val <a href="#val-register">register</a> : registry * oid * string -&gt; registry
  val <a href="#val-lookupname">lookupName</a> : registry * oid -&gt; string option
  val <a href="#val-lookupoid">lookupOid</a> : registry * string -&gt; oid option
end
</pre>

### <a name="type-oid"></a>`oid`

```sml
eqtype oid
```

Validated `OBJECT IDENTIFIER` (`>= 2` arcs; `arc0 in 0..2`; `arc1 <= 39` when `arc0 < 2`).

### <a name="type-rel_oid"></a>`rel_oid`

```sml
eqtype rel_oid
```

Validated `RELATIVE-OID` (`>= 1` non-negative [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) arcs).

### <a name="val-fromints"></a>`fromInts`

```sml
val fromInts : int list -> oid
```

`fromInts arcs` constructs an [`oid`](#type-oid) from `int` arcs.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) if `arcs` violates ITU-T X.680 rules.

**Example** `Asn1Oid.toString (Asn1Oid.fromInts [1, 2, 840, 113549]) = "1.2.840.113549"`

### <a name="val-fromintinfs"></a>`fromIntInfs`

```sml
val fromIntInfs : IntInf.int list -> oid
```

`fromIntInfs arcs` constructs an [`oid`](#type-oid) from arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) arcs
(supporting UUID OIDs `2.25.<128-bit>`).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) if invalid.

### <a name="val-toarcs"></a>`toArcs`

```sml
val toArcs : oid -> IntInf.int list
```

`toArcs oidVal` returns the arc sequence of `oidVal` as `IntInf.int list`.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> oid
```

`parse s` parses dotted-decimal `"1.2.840.113549.1.1.11"` or ASN.1 brace
notation `"{ iso(1) member-body(2) us(840) 113549 }"`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid syntax or arc rules.

**Example** `Asn1Oid.toString (Asn1Oid.parse "{ iso(1) member-body(2) 840 }") = "1.2.840"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : oid -> string
```

`toString oidVal` renders `oidVal` in canonical dotted-decimal notation.

### <a name="val-tobracenotation"></a>`toBraceNotation`

```sml
val toBraceNotation : oid -> string
```

`toBraceNotation oidVal` renders `oidVal` as `"{ 1 2 840 ... }"`.

### <a name="val-encodecontent"></a>`encodeContent`

```sml
val encodeContent : oid -> Word8Vector.vector
```

`encodeContent oidVal` encodes `oidVal` as X.690 section 8.19 content octets.

### <a name="val-decodecontent"></a>`decodeContent`

```sml
val decodeContent : Word8Vector.vector -> oid
```

`decodeContent bytes` decodes X.690 section 8.19 content octets into an [`oid`](#type-oid),
rejecting empty input, trailing truncated VLQs, and non-minimal leading `0x80`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content` or `Limit`) on malformed octets.

### <a name="val-decodecontentwith"></a>`decodeContentWith`

```sml
val decodeContentWith : Asn1Config.config -> Word8Vector.vector -> oid
```

`decodeContentWith cfg bytes` decodes OID content octets enforcing `cfg` limits.

### <a name="val-isprefixof"></a>`isPrefixOf`

```sml
val isPrefixOf : oid * oid -> bool
```

`isPrefixOf (prefix, full)` is `true` iff `prefix` is a leading arc prefix of `full`.

### <a name="val-appendrel"></a>`appendRel`

```sml
val appendRel : oid * rel_oid -> oid
```

`appendRel (base, rel)` appends relative arcs `rel` onto `base`.

### <a name="val-compare"></a>`compare`

```sml
val compare : oid * oid -> order
```

`compare (a, b)` defines a lexicographic total order over [`oid`](#type-oid) arc sequences.

## RELATIVE-OID

### <a name="val-relfromintinfs"></a>`relFromIntInfs`

```sml
val relFromIntInfs : IntInf.int list -> rel_oid
```

`relFromIntInfs arcs` constructs a validated `RELATIVE-OID` (`>= 1` non-negative arcs).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) if `arcs` is empty or contains negatives.

### <a name="val-reltoarcs"></a>`relToArcs`

```sml
val relToArcs : rel_oid -> IntInf.int list
```

`relToArcs r` returns the arc sequence of `r`.

### <a name="val-parserel"></a>`parseRel`

```sml
val parseRel : string -> rel_oid
```

`parseRel s` parses dotted `"840.113549"` or brace `"{ 840 113549 }"` `RELATIVE-OID`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid syntax.

### <a name="val-reltostring"></a>`relToString`

```sml
val relToString : rel_oid -> string
```

`relToString r` formats `r` as dotted-decimal text.

### <a name="val-encoderelcontent"></a>`encodeRelContent`

```sml
val encodeRelContent : rel_oid -> Word8Vector.vector
```

`encodeRelContent r` encodes `r` as X.690 section 8.20 content octets.

### <a name="val-decoderelcontentwith"></a>`decodeRelContentWith`

```sml
val decodeRelContentWith : Asn1Config.config -> Word8Vector.vector -> rel_oid
```

`decodeRelContentWith cfg bytes` decodes X.690 section 8.20 `RELATIVE-OID` content.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content` or `Limit`) on malformed octets.

### <a name="val-comparerel"></a>`compareRel`

```sml
val compareRel : rel_oid * rel_oid -> order
```

`compareRel (a, b)` orders two `RELATIVE-OID`s lexicographically.

## Extensible Well-Known OID Registry

### <a name="type-registry"></a>`registry`

```sml
type registry
```

Immutable map of well-known OIDs to short human names for diagnostics and pretty-printing.

### <a name="val-standardregistry"></a>`standardRegistry`

```sml
val standardRegistry : registry
```

Built-in compact registry of common ITU-T/ISO/IETF OIDs (X.500, PKIX, digest/key IDs).

### <a name="val-register"></a>`register`

```sml
val register : registry * oid * string -> registry
```

`register (reg, oidVal, name)` returns an updated registry binding `oidVal` to `name`.

### <a name="val-lookupname"></a>`lookupName`

```sml
val lookupName : registry * oid -> string option
```

`lookupName (reg, oidVal)` returns `SOME shortName` if `oidVal` is registered, or `NONE`.

### <a name="val-lookupoid"></a>`lookupOid`

```sml
val lookupOid : registry * string -> oid option
```

`lookupOid (reg, name)` looks up a registered OID by short name.

---

<sub>Generated by runedoc from lib/asn1/asn1\_oid\_sig.sml; do not edit.</sub>
