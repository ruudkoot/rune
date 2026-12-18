# structure PkiOid

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **PkiOid**

|  |  |
| --- | --- |
| Signature | [`PKI_OID`](../sig/PKI_OID.md) |
| Status | required |
| Members | 119 |
| Tests | not listed |
| Source | [lib/pki/pki\_oid.sml](../../../../lib/pki/pki_oid.sml) |

## Synopsis

```sml
structure PkiOid :> PKI_OID
```

PkiOid: Pre-validated PKIX / X.509 / PKCS / CMS / OCSP / CT / TSA OID
registry over Asn1Oid (docs/plans/lib/pki.md, M5).

## Members

What each means is on [`PKI_OID`](../sig/PKI_OID.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`adCaIssuers`](../sig/PKI_OID.md#val-adcaissuers) | `Asn1Oid.oid` |
| val | [`adOcsp`](../sig/PKI_OID.md#val-adocsp) | `Asn1Oid.oid` |
| val | [`aes128Cbc`](../sig/PKI_OID.md#val-aes128cbc) | `Asn1Oid.oid` |
| val | [`aes128Gcm`](../sig/PKI_OID.md#val-aes128gcm) | `Asn1Oid.oid` |
| val | [`aes192Cbc`](../sig/PKI_OID.md#val-aes192cbc) | `Asn1Oid.oid` |
| val | [`aes256Cbc`](../sig/PKI_OID.md#val-aes256cbc) | `Asn1Oid.oid` |
| val | [`aes256Gcm`](../sig/PKI_OID.md#val-aes256gcm) | `Asn1Oid.oid` |
| val | [`anyPolicy`](../sig/PKI_OID.md#val-anypolicy) | `Asn1Oid.oid` |
| val | [`attrContentType`](../sig/PKI_OID.md#val-attrcontenttype) | `Asn1Oid.oid` |
| val | [`attrExtensionRequest`](../sig/PKI_OID.md#val-attrextensionrequest) | `Asn1Oid.oid` |
| val | [`attrFriendlyName`](../sig/PKI_OID.md#val-attrfriendlyname) | `Asn1Oid.oid` |
| val | [`attrLocalKeyId`](../sig/PKI_OID.md#val-attrlocalkeyid) | `Asn1Oid.oid` |
| val | [`attrMessageDigest`](../sig/PKI_OID.md#val-attrmessagedigest) | `Asn1Oid.oid` |
| val | [`attrSigningTime`](../sig/PKI_OID.md#val-attrsigningtime) | `Asn1Oid.oid` |
| val | [`cmsData`](../sig/PKI_OID.md#val-cmsdata) | `Asn1Oid.oid` |
| val | [`cmsEncryptedData`](../sig/PKI_OID.md#val-cmsencrypteddata) | `Asn1Oid.oid` |
| val | [`cmsEnvelopedData`](../sig/PKI_OID.md#val-cmsenvelopeddata) | `Asn1Oid.oid` |
| val | [`cmsSignedData`](../sig/PKI_OID.md#val-cmssigneddata) | `Asn1Oid.oid` |
| val | [`commonName`](../sig/PKI_OID.md#val-commonname) | `Asn1Oid.oid` |
| val | [`countryName`](../sig/PKI_OID.md#val-countryname) | `Asn1Oid.oid` |
| val | [`desEde3Cbc`](../sig/PKI_OID.md#val-desede3cbc) | `Asn1Oid.oid` |
| val | [`domainComponent`](../sig/PKI_OID.md#val-domaincomponent) | `Asn1Oid.oid` |
| val | [`ecdsaWithSha1`](../sig/PKI_OID.md#val-ecdsawithsha1) | `Asn1Oid.oid` |
| val | [`ecdsaWithSha224`](../sig/PKI_OID.md#val-ecdsawithsha224) | `Asn1Oid.oid` |
| val | [`ecdsaWithSha256`](../sig/PKI_OID.md#val-ecdsawithsha256) | `Asn1Oid.oid` |
| val | [`ecdsaWithSha384`](../sig/PKI_OID.md#val-ecdsawithsha384) | `Asn1Oid.oid` |
| val | [`ecdsaWithSha512`](../sig/PKI_OID.md#val-ecdsawithsha512) | `Asn1Oid.oid` |
| val | [`ekuAny`](../sig/PKI_OID.md#val-ekuany) | `Asn1Oid.oid` |
| val | [`ekuClientAuth`](../sig/PKI_OID.md#val-ekuclientauth) | `Asn1Oid.oid` |
| val | [`ekuCodeSigning`](../sig/PKI_OID.md#val-ekucodesigning) | `Asn1Oid.oid` |
| val | [`ekuEmailProtection`](../sig/PKI_OID.md#val-ekuemailprotection) | `Asn1Oid.oid` |
| val | [`ekuOcspSigning`](../sig/PKI_OID.md#val-ekuocspsigning) | `Asn1Oid.oid` |
| val | [`ekuServerAuth`](../sig/PKI_OID.md#val-ekuserverauth) | `Asn1Oid.oid` |
| val | [`ekuTimeStamping`](../sig/PKI_OID.md#val-ekutimestamping) | `Asn1Oid.oid` |
| val | [`emailAddress`](../sig/PKI_OID.md#val-emailaddress) | `Asn1Oid.oid` |
| val | [`extAuthorityInfoAccess`](../sig/PKI_OID.md#val-extauthorityinfoaccess) | `Asn1Oid.oid` |
| val | [`extAuthorityKeyId`](../sig/PKI_OID.md#val-extauthoritykeyid) | `Asn1Oid.oid` |
| val | [`extBasicConstraints`](../sig/PKI_OID.md#val-extbasicconstraints) | `Asn1Oid.oid` |
| val | [`extCertificateIssuer`](../sig/PKI_OID.md#val-extcertificateissuer) | `Asn1Oid.oid` |
| val | [`extCertificatePolicies`](../sig/PKI_OID.md#val-extcertificatepolicies) | `Asn1Oid.oid` |
| val | [`extCrlDistPoints`](../sig/PKI_OID.md#val-extcrldistpoints) | `Asn1Oid.oid` |
| val | [`extCrlNumber`](../sig/PKI_OID.md#val-extcrlnumber) | `Asn1Oid.oid` |
| val | [`extCrlReason`](../sig/PKI_OID.md#val-extcrlreason) | `Asn1Oid.oid` |
| val | [`extCtOcspScts`](../sig/PKI_OID.md#val-extctocspscts) | `Asn1Oid.oid` |
| val | [`extCtPrecertPoison`](../sig/PKI_OID.md#val-extctprecertpoison) | `Asn1Oid.oid` |
| val | [`extCtPrecertScts`](../sig/PKI_OID.md#val-extctprecertscts) | `Asn1Oid.oid` |
| val | [`extDeltaCrlIndicator`](../sig/PKI_OID.md#val-extdeltacrlindicator) | `Asn1Oid.oid` |
| val | [`extExtKeyUsage`](../sig/PKI_OID.md#val-extextkeyusage) | `Asn1Oid.oid` |
| val | [`extFreshestCrl`](../sig/PKI_OID.md#val-extfreshestcrl) | `Asn1Oid.oid` |
| val | [`extInhibitAnyPolicy`](../sig/PKI_OID.md#val-extinhibitanypolicy) | `Asn1Oid.oid` |
| val | [`extInvalidityDate`](../sig/PKI_OID.md#val-extinvaliditydate) | `Asn1Oid.oid` |
| val | [`extIssuerAltName`](../sig/PKI_OID.md#val-extissueraltname) | `Asn1Oid.oid` |
| val | [`extIssuingDistPoint`](../sig/PKI_OID.md#val-extissuingdistpoint) | `Asn1Oid.oid` |
| val | [`extKeyUsage`](../sig/PKI_OID.md#val-extkeyusage) | `Asn1Oid.oid` |
| val | [`extNameConstraints`](../sig/PKI_OID.md#val-extnameconstraints) | `Asn1Oid.oid` |
| val | [`extOcspNoCheck`](../sig/PKI_OID.md#val-extocspnocheck) | `Asn1Oid.oid` |
| val | [`extPolicyConstraints`](../sig/PKI_OID.md#val-extpolicyconstraints) | `Asn1Oid.oid` |
| val | [`extPolicyMappings`](../sig/PKI_OID.md#val-extpolicymappings) | `Asn1Oid.oid` |
| val | [`extSubjectAltName`](../sig/PKI_OID.md#val-extsubjectaltname) | `Asn1Oid.oid` |
| val | [`extSubjectInfoAccess`](../sig/PKI_OID.md#val-extsubjectinfoaccess) | `Asn1Oid.oid` |
| val | [`extSubjectKeyId`](../sig/PKI_OID.md#val-extsubjectkeyid) | `Asn1Oid.oid` |
| val | [`extTlsFeature`](../sig/PKI_OID.md#val-exttlsfeature) | `Asn1Oid.oid` |
| val | [`hmacWithSha1`](../sig/PKI_OID.md#val-hmacwithsha1) | `Asn1Oid.oid` |
| val | [`hmacWithSha256`](../sig/PKI_OID.md#val-hmacwithsha256) | `Asn1Oid.oid` |
| val | [`hmacWithSha384`](../sig/PKI_OID.md#val-hmacwithsha384) | `Asn1Oid.oid` |
| val | [`hmacWithSha512`](../sig/PKI_OID.md#val-hmacwithsha512) | `Asn1Oid.oid` |
| val | [`idCtTstInfo`](../sig/PKI_OID.md#val-idcttstinfo) | `Asn1Oid.oid` |
| val | [`idEcPublicKey`](../sig/PKI_OID.md#val-idecpublickey) | `Asn1Oid.oid` |
| val | [`idEd25519`](../sig/PKI_OID.md#val-ided25519) | `Asn1Oid.oid` |
| val | [`idEd448`](../sig/PKI_OID.md#val-ided448) | `Asn1Oid.oid` |
| val | [`idMd5`](../sig/PKI_OID.md#val-idmd5) | `Asn1Oid.oid` |
| val | [`idMgf1`](../sig/PKI_OID.md#val-idmgf1) | `Asn1Oid.oid` |
| val | [`idPSpecified`](../sig/PKI_OID.md#val-idpspecified) | `Asn1Oid.oid` |
| val | [`idPbes2`](../sig/PKI_OID.md#val-idpbes2) | `Asn1Oid.oid` |
| val | [`idPbkdf2`](../sig/PKI_OID.md#val-idpbkdf2) | `Asn1Oid.oid` |
| val | [`idScrypt`](../sig/PKI_OID.md#val-idscrypt) | `Asn1Oid.oid` |
| val | [`idSha1`](../sig/PKI_OID.md#val-idsha1) | `Asn1Oid.oid` |
| val | [`idSha224`](../sig/PKI_OID.md#val-idsha224) | `Asn1Oid.oid` |
| val | [`idSha256`](../sig/PKI_OID.md#val-idsha256) | `Asn1Oid.oid` |
| val | [`idSha384`](../sig/PKI_OID.md#val-idsha384) | `Asn1Oid.oid` |
| val | [`idSha3_256`](../sig/PKI_OID.md#val-idsha3_256) | `Asn1Oid.oid` |
| val | [`idSha3_384`](../sig/PKI_OID.md#val-idsha3_384) | `Asn1Oid.oid` |
| val | [`idSha3_512`](../sig/PKI_OID.md#val-idsha3_512) | `Asn1Oid.oid` |
| val | [`idSha512`](../sig/PKI_OID.md#val-idsha512) | `Asn1Oid.oid` |
| val | [`idX25519`](../sig/PKI_OID.md#val-idx25519) | `Asn1Oid.oid` |
| val | [`idX448`](../sig/PKI_OID.md#val-idx448) | `Asn1Oid.oid` |
| val | [`localityName`](../sig/PKI_OID.md#val-localityname) | `Asn1Oid.oid` |
| val | [`md5WithRSAEncryption`](../sig/PKI_OID.md#val-md5withrsaencryption) | `Asn1Oid.oid` |
| val | [`ocspBasic`](../sig/PKI_OID.md#val-ocspbasic) | `Asn1Oid.oid` |
| val | [`ocspNonce`](../sig/PKI_OID.md#val-ocspnonce) | `Asn1Oid.oid` |
| val | [`organizationName`](../sig/PKI_OID.md#val-organizationname) | `Asn1Oid.oid` |
| val | [`organizationalUnitName`](../sig/PKI_OID.md#val-organizationalunitname) | `Asn1Oid.oid` |
| val | [`pbeWithShaAnd128BitRc4`](../sig/PKI_OID.md#val-pbewithshaand128bitrc4) | `Asn1Oid.oid` |
| val | [`pbeWithShaAnd3KeyTripleDesCbc`](../sig/PKI_OID.md#val-pbewithshaand3keytripledescbc) | `Asn1Oid.oid` |
| val | [`pbeWithShaAnd40BitRc2Cbc`](../sig/PKI_OID.md#val-pbewithshaand40bitrc2cbc) | `Asn1Oid.oid` |
| val | [`pkcs12CertBag`](../sig/PKI_OID.md#val-pkcs12certbag) | `Asn1Oid.oid` |
| val | [`pkcs12CrlBag`](../sig/PKI_OID.md#val-pkcs12crlbag) | `Asn1Oid.oid` |
| val | [`pkcs12KeyBag`](../sig/PKI_OID.md#val-pkcs12keybag) | `Asn1Oid.oid` |
| val | [`pkcs12ShroudedKeyBag`](../sig/PKI_OID.md#val-pkcs12shroudedkeybag) | `Asn1Oid.oid` |
| val | [`pkcs9X509Cert`](../sig/PKI_OID.md#val-pkcs9x509cert) | `Asn1Oid.oid` |
| val | [`rsaEncryption`](../sig/PKI_OID.md#val-rsaencryption) | `Asn1Oid.oid` |
| val | [`rsaesOaep`](../sig/PKI_OID.md#val-rsaesoaep) | `Asn1Oid.oid` |
| val | [`rsassaPss`](../sig/PKI_OID.md#val-rsassapss) | `Asn1Oid.oid` |
| val | [`secp256k1`](../sig/PKI_OID.md#val-secp256k1) | `Asn1Oid.oid` |
| val | [`secp256r1`](../sig/PKI_OID.md#val-secp256r1) | `Asn1Oid.oid` |
| val | [`secp384r1`](../sig/PKI_OID.md#val-secp384r1) | `Asn1Oid.oid` |
| val | [`secp521r1`](../sig/PKI_OID.md#val-secp521r1) | `Asn1Oid.oid` |
| val | [`serialNumber`](../sig/PKI_OID.md#val-serialnumber) | `Asn1Oid.oid` |
| val | [`sha1WithRSAEncryption`](../sig/PKI_OID.md#val-sha1withrsaencryption) | `Asn1Oid.oid` |
| val | [`sha224WithRSAEncryption`](../sig/PKI_OID.md#val-sha224withrsaencryption) | `Asn1Oid.oid` |
| val | [`sha256WithRSAEncryption`](../sig/PKI_OID.md#val-sha256withrsaencryption) | `Asn1Oid.oid` |
| val | [`sha384WithRSAEncryption`](../sig/PKI_OID.md#val-sha384withrsaencryption) | `Asn1Oid.oid` |
| val | [`sha512WithRSAEncryption`](../sig/PKI_OID.md#val-sha512withrsaencryption) | `Asn1Oid.oid` |
| val | [`shortName`](../sig/PKI_OID.md#val-shortname) | `Asn1Oid.oid -> string option` |
| val | [`stateOrProvinceName`](../sig/PKI_OID.md#val-stateorprovincename) | `Asn1Oid.oid` |
| val | [`streetAddress`](../sig/PKI_OID.md#val-streetaddress) | `Asn1Oid.oid` |
| val | [`surname`](../sig/PKI_OID.md#val-surname) | `Asn1Oid.oid` |
| val | [`title`](../sig/PKI_OID.md#val-title) | `Asn1Oid.oid` |
| val | [`userId`](../sig/PKI_OID.md#val-userid) | `Asn1Oid.oid` |

---

<sub>Generated by runedoc from lib/pki/pki\_oid.sml; do not edit.</sub>
