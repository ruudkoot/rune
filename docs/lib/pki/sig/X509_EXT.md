# signature X509_EXT

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **X509_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/pki/x509\_ext\_sig.sml](../../../../lib/pki/x509_ext_sig.sml) |

## Synopsis

```sml
signature X509_EXT
structure X509Ext :> X509_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`X509Ext`](../str/X509Ext.md) | X509Ext: RFC 5280, CA/B Forum WebPKI, RFC 6962 CT, and RFC 7633 TLS Feature X.509 v3 extension codecs (docs/plans/lib/pki.md, M7). | [lib/pki/x509\_ext.sml](../../../../lib/pki/x509_ext.sml) |

RFC 5280, CA/B Forum WebPKI, RFC 6962 (CT), and RFC 7633 (TLS Feature)
X.509 v3 extension codecs.

## Interface

<pre>
signature X509_EXT =
sig
  type <a href="#type-key_usage">key_usage</a> = {
    <a href="#fld-key_usage.digitalsignature">digitalSignature</a> : bool,
    <a href="#fld-key_usage.contentcommitment">contentCommitment</a> : bool,
    <a href="#fld-key_usage.keyencipherment">keyEncipherment</a> : bool,
    <a href="#fld-key_usage.dataencipherment">dataEncipherment</a> : bool,
    <a href="#fld-key_usage.keyagreement">keyAgreement</a> : bool,
    <a href="#fld-key_usage.keycertsign">keyCertSign</a> : bool,
    <a href="#fld-key_usage.crlsign">cRLSign</a> : bool,
    <a href="#fld-key_usage.encipheronly">encipherOnly</a> : bool,
    <a href="#fld-key_usage.decipheronly">decipherOnly</a> : bool
  }
  val <a href="#val-emptykeyusage">emptyKeyUsage</a> : key_usage
  type <a href="#type-basic_constraints">basic_constraints</a> = {
    <a href="#fld-basic_constraints.isca">isCa</a> : bool,
    <a href="#fld-basic_constraints.pathlenconstraint">pathLenConstraint</a> : int option
  }
  type <a href="#type-general_subtree">general_subtree</a> = {
    <a href="#fld-general_subtree.base">base</a> : PkiName.general_name,
    <a href="#fld-general_subtree.minimum">minimum</a> : int,
    <a href="#fld-general_subtree.maximum">maximum</a> : int option
  }
  type <a href="#type-name_constraints">name_constraints</a> = {
    <a href="#fld-name_constraints.permitted">permitted</a> : general_subtree list,
    <a href="#fld-name_constraints.excluded">excluded</a> : general_subtree list
  }
  type <a href="#type-authority_key_id">authority_key_id</a> = {
    <a href="#fld-authority_key_id.keyidentifier">keyIdentifier</a> : Word8Vector.vector option,
    <a href="#fld-authority_key_id.authoritycertissuer">authorityCertIssuer</a> : PkiName.general_name list,
    <a href="#fld-authority_key_id.authoritycertserialnumber">authorityCertSerialNumber</a> : IntInf.int option
  }
  type <a href="#type-access_desc">access_desc</a> = {
    <a href="#fld-access_desc.accessmethod">accessMethod</a> : Asn1Oid.oid,
    <a href="#fld-access_desc.accesslocation">accessLocation</a> : PkiName.general_name
  }
  type <a href="#type-dist_point">dist_point</a> = {
    <a href="#fld-dist_point.fullnames">fullNames</a> : PkiName.general_name list,
    <a href="#fld-dist_point.crlissuer">crlIssuer</a> : PkiName.general_name list
  }
  type <a href="#type-policy_constraints">policy_constraints</a> = {
    <a href="#fld-policy_constraints.requireexplicitpolicy">requireExplicitPolicy</a> : int option,
    <a href="#fld-policy_constraints.inhibitpolicymapping">inhibitPolicyMapping</a> : int option
  }
  datatype <a href="#type-ext_value">ext_value</a> =
      <a href="#con-extbasicconstraints">ExtBasicConstraints</a> of basic_constraints
    | <a href="#con-extkeyusage">ExtKeyUsage</a> of key_usage
    | <a href="#con-extextkeyusage">ExtExtKeyUsage</a> of Asn1Oid.oid list
    | <a href="#con-extsubjectaltname">ExtSubjectAltName</a> of PkiName.general_name list
    | <a href="#con-extissueraltname">ExtIssuerAltName</a> of PkiName.general_name list
    | <a href="#con-extsubjectkeyid">ExtSubjectKeyId</a> of Word8Vector.vector
    | <a href="#con-extauthoritykeyid">ExtAuthorityKeyId</a> of authority_key_id
    | <a href="#con-extnameconstraints">ExtNameConstraints</a> of name_constraints
    | <a href="#con-extcertificatepolicies">ExtCertificatePolicies</a> of Asn1Oid.oid list
    | <a href="#con-extpolicymappings">ExtPolicyMappings</a> of (Asn1Oid.oid * Asn1Oid.oid) list
    | <a href="#con-extpolicyconstraints">ExtPolicyConstraints</a> of policy_constraints
    | <a href="#con-extinhibitanypolicy">ExtInhibitAnyPolicy</a> of int
    | <a href="#con-extcrldistpoints">ExtCrlDistPoints</a> of dist_point list
    | <a href="#con-extfreshestcrl">ExtFreshestCrl</a> of dist_point list
    | <a href="#con-extauthorityinfoaccess">ExtAuthorityInfoAccess</a> of access_desc list
    | <a href="#con-extsubjectinfoaccess">ExtSubjectInfoAccess</a> of access_desc list
    | <a href="#con-extocspnocheck">ExtOcspNoCheck</a>
    | <a href="#con-exttlsfeature">ExtTlsFeature</a> of int list
    | <a href="#con-extctprecertscts">ExtCtPrecertScts</a> of Word8Vector.vector
    | <a href="#con-extctprecertpoison">ExtCtPrecertPoison</a>
    | <a href="#con-extunknown">ExtUnknown</a> of Word8Vector.vector
  type <a href="#type-extension">extension</a> = {
    <a href="#fld-extension.oid">oid</a> : Asn1Oid.oid,
    <a href="#fld-extension.critical">critical</a> : bool,
    <a href="#fld-extension.rawvalue">rawValue</a> : Word8Vector.vector,
    <a href="#fld-extension.parsed">parsed</a> : ext_value
  }
  val <a href="#val-make">make</a> : {<a href="#fld-make.critical">critical</a> : bool, <a href="#fld-make.value">value</a> : ext_value} -&gt; extension
  val <a href="#val-parseextension">parseExtension</a> : Asn1.tlv -&gt; extension
  val <a href="#val-encodeextension">encodeExtension</a> : extension -&gt; Asn1.tlv
  val <a href="#val-parseextensions">parseExtensions</a> : {<a href="#fld-parseextensions.maxextensions">maxExtensions</a> : int} -&gt; Asn1.tlv -&gt; extension list
  val <a href="#val-encodeextensions">encodeExtensions</a> : extension list -&gt; Asn1.tlv
end
</pre>

### <a name="type-key_usage"></a>`key_usage`

```sml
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
```

RFC 5280 section 4.2.1.3 `KeyUsage` bit flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-key_usage.digitalsignature"></a>`digitalSignature` | `bool` |  |
| <a name="fld-key_usage.contentcommitment"></a>`contentCommitment` | `bool` |  |
| <a name="fld-key_usage.keyencipherment"></a>`keyEncipherment` | `bool` |  |
| <a name="fld-key_usage.dataencipherment"></a>`dataEncipherment` | `bool` |  |
| <a name="fld-key_usage.keyagreement"></a>`keyAgreement` | `bool` |  |
| <a name="fld-key_usage.keycertsign"></a>`keyCertSign` | `bool` |  |
| <a name="fld-key_usage.crlsign"></a>`cRLSign` | `bool` |  |
| <a name="fld-key_usage.encipheronly"></a>`encipherOnly` | `bool` |  |
| <a name="fld-key_usage.decipheronly"></a>`decipherOnly` | `bool` |  |

### <a name="val-emptykeyusage"></a>`emptyKeyUsage`

```sml
val emptyKeyUsage : key_usage
```

Empty `KeyUsage` (all flags false).

### <a name="type-basic_constraints"></a>`basic_constraints`

```sml
type basic_constraints = {
  isCa : bool,
  pathLenConstraint : int option
}
```

RFC 5280 section 4.2.1.9 `BasicConstraints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basic_constraints.isca"></a>`isCa` | `bool` |  |
| <a name="fld-basic_constraints.pathlenconstraint"></a>`pathLenConstraint` | `int option` |  |

