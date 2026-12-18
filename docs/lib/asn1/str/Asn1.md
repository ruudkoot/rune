# structure Asn1

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Asn1**

|  |  |
| --- | --- |
| Signature | [`ASN1`](../sig/ASN1.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/asn1/asn1.sml](../../../../lib/asn1/asn1.sml) |

## Synopsis

```sml
structure Asn1 :> ASN1
```

## Members

What each means is on [`ASN1`](../sig/ASN1.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bit_string`](../sig/ASN1.md#type-bit_string) | `{bytes : Word8Vector.vector, unusedBits : int}` |
| type | [`pem_block`](../sig/ASN1.md#type-pem_block) | `{bytes : Word8Vector.vector, headers : (string * string) list, label : string}` |
| datatype | [`real_val`](../sig/ASN1.md#type-real_val) | `RealZero` &#124; `RealNegZero` &#124; `RealPosInf` &#124; `RealNegInf` &#124; `RealNaN` &#124; `RealBinary` &#124; `RealDecimal` |
| datatype | [`role`](../sig/ASN1.md#type-role) | `Keyword` &#124; `TagRole` &#124; `FieldName` &#124; `NumberRole` &#124; `StringRole` &#124; `HexRole` &#124; `OidRole` &#124; `TimeRole` &#124; `Punctuation` &#124; `CommentRole` |
| datatype | [`tlv`](../sig/ASN1.md#type-tlv) | `TlvPrimitive` &#124; `TlvConstructed` |
| datatype | [`value`](../sig/ASN1.md#type-value) | `Bool` &#124; `Integer` &#124; `Enumerated` &#124; `BitString` &#124; `OctetString` &#124; `Null` &#124; `Oid` &#124; `RelOid` &#124; `Real` &#124; `Utf8String` &#124; `NumericString` &#124; `PrintableString` &#124; `TeletexString` &#124; `VideotexString` &#124; `IA5String` &#124; `GraphicString` &#124; `VisibleString` &#124; `GeneralString` &#124; `UniversalString` &#124; `BmpString` &#124; `ObjectDescriptor` &#124; `UtcTime` &#124; `GeneralizedTime` &#124; `Time` &#124; `Date` &#124; `TimeOfDay` &#124; `DateTime` &#124; `Duration` &#124; `Sequence` &#124; `Set` &#124; `Tagged` &#124; `RawTlv` |
| val | [`bitLength`](../sig/ASN1.md#val-bitlength) | `bit_string -> int` |
| val | [`compare`](../sig/ASN1.md#val-compare) | `value * value -> order` |
| val | [`compareTlv`](../sig/ASN1.md#val-comparetlv) | `tlv * tlv -> order` |
| val | [`encodeBer`](../sig/ASN1.md#val-encodeber) | `value -> Word8Vector.vector` |
| val | [`encodeCer`](../sig/ASN1.md#val-encodecer) | `value -> Word8Vector.vector` |
| val | [`encodeDer`](../sig/ASN1.md#val-encodeder) | `value -> Word8Vector.vector` |
| val | [`encodePem`](../sig/ASN1.md#val-encodepem) | `pem_block -> string` |
| val | [`encodePemAll`](../sig/ASN1.md#val-encodepemall) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> pem_block list -> string` |
| val | [`encodePemWith`](../sig/ASN1.md#val-encodepemwith) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> pem_block -> string` |
| val | [`encodeTlvDer`](../sig/ASN1.md#val-encodetlvder) | `tlv -> Word8Vector.vector` |
| val | [`encodeTlvWith`](../sig/ASN1.md#val-encodetlvwith) | `Asn1Config.config -> tlv -> Word8Vector.vector` |
| val | [`encodeWith`](../sig/ASN1.md#val-encodewith) | `Asn1Config.config -> value -> Word8Vector.vector` |
| val | [`equal`](../sig/ASN1.md#val-equal) | `value * value -> bool` |
| val | [`equalTlv`](../sig/ASN1.md#val-equaltlv) | `tlv * tlv -> bool` |
| val | [`fromTlv`](../sig/ASN1.md#val-fromtlv) | `Asn1Config.config -> tlv -> value` |
| val | [`getBit`](../sig/ASN1.md#val-getbit) | `bit_string * int -> bool` |
| val | [`parseBer`](../sig/ASN1.md#val-parseber) | `Word8Vector.vector -> value` |
| val | [`parseCer`](../sig/ASN1.md#val-parsecer) | `Word8Vector.vector -> value` |
| val | [`parseDer`](../sig/ASN1.md#val-parseder) | `Word8Vector.vector -> value` |
| val | [`parseFile`](../sig/ASN1.md#val-parsefile) | `Asn1Config.config -> string -> value` |
| val | [`parsePem`](../sig/ASN1.md#val-parsepem) | `string -> pem_block` |
| val | [`parsePemAll`](../sig/ASN1.md#val-parsepemall) | `Asn1Config.config -> string -> pem_block list` |
| val | [`parsePemFile`](../sig/ASN1.md#val-parsepemfile) | `Asn1Config.config -> string -> pem_block list` |
| val | [`parsePemWith`](../sig/ASN1.md#val-parsepemwith) | `Asn1Config.config -> string -> pem_block` |
| val | [`parseTlvBer`](../sig/ASN1.md#val-parsetlvber) | `Word8Vector.vector -> tlv` |
| val | [`parseTlvCer`](../sig/ASN1.md#val-parsetlvcer) | `Word8Vector.vector -> tlv` |
| val | [`parseTlvDer`](../sig/ASN1.md#val-parsetlvder) | `Word8Vector.vector -> tlv` |
| val | [`parseTlvWith`](../sig/ASN1.md#val-parsetlvwith) | `Asn1Config.config -> Word8Vector.vector -> tlv` |
| val | [`parseValueNotation`](../sig/ASN1.md#val-parsevaluenotation) | `string -> value` |
| val | [`parseWith`](../sig/ASN1.md#val-parsewith) | `Asn1Config.config -> Word8Vector.vector -> value` |
| val | [`pretty`](../sig/ASN1.md#val-pretty) | `int -> value -> string` |
| val | [`prettyWith`](../sig/ASN1.md#val-prettywith) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> value -> string` |
| val | [`realFromIeee`](../sig/ASN1.md#val-realfromieee) | `real -> real_val` |
| val | [`realToIeee`](../sig/ASN1.md#val-realtoieee) | `real_val -> real` |
| val | [`tlvToDoc`](../sig/ASN1.md#val-tlvtodoc) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> tlv -> role Pretty.doc` |
| val | [`toBitString`](../sig/ASN1.md#val-tobitstring) | `value -> bit_string option` |
| val | [`toBool`](../sig/ASN1.md#val-tobool) | `value -> bool option` |
| val | [`toDoc`](../sig/ASN1.md#val-todoc) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> value -> role Pretty.doc` |
| val | [`toInt`](../sig/ASN1.md#val-toint) | `value -> int option` |
| val | [`toIntInf`](../sig/ASN1.md#val-tointinf) | `value -> IntInf.int option` |
| val | [`toOctetString`](../sig/ASN1.md#val-tooctetstring) | `value -> Word8Vector.vector option` |
| val | [`toOid`](../sig/ASN1.md#val-tooid) | `value -> Asn1Oid.oid option` |
| val | [`toSequence`](../sig/ASN1.md#val-tosequence) | `value -> value list option` |
| val | [`toSet`](../sig/ASN1.md#val-toset) | `value -> value list option` |
| val | [`toStringVal`](../sig/ASN1.md#val-tostringval) | `value -> string option` |
| val | [`toTlv`](../sig/ASN1.md#val-totlv) | `Asn1Config.config -> value -> tlv` |
| val | [`writeFile`](../sig/ASN1.md#val-writefile) | `string * Word8Vector.vector -> unit` |
| val | [`writePemFile`](../sig/ASN1.md#val-writepemfile) | `string * {hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} * pem_block list -> unit` |

---

<sub>Generated by runedoc from lib/asn1/asn1.sml; do not edit.</sub>
