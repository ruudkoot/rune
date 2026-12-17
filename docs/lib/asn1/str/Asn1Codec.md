# structure Asn1Codec

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Asn1Codec**

|  |  |
| --- | --- |
| Signature | [`ASN1_CODEC`](../sig/ASN1_CODEC.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/asn1/asn1\_codec.sml](../../../../lib/asn1/asn1_codec.sml) |

## Synopsis

```sml
structure Asn1Codec :> ASN1_CODEC
```

## Members

What each means is on [`ASN1_CODEC`](../sig/ASN1_CODEC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`target`](../sig/ASN1_CODEC.md#type-target) | `{schema : Asn1Schema.schema, typeName : string}` |
| datatype | [`typed_value`](../sig/ASN1_CODEC.md#type-typed_value) | `VBool` &#124; `VInt` &#124; `VEnum` &#124; `VBitString` &#124; `VOctetString` &#124; `VNull` &#124; `VOid` &#124; `VRelOid` &#124; `VReal` &#124; `VString` &#124; `VRawString` &#124; `VUtcTime` &#124; `VGeneralizedTime` &#124; `VDate` &#124; `VTimeOfDay` &#124; `VDateTime` &#124; `VDuration` &#124; `VSequence` &#124; `VSet` &#124; `VSequenceOf` &#124; `VSetOf` &#124; `VChoice` &#124; `VOpen` |
| val | [`decode`](../sig/ASN1_CODEC.md#val-decode) | `Asn1Config.config -> target -> Word8Vector.vector -> typed_value` |
| val | [`decodeAper`](../sig/ASN1_CODEC.md#val-decodeaper) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeBer`](../sig/ASN1_CODEC.md#val-decodeber) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeCaper`](../sig/ASN1_CODEC.md#val-decodecaper) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeCer`](../sig/ASN1_CODEC.md#val-decodecer) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeCoer`](../sig/ASN1_CODEC.md#val-decodecoer) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeCuper`](../sig/ASN1_CODEC.md#val-decodecuper) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeDer`](../sig/ASN1_CODEC.md#val-decodeder) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeOer`](../sig/ASN1_CODEC.md#val-decodeoer) | `target -> Word8Vector.vector -> typed_value` |
| val | [`decodeUper`](../sig/ASN1_CODEC.md#val-decodeuper) | `target -> Word8Vector.vector -> typed_value` |
| val | [`encode`](../sig/ASN1_CODEC.md#val-encode) | `Asn1Config.config -> target -> typed_value -> Word8Vector.vector` |
| val | [`encodeAper`](../sig/ASN1_CODEC.md#val-encodeaper) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeBer`](../sig/ASN1_CODEC.md#val-encodeber) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeCaper`](../sig/ASN1_CODEC.md#val-encodecaper) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeCer`](../sig/ASN1_CODEC.md#val-encodecer) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeCoer`](../sig/ASN1_CODEC.md#val-encodecoer) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeCuper`](../sig/ASN1_CODEC.md#val-encodecuper) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeDer`](../sig/ASN1_CODEC.md#val-encodeder) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeOer`](../sig/ASN1_CODEC.md#val-encodeoer) | `target -> typed_value -> Word8Vector.vector` |
| val | [`encodeUper`](../sig/ASN1_CODEC.md#val-encodeuper) | `target -> typed_value -> Word8Vector.vector` |
| val | [`equal`](../sig/ASN1_CODEC.md#val-equal) | `typed_value * typed_value -> bool` |
| val | [`fromJson`](../sig/ASN1_CODEC.md#val-fromjson) | `target -> Json.value -> typed_value` |
| val | [`fromXml`](../sig/ASN1_CODEC.md#val-fromxml) | `target -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> typed_value` |
| val | [`parseValueNotation`](../sig/ASN1_CODEC.md#val-parsevaluenotation) | `target -> string -> typed_value` |
| val | [`toCanonicalXml`](../sig/ASN1_CODEC.md#val-tocanonicalxml) | `target -> typed_value -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toJson`](../sig/ASN1_CODEC.md#val-tojson) | `target -> typed_value -> Json.value` |
| val | [`toValueNotation`](../sig/ASN1_CODEC.md#val-tovaluenotation) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> target -> typed_value -> string` |
| val | [`toXml`](../sig/ASN1_CODEC.md#val-toxml) | `target -> typed_value -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`transcode`](../sig/ASN1_CODEC.md#val-transcode) | `{bytes : Word8Vector.vector, from : Asn1Config.config, target : target, to : Asn1Config.config} -> Word8Vector.vector` |

---

<sub>Generated by runedoc from lib/asn1/asn1\_codec.sml; do not edit.</sub>