### <a name="type-general_subtree"></a>`general_subtree`

```sml
type general_subtree = {
  base : PkiName.general_name,
  minimum : int,
  maximum : int option
}
```

RFC 5280 section 4.2.1.10 `GeneralSubtree` (inside `NameConstraints`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-general_subtree.base"></a>`base` | `PkiName.general_name` |  |
| <a name="fld-general_subtree.minimum"></a>`minimum` | `int` |  |
| <a name="fld-general_subtree.maximum"></a>`maximum` | `int option` |  |

### <a name="type-name_constraints"></a>`name_constraints`

```sml
type name_constraints = {
  permitted : general_subtree list,
  excluded : general_subtree list
}
```

RFC 5280 section 4.2.1.10 `NameConstraints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-name_constraints.permitted"></a>`permitted` | `general_subtree list` |  |
| <a name="fld-name_constraints.excluded"></a>`excluded` | `general_subtree list` |  |

### <a name="type-authority_key_id"></a>`authority_key_id`

```sml
type authority_key_id = {
  keyIdentifier : Word8Vector.vector option,
  authorityCertIssuer : PkiName.general_name list,
  authorityCertSerialNumber : IntInf.int option
}
```

RFC 5280 section 4.2.1.1 `AuthorityKeyIdentifier`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-authority_key_id.keyidentifier"></a>`keyIdentifier` | `Word8Vector.vector option` |  |
| <a name="fld-authority_key_id.authoritycertissuer"></a>`authorityCertIssuer` | `PkiName.general_name list` |  |
| <a name="fld-authority_key_id.authoritycertserialnumber"></a>`authorityCertSerialNumber` | `IntInf.int option` |  |

### <a name="type-access_desc"></a>`access_desc`

```sml
type access_desc = {
  accessMethod : Asn1Oid.oid,
  accessLocation : PkiName.general_name
}
```

RFC 5280 section 4.2.2.1 `AccessDescription` (AIA / SIA).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-access_desc.accessmethod"></a>`accessMethod` | `Asn1Oid.oid` |  |
| <a name="fld-access_desc.accesslocation"></a>`accessLocation` | `PkiName.general_name` |  |

### <a name="type-dist_point"></a>`dist_point`

```sml
type dist_point = {
  fullNames : PkiName.general_name list,
  crlIssuer : PkiName.general_name list
}
```

RFC 5280 section 4.2.1.13 `DistributionPoint` (CRL Distribution Points).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dist_point.fullnames"></a>`fullNames` | `PkiName.general_name list` |  |
| <a name="fld-dist_point.crlissuer"></a>`crlIssuer` | `PkiName.general_name list` |  |

### <a name="type-policy_constraints"></a>`policy_constraints`

```sml
type policy_constraints = {
  requireExplicitPolicy : int option,
  inhibitPolicyMapping : int option
}
```

RFC 5280 section 4.2.1.11 `PolicyConstraints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-policy_constraints.requireexplicitpolicy"></a>`requireExplicitPolicy` | `int option` |  |
| <a name="fld-policy_constraints.inhibitpolicymapping"></a>`inhibitPolicyMapping` | `int option` |  |

### <a name="type-ext_value"></a>`ext_value`

```sml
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
```

Decoded X.509 v3 extension payload.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extbasicconstraints"></a>`ExtBasicConstraints` | `basic_constraints` |  |
| <a name="con-extkeyusage"></a>`ExtKeyUsage` | `key_usage` |  |
| <a name="con-extextkeyusage"></a>`ExtExtKeyUsage` | `Asn1Oid.oid list` |  |
| <a name="con-extsubjectaltname"></a>`ExtSubjectAltName` | `PkiName.general_name list` |  |
| <a name="con-extissueraltname"></a>`ExtIssuerAltName` | `PkiName.general_name list` |  |
| <a name="con-extsubjectkeyid"></a>`ExtSubjectKeyId` | `Word8Vector.vector` |  |
| <a name="con-extauthoritykeyid"></a>`ExtAuthorityKeyId` | `authority_key_id` |  |
| <a name="con-extnameconstraints"></a>`ExtNameConstraints` | `name_constraints` |  |
| <a name="con-extcertificatepolicies"></a>`ExtCertificatePolicies` | `Asn1Oid.oid list` |  |
| <a name="con-extpolicymappings"></a>`ExtPolicyMappings` | `(Asn1Oid.oid * Asn1Oid.oid) list` |  |
| <a name="con-extpolicyconstraints"></a>`ExtPolicyConstraints` | `policy_constraints` |  |
| <a name="con-extinhibitanypolicy"></a>`ExtInhibitAnyPolicy` | `int` |  |
| <a name="con-extcrldistpoints"></a>`ExtCrlDistPoints` | `dist_point list` |  |
| <a name="con-extfreshestcrl"></a>`ExtFreshestCrl` | `dist_point list` |  |
| <a name="con-extauthorityinfoaccess"></a>`ExtAuthorityInfoAccess` | `access_desc list` |  |
| <a name="con-extsubjectinfoaccess"></a>`ExtSubjectInfoAccess` | `access_desc list` |  |
| <a name="con-extocspnocheck"></a>`ExtOcspNoCheck` |  |  |
| <a name="con-exttlsfeature"></a>`ExtTlsFeature` | `int list` |  |
| <a name="con-extctprecertscts"></a>`ExtCtPrecertScts` | `Word8Vector.vector` |  |
| <a name="con-extctprecertpoison"></a>`ExtCtPrecertPoison` |  |  |
| <a name="con-extunknown"></a>`ExtUnknown` | `Word8Vector.vector` |  |

### <a name="type-extension"></a>`extension`

```sml
type extension = {
  oid : Asn1Oid.oid,
  critical : bool,
  rawValue : Word8Vector.vector,
  parsed : ext_value
}
```

One parsed or constructed X.509 v3 `Extension`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extension.oid"></a>`oid` | `Asn1Oid.oid` |  |
| <a name="fld-extension.critical"></a>`critical` | `bool` |  |
| <a name="fld-extension.rawvalue"></a>`rawValue` | `Word8Vector.vector` |  |
| <a name="fld-extension.parsed"></a>`parsed` | `ext_value` |  |

### <a name="val-make"></a>`make`

```sml
val make : {critical : bool, value : ext_value} -> extension
```

`make {critical, value}` constructs a canonical DER-encoded [`extension`](#type-extension) from typed `value`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.critical"></a>`critical` | `bool` |  |
| <a name="fld-make.value"></a>`value` | `ext_value` |  |

### <a name="val-parseextension"></a>`parseExtension`

```sml
val parseExtension : Asn1.tlv -> extension
```

`parseExtension tlv` decodes one `Extension` (`SEQUENCE { extnID, critical OPTIONAL, extnValue }`) TLV.

### <a name="val-encodeextension"></a>`encodeExtension`

```sml
val encodeExtension : extension -> Asn1.tlv
```

`encodeExtension ext` encodes `ext` as a canonical DER `Extension` TLV.

### <a name="val-parseextensions"></a>`parseExtensions`

```sml
val parseExtensions : {maxExtensions : int} -> Asn1.tlv -> extension list
```

`parseExtensions {maxExtensions} tlv` decodes `Extensions` (`SEQUENCE OF Extension`), rejecting duplicate OIDs and exceeding `maxExtensions`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseextensions.maxextensions"></a>`maxExtensions` | `int` |  |

### <a name="val-encodeextensions"></a>`encodeExtensions`

```sml
val encodeExtensions : extension list -> Asn1.tlv
```

`encodeExtensions exts` encodes a non-empty list of extensions as `SEQUENCE OF Extension`.

---

<sub>Generated by runedoc from lib/pki/x509\_ext\_sig.sml; do not edit.</sub>
