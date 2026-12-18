# signature PKI_NAME

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_NAME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_name\_sig.sml](../../../../lib/pki/pki_name_sig.sml) |

## Synopsis

```sml
signature PKI_NAME
structure PkiName :> PKI_NAME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiName`](../str/PkiName.md) | PkiName: RFC 5280 X.500 Name / RDNSequence, RFC 4514 formatting &amp; parsing, RFC 4518 canonical matching, OpenSSL X509\_NAME\_hash, and GeneralName codecs (docs/plans/lib/pki.md, M5). | [lib/pki/pki\_name.sml](../../../../lib/pki/pki_name.sml) |

RFC 5280 Distinguished Names (`Name` / `RDNSequence`), RFC 4514 string
representation, RFC 4518 canonical matching, OpenSSL `X509_NAME_hash`, and
all nine RFC 5280 `GeneralName` variants.

## Contents

[GeneralName Codecs](#generalname-codecs)

## Interface

<pre>
signature PKI_NAME =
sig
  datatype <a href="#type-string_tag">string_tag</a> = <a href="#con-utf8">Utf8</a> | <a href="#con-printable">Printable</a> | <a href="#con-ia5">Ia5</a> | <a href="#con-teletex">Teletex</a> | <a href="#con-bmp">Bmp</a> | <a href="#con-universal">Universal</a> | <a href="#con-numeric">Numeric</a>
  type <a href="#type-atv">atv</a> = {
    <a href="#fld-atv.oid">oid</a> : Asn1Oid.oid,
    <a href="#fld-atv.tag">tag</a> : string_tag,
    <a href="#fld-atv.value">value</a> : string
  }
  type <a href="#type-rdn">rdn</a> = atv list
  type <a href="#type-name">name</a> = {
    <a href="#fld-name.rdns">rdns</a> : rdn list,
    <a href="#fld-name.rawder">rawDer</a> : Word8Vector.vector option
  }
  datatype <a href="#type-general_name">general_name</a> =
      <a href="#con-gnothername">GnOtherName</a> of {<a href="#fld-gnothername.typeid">typeId</a> : Asn1Oid.oid, <a href="#fld-gnothername.value">value</a> : Asn1.tlv}
    | <a href="#con-gnrfc822name">GnRfc822Name</a> of string
    | <a href="#con-gndnsname">GnDnsName</a> of string
    | <a href="#con-gnx400address">GnX400Address</a> of Asn1.tlv
    | <a href="#con-gndirectoryname">GnDirectoryName</a> of name
    | <a href="#con-gnedipartyname">GnEdiPartyName</a> of Asn1.tlv
    | <a href="#con-gnuri">GnUri</a> of string
    | <a href="#con-gnipaddress">GnIpAddress</a> of Word8Vector.vector
    | <a href="#con-gnregisteredid">GnRegisteredId</a> of Asn1Oid.oid
  val <a href="#val-empty">empty</a> : name
  val <a href="#val-make">make</a> : rdn list -&gt; name
  val <a href="#val-fromcommonname">fromCommonName</a> : string -&gt; name
  val <a href="#val-parsetlv">parseTlv</a> : Asn1.tlv * Word8Vector.vector option -&gt; name
  val <a href="#val-parseder">parseDer</a> : Word8Vector.vector -&gt; name
  val <a href="#val-totlv">toTlv</a> : name -&gt; Asn1.tlv
  val <a href="#val-encodeder">encodeDer</a> : name -&gt; Word8Vector.vector
  val <a href="#val-torfc4514">toRfc4514</a> : name -&gt; string
  val <a href="#val-fromrfc4514">fromRfc4514</a> : string -&gt; name
  val <a href="#val-commonnames">commonNames</a> : name -&gt; string list
  val <a href="#val-canonicalkey">canonicalKey</a> : name -&gt; string
  val <a href="#val-equal">equal</a> : name * name -&gt; bool
  val <a href="#val-isprefixof">isPrefixOf</a> : name * name -&gt; bool
  val <a href="#val-opensslsubjecthash">opensslSubjectHash</a> : name -&gt; string
  val <a href="#val-parsegeneralname">parseGeneralName</a> : Asn1.tlv -&gt; general_name
  val <a href="#val-encodegeneralname">encodeGeneralName</a> : general_name -&gt; Asn1.tlv
  val <a href="#val-parsegeneralnames">parseGeneralNames</a> : Asn1.tlv -&gt; general_name list
  val <a href="#val-encodegeneralnames">encodeGeneralNames</a> : general_name list -&gt; Asn1.tlv
end
</pre>

### <a name="type-string_tag"></a>`string_tag`

```sml
datatype string_tag = Utf8 | Printable | Ia5 | Teletex | Bmp | Universal | Numeric
```

ASN.1 directory string tag preserved across round-trips.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utf8"></a>`Utf8` |  |  |
| <a name="con-printable"></a>`Printable` |  |  |
| <a name="con-ia5"></a>`Ia5` |  |  |
| <a name="con-teletex"></a>`Teletex` |  |  |
| <a name="con-bmp"></a>`Bmp` |  |  |
| <a name="con-universal"></a>`Universal` |  |  |
| <a name="con-numeric"></a>`Numeric` |  |  |

### <a name="type-atv"></a>`atv`

```sml
type atv = {
  oid : Asn1Oid.oid,
  tag : string_tag,
  value : string
}
```

Single `AttributeTypeAndValue` (`OID = value`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-atv.oid"></a>`oid` | `Asn1Oid.oid` |  |
| <a name="fld-atv.tag"></a>`tag` | `string_tag` |  |
| <a name="fld-atv.value"></a>`value` | `string` |  |

### <a name="type-rdn"></a>`rdn`

```sml
type rdn = atv list
```

One `RelativeDistinguishedName` (`SET OF AttributeTypeAndValue`).

### <a name="type-name"></a>`name`

```sml
type name = {
  rdns : rdn list,
  rawDer : Word8Vector.vector option
}
```

An X.500 `Name` (`SEQUENCE OF RelativeDistinguishedName`), optionally retaining exact original DER bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-name.rdns"></a>`rdns` | `rdn list` |  |
| <a name="fld-name.rawder"></a>`rawDer` | `Word8Vector.vector option` |  |

### <a name="type-general_name"></a>`general_name`

```sml
datatype general_name =
    GnOtherName of {typeId : Asn1Oid.oid, value : Asn1.tlv}
  | GnRfc822Name of string
  | GnDnsName of string
  | GnX400Address of Asn1.tlv
  | GnDirectoryName of name
  | GnEdiPartyName of Asn1.tlv
  | GnUri of string
  | GnIpAddress of Word8Vector.vector
  | GnRegisteredId of Asn1Oid.oid
```

All nine RFC 5280 section 4.2.1.6 `GeneralName` alternatives.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gnothername"></a>`GnOtherName` | `{typeId : Asn1Oid.oid, value : Asn1.tlv}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gnothername.typeid"></a>`typeId` | `Asn1Oid.oid` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gnothername.value"></a>`value` | `Asn1.tlv` |  |
| <a name="con-gnrfc822name"></a>`GnRfc822Name` | `string` |  |
| <a name="con-gndnsname"></a>`GnDnsName` | `string` |  |
| <a name="con-gnx400address"></a>`GnX400Address` | `Asn1.tlv` |  |
| <a name="con-gndirectoryname"></a>`GnDirectoryName` | `name` |  |
| <a name="con-gnedipartyname"></a>`GnEdiPartyName` | `Asn1.tlv` |  |
| <a name="con-gnuri"></a>`GnUri` | `string` |  |
| <a name="con-gnipaddress"></a>`GnIpAddress` | `Word8Vector.vector` |  |
| <a name="con-gnregisteredid"></a>`GnRegisteredId` | `Asn1Oid.oid` |  |

### <a name="val-empty"></a>`empty`

```sml
val empty : name
```

Empty distinguished name (`[]`).

### <a name="val-make"></a>`make`

```sml
val make : rdn list -> name
```

`make rdns` builds a fresh [`name`](#type-name) from `rdns`.

### <a name="val-fromcommonname"></a>`fromCommonName`

```sml
val fromCommonName : string -> name
```

`fromCommonName cn` builds a single-RDN `CN = cn` name.

**Example** `PkiName.toRfc4514 (PkiName.fromCommonName "example.com") = "CN=example.com"`

### <a name="val-parsetlv"></a>`parseTlv`

```sml
val parseTlv : Asn1.tlv * Word8Vector.vector option -> name
```

`parseTlv (tlv, rawDerOpt)` decodes an X.500 `Name` from an ASN.1 `SEQUENCE` TLV.

### <a name="val-parseder"></a>`parseDer`

```sml
val parseDer : Word8Vector.vector -> name
```

`parseDer der` decodes an X.500 `Name` from DER bytes, retaining `rawDer = SOME der`.

### <a name="val-totlv"></a>`toTlv`

```sml
val toTlv : name -> Asn1.tlv
```

`toTlv nm` encodes `nm` as a canonical DER [`Asn1.tlv`](../../asn1/sig/ASN1.md#type-tlv).

### <a name="val-encodeder"></a>`encodeDer`

```sml
val encodeDer : name -> Word8Vector.vector
```

`encodeDer nm` returns the DER bytes of `nm` (using `rawDer` verbatim when present).

### <a name="val-torfc4514"></a>`toRfc4514`

```sml
val toRfc4514 : name -> string
```

`toRfc4514 nm` formats `nm` per RFC 4514 (reversed RDN order, standard attribute short names and escaping).

### <a name="val-fromrfc4514"></a>`fromRfc4514`

```sml
val fromRfc4514 : string -> name
```

`fromRfc4514 s` parses an RFC 4514 distinguished name string (e.g. `"CN=example.com,O=Rune,C=NL"`).

**Example** `PkiName.commonNames (PkiName.fromRfc4514 "CN=a.example,O=Org") = ["a.example"]`

### <a name="val-commonnames"></a>`commonNames`

```sml
val commonNames : name -> string list
```

`commonNames nm` extracts all `CN` (`2.5.4.3`) attribute values from `nm` in order.

### <a name="val-canonicalkey"></a>`canonicalKey`

```sml
val canonicalKey : name -> string
```

`canonicalKey nm` computes an RFC 4518 normalized comparison key (case-folded, trimmed, internal whitespace collapsed).

### <a name="val-equal"></a>`equal`

```sml
val equal : name * name -> bool
```

`equal (a, b)` tests RFC 5280 section 7.1 Distinguished Name equivalence.

### <a name="val-isprefixof"></a>`isPrefixOf`

```sml
val isPrefixOf : name * name -> bool
```

`isPrefixOf (prefix, full)` tests whether `prefix` is a leading RDN sequence prefix of `full` (used for `directoryName` `NameConstraints`).

### <a name="val-opensslsubjecthash"></a>`opensslSubjectHash`

```sml
val opensslSubjectHash : name -> string
```

`opensslSubjectHash nm` computes the 8-character lowercase hex `X509_NAME_hash` matching OpenSSL 1.0+/3.x hashed CA directories (`<hash>.0`).

## GeneralName Codecs

### <a name="val-parsegeneralname"></a>`parseGeneralName`

```sml
val parseGeneralName : Asn1.tlv -> general_name
```

`parseGeneralName tlv` decodes one RFC 5280 `GeneralName` context-tagged TLV.

### <a name="val-encodegeneralname"></a>`encodeGeneralName`

```sml
val encodeGeneralName : general_name -> Asn1.tlv
```

`encodeGeneralName gn` encodes one `GeneralName` into its context-tagged DER [`Asn1.tlv`](../../asn1/sig/ASN1.md#type-tlv).

### <a name="val-parsegeneralnames"></a>`parseGeneralNames`

```sml
val parseGeneralNames : Asn1.tlv -> general_name list
```

`parseGeneralNames tlv` decodes a `GeneralNames` (`SEQUENCE OF GeneralName`) TLV.

### <a name="val-encodegeneralnames"></a>`encodeGeneralNames`

```sml
val encodeGeneralNames : general_name list -> Asn1.tlv
```

`encodeGeneralNames gns` encodes a `GeneralNames` (`SEQUENCE OF GeneralName`) DER TLV.

---

<sub>Generated by runedoc from lib/pki/pki\_name\_sig.sml; do not edit.</sub>
