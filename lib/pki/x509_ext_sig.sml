(* RFC 5280, CA/B Forum WebPKI, RFC 6962 (CT), and RFC 7633 (TLS Feature)
   X.509 v3 extension codecs.

   Area: Cryptography and digests *)
signature X509_EXT =
sig
  (* RFC 5280 section 4.2.1.3 `KeyUsage` bit flags. *)
  type key_usage = {
    digitalSignature : bool,
    contentCommitment : bool,
    keyEncipherment : bool,
    dataEncipherment : bool,
    keyAgreement : bool,
    keyCertSign : bool,
    cRLSign : bool,
    encipherOnly : bool,
    decipherOnly : bool
  }

  (* Empty `KeyUsage` (all flags false). *)
  val emptyKeyUsage : key_usage

  (* RFC 5280 section 4.2.1.9 `BasicConstraints`. *)
  type basic_constraints = {
    isCa : bool,
    pathLenConstraint : int option
  }

  (* RFC 5280 section 4.2.1.10 `GeneralSubtree` (inside `NameConstraints`). *)
  type general_subtree = {
    base : PkiName.general_name,
    minimum : int,
    maximum : int option
  }

  (* RFC 5280 section 4.2.1.10 `NameConstraints`. *)
  type name_constraints = {
    permitted : general_subtree list,
    excluded : general_subtree list
  }

  (* RFC 5280 section 4.2.1.1 `AuthorityKeyIdentifier`. *)
  type authority_key_id = {
    keyIdentifier : Word8Vector.vector option,
    authorityCertIssuer : PkiName.general_name list,
    authorityCertSerialNumber : IntInf.int option
  }

  (* RFC 5280 section 4.2.2.1 `AccessDescription` (AIA / SIA). *)
  type access_desc = {
    accessMethod : Asn1Oid.oid,
    accessLocation : PkiName.general_name
  }

  (* RFC 5280 section 4.2.1.13 `DistributionPoint` (CRL Distribution Points). *)
  type dist_point = {
    fullNames : PkiName.general_name list,
    crlIssuer : PkiName.general_name list
  }

  (* RFC 5280 section 4.2.1.11 `PolicyConstraints`. *)
  type policy_constraints = {
    requireExplicitPolicy : int option,
    inhibitPolicyMapping : int option
  }

  (* Decoded X.509 v3 extension payload. *)
  datatype ext_value =
      ExtBasicConstraints of basic_constraints
    | ExtKeyUsage of key_usage
    | ExtExtKeyUsage of Asn1Oid.oid list
    | ExtSubjectAltName of PkiName.general_name list
    | ExtIssuerAltName of PkiName.general_name list
    | ExtSubjectKeyId of Word8Vector.vector
    | ExtAuthorityKeyId of authority_key_id
    | ExtNameConstraints of name_constraints
    | ExtCertificatePolicies of Asn1Oid.oid list
    | ExtPolicyMappings of (Asn1Oid.oid * Asn1Oid.oid) list
    | ExtPolicyConstraints of policy_constraints
    | ExtInhibitAnyPolicy of int
    | ExtCrlDistPoints of dist_point list
    | ExtFreshestCrl of dist_point list
    | ExtAuthorityInfoAccess of access_desc list
    | ExtSubjectInfoAccess of access_desc list
    | ExtOcspNoCheck
    | ExtTlsFeature of int list
    | ExtCtPrecertScts of Word8Vector.vector
    | ExtCtPrecertPoison
    | ExtUnknown of Word8Vector.vector

  (* One parsed or constructed X.509 v3 `Extension`. *)
  type extension = {
    oid : Asn1Oid.oid,
    critical : bool,
    rawValue : Word8Vector.vector,
    parsed : ext_value
  }

  (* `make {critical, value}` constructs a canonical DER-encoded `extension` from typed `value`. *)
  val make : {critical : bool, value : ext_value} -> extension

  (* `parseExtension tlv` decodes one `Extension` (`SEQUENCE { extnID, critical OPTIONAL, extnValue }`) TLV. *)
  val parseExtension : Asn1.tlv -> extension

  (* `encodeExtension ext` encodes `ext` as a canonical DER `Extension` TLV. *)
  val encodeExtension : extension -> Asn1.tlv

  (* `parseExtensions {maxExtensions} tlv` decodes `Extensions` (`SEQUENCE OF Extension`), rejecting duplicate OIDs and exceeding `maxExtensions`. *)
  val parseExtensions : {maxExtensions : int} -> Asn1.tlv -> extension list

  (* `encodeExtensions exts` encodes a non-empty list of extensions as `SEQUENCE OF Extension`. *)
  val encodeExtensions : extension list -> Asn1.tlv
end
