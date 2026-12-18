(* RFC 5280 Distinguished Names (`Name` / `RDNSequence`), RFC 4514 string
   representation, RFC 4518 canonical matching, OpenSSL `X509_NAME_hash`, and
   all nine RFC 5280 `GeneralName` variants.

   Area: Cryptography and digests *)
signature PKI_NAME =
sig
  (* ASN.1 directory string tag preserved across round-trips. *)
  datatype string_tag = Utf8 | Printable | Ia5 | Teletex | Bmp | Universal | Numeric

  (* Single `AttributeTypeAndValue` (`OID = value`). *)
  type atv = {
    oid : Asn1Oid.oid,
    tag : string_tag,
    value : string
  }

  (* One `RelativeDistinguishedName` (`SET OF AttributeTypeAndValue`). *)
  type rdn = atv list

  (* An X.500 `Name` (`SEQUENCE OF RelativeDistinguishedName`), optionally retaining exact original DER bytes. *)
  type name = {
    rdns : rdn list,
    rawDer : Word8Vector.vector option
  }

  (* All nine RFC 5280 section 4.2.1.6 `GeneralName` alternatives. *)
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

  (* Empty distinguished name (`[]`). *)
  val empty : name

  (* `make rdns` builds a fresh `name` from `rdns`. *)
  val make : rdn list -> name

  (* `fromCommonName cn` builds a single-RDN `CN = cn` name.

     Example: `PkiName.toRfc4514 (PkiName.fromCommonName "example.com") = "CN=example.com"` *)
  val fromCommonName : string -> name

  (* `parseTlv (tlv, rawDerOpt)` decodes an X.500 `Name` from an ASN.1 `SEQUENCE` TLV. *)
  val parseTlv : Asn1.tlv * Word8Vector.vector option -> name

  (* `parseDer der` decodes an X.500 `Name` from DER bytes, retaining `rawDer = SOME der`. *)
  val parseDer : Word8Vector.vector -> name

  (* `toTlv nm` encodes `nm` as a canonical DER `Asn1.tlv`. *)
  val toTlv : name -> Asn1.tlv

  (* `encodeDer nm` returns the DER bytes of `nm` (using `rawDer` verbatim when present). *)
  val encodeDer : name -> Word8Vector.vector

  (* `toRfc4514 nm` formats `nm` per RFC 4514 (reversed RDN order, standard attribute short names and escaping). *)
  val toRfc4514 : name -> string

  (* `fromRfc4514 s` parses an RFC 4514 distinguished name string (e.g. `"CN=example.com,O=Rune,C=NL"`).

     Example: `PkiName.commonNames (PkiName.fromRfc4514 "CN=a.example,O=Org") = ["a.example"]` *)
  val fromRfc4514 : string -> name

  (* `commonNames nm` extracts all `CN` (`2.5.4.3`) attribute values from `nm` in order. *)
  val commonNames : name -> string list

  (* `canonicalKey nm` computes an RFC 4518 normalized comparison key (case-folded, trimmed, internal whitespace collapsed). *)
  val canonicalKey : name -> string

  (* `equal (a, b)` tests RFC 5280 section 7.1 Distinguished Name equivalence. *)
  val equal : name * name -> bool

  (* `isPrefixOf (prefix, full)` tests whether `prefix` is a leading RDN sequence prefix of `full` (used for `directoryName` `NameConstraints`). *)
  val isPrefixOf : name * name -> bool

  (* `opensslSubjectHash nm` computes the 8-character lowercase hex `X509_NAME_hash` matching OpenSSL 1.0+/3.x hashed CA directories (`<hash>.0`). *)
  val opensslSubjectHash : name -> string

  (* ---- GeneralName Codecs ---- *)

  (* `parseGeneralName tlv` decodes one RFC 5280 `GeneralName` context-tagged TLV. *)
  val parseGeneralName : Asn1.tlv -> general_name

  (* `encodeGeneralName gn` encodes one `GeneralName` into its context-tagged DER `Asn1.tlv`. *)
  val encodeGeneralName : general_name -> Asn1.tlv

  (* `parseGeneralNames tlv` decodes a `GeneralNames` (`SEQUENCE OF GeneralName`) TLV. *)
  val parseGeneralNames : Asn1.tlv -> general_name list

  (* `encodeGeneralNames gns` encodes a `GeneralNames` (`SEQUENCE OF GeneralName`) DER TLV. *)
  val encodeGeneralNames : general_name list -> Asn1.tlv
end
