# signature PKI_OID

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_OID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 119 of 119 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_oid\_sig.sml](../../../../lib/pki/pki_oid_sig.sml) |

## Synopsis

```sml
signature PKI_OID
structure PkiOid :> PKI_OID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiOid`](../str/PkiOid.md) | PkiOid: Pre-validated PKIX / X.509 / PKCS / CMS / OCSP / CT / TSA OID registry over Asn1Oid (docs/plans/lib/pki.md, M5). | [lib/pki/pki\_oid.sml](../../../../lib/pki/pki_oid.sml) |

Comprehensive PKIX / X.509 / PKCS / CMS / OCSP / CT / TSA Object Identifier
registry built over `lib/asn1` [`Asn1Oid`](../../asn1/str/Asn1Oid.md).

## Contents

[Key &amp; Signature Algorithms](#key--signature-algorithms) &middot;
[Digest Algorithms](#digest-algorithms) &middot;
[Symmetric, PBE, HMAC &amp; KDF](#symmetric-pbe-hmac--kdf) &middot;
[Distinguished Name Attribute Types](#distinguished-name-attribute-types) &middot;
[X.509 Certificate &amp; CRL Extensions](#x509-certificate--crl-extensions) &middot;
[Extended Key Usage (EKU) Purposes](#extended-key-usage-eku-purposes) &middot;
[CMS / PKCS\#7 / PKCS\#9 / PKCS\#12 / TSA](#cms--pkcs7--pkcs9--pkcs12--tsa)

## Interface

<pre>
signature PKI_OID =
sig
  val <a href="#val-rsaencryption">rsaEncryption</a> : Asn1Oid.oid
  val <a href="#val-md5withrsaencryption">md5WithRSAEncryption</a> : Asn1Oid.oid
  val <a href="#val-sha1withrsaencryption">sha1WithRSAEncryption</a> : Asn1Oid.oid
  val <a href="#val-sha224withrsaencryption">sha224WithRSAEncryption</a> : Asn1Oid.oid
  val <a href="#val-sha256withrsaencryption">sha256WithRSAEncryption</a> : Asn1Oid.oid
  val <a href="#val-sha384withrsaencryption">sha384WithRSAEncryption</a> : Asn1Oid.oid
  val <a href="#val-sha512withrsaencryption">sha512WithRSAEncryption</a> : Asn1Oid.oid
  val <a href="#val-rsassapss">rsassaPss</a> : Asn1Oid.oid
  val <a href="#val-idmgf1">idMgf1</a> : Asn1Oid.oid
  val <a href="#val-rsaesoaep">rsaesOaep</a> : Asn1Oid.oid
  val <a href="#val-idpspecified">idPSpecified</a> : Asn1Oid.oid
  val <a href="#val-idecpublickey">idEcPublicKey</a> : Asn1Oid.oid
  val <a href="#val-secp256r1">secp256r1</a> : Asn1Oid.oid
  val <a href="#val-secp384r1">secp384r1</a> : Asn1Oid.oid
  val <a href="#val-secp521r1">secp521r1</a> : Asn1Oid.oid
  val <a href="#val-secp256k1">secp256k1</a> : Asn1Oid.oid
  val <a href="#val-ecdsawithsha1">ecdsaWithSha1</a> : Asn1Oid.oid
  val <a href="#val-ecdsawithsha224">ecdsaWithSha224</a> : Asn1Oid.oid
  val <a href="#val-ecdsawithsha256">ecdsaWithSha256</a> : Asn1Oid.oid
  val <a href="#val-ecdsawithsha384">ecdsaWithSha384</a> : Asn1Oid.oid
  val <a href="#val-ecdsawithsha512">ecdsaWithSha512</a> : Asn1Oid.oid
  val <a href="#val-ided25519">idEd25519</a> : Asn1Oid.oid
  val <a href="#val-ided448">idEd448</a> : Asn1Oid.oid
  val <a href="#val-idx25519">idX25519</a> : Asn1Oid.oid
  val <a href="#val-idx448">idX448</a> : Asn1Oid.oid
  val <a href="#val-idmd5">idMd5</a> : Asn1Oid.oid
  val <a href="#val-idsha1">idSha1</a> : Asn1Oid.oid
  val <a href="#val-idsha224">idSha224</a> : Asn1Oid.oid
  val <a href="#val-idsha256">idSha256</a> : Asn1Oid.oid
  val <a href="#val-idsha384">idSha384</a> : Asn1Oid.oid
  val <a href="#val-idsha512">idSha512</a> : Asn1Oid.oid
  val <a href="#val-idsha3_256">idSha3_256</a> : Asn1Oid.oid
  val <a href="#val-idsha3_384">idSha3_384</a> : Asn1Oid.oid
  val <a href="#val-idsha3_512">idSha3_512</a> : Asn1Oid.oid
  val <a href="#val-aes128cbc">aes128Cbc</a> : Asn1Oid.oid
  val <a href="#val-aes192cbc">aes192Cbc</a> : Asn1Oid.oid
  val <a href="#val-aes256cbc">aes256Cbc</a> : Asn1Oid.oid
  val <a href="#val-aes128gcm">aes128Gcm</a> : Asn1Oid.oid
  val <a href="#val-aes256gcm">aes256Gcm</a> : Asn1Oid.oid
  val <a href="#val-desede3cbc">desEde3Cbc</a> : Asn1Oid.oid
  val <a href="#val-idpbes2">idPbes2</a> : Asn1Oid.oid
  val <a href="#val-idpbkdf2">idPbkdf2</a> : Asn1Oid.oid
  val <a href="#val-idscrypt">idScrypt</a> : Asn1Oid.oid
  val <a href="#val-hmacwithsha1">hmacWithSha1</a> : Asn1Oid.oid
  val <a href="#val-hmacwithsha256">hmacWithSha256</a> : Asn1Oid.oid
  val <a href="#val-hmacwithsha384">hmacWithSha384</a> : Asn1Oid.oid
  val <a href="#val-hmacwithsha512">hmacWithSha512</a> : Asn1Oid.oid
  val <a href="#val-pbewithshaand3keytripledescbc">pbeWithShaAnd3KeyTripleDesCbc</a> : Asn1Oid.oid
  val <a href="#val-pbewithshaand40bitrc2cbc">pbeWithShaAnd40BitRc2Cbc</a> : Asn1Oid.oid
  val <a href="#val-pbewithshaand128bitrc4">pbeWithShaAnd128BitRc4</a> : Asn1Oid.oid
  val <a href="#val-commonname">commonName</a> : Asn1Oid.oid
  val <a href="#val-surname">surname</a> : Asn1Oid.oid
  val <a href="#val-serialnumber">serialNumber</a> : Asn1Oid.oid
  val <a href="#val-countryname">countryName</a> : Asn1Oid.oid
  val <a href="#val-localityname">localityName</a> : Asn1Oid.oid
  val <a href="#val-stateorprovincename">stateOrProvinceName</a> : Asn1Oid.oid
  val <a href="#val-streetaddress">streetAddress</a> : Asn1Oid.oid
  val <a href="#val-organizationname">organizationName</a> : Asn1Oid.oid
  val <a href="#val-organizationalunitname">organizationalUnitName</a> : Asn1Oid.oid
  val <a href="#val-title">title</a> : Asn1Oid.oid
  val <a href="#val-emailaddress">emailAddress</a> : Asn1Oid.oid
  val <a href="#val-domaincomponent">domainComponent</a> : Asn1Oid.oid
  val <a href="#val-userid">userId</a> : Asn1Oid.oid
  val <a href="#val-extsubjectkeyid">extSubjectKeyId</a> : Asn1Oid.oid
  val <a href="#val-extkeyusage">extKeyUsage</a> : Asn1Oid.oid
  val <a href="#val-extsubjectaltname">extSubjectAltName</a> : Asn1Oid.oid
  val <a href="#val-extissueraltname">extIssuerAltName</a> : Asn1Oid.oid
  val <a href="#val-extbasicconstraints">extBasicConstraints</a> : Asn1Oid.oid
  val <a href="#val-extcrlnumber">extCrlNumber</a> : Asn1Oid.oid
  val <a href="#val-extcrlreason">extCrlReason</a> : Asn1Oid.oid
  val <a href="#val-extinvaliditydate">extInvalidityDate</a> : Asn1Oid.oid
  val <a href="#val-extdeltacrlindicator">extDeltaCrlIndicator</a> : Asn1Oid.oid
  val <a href="#val-extissuingdistpoint">extIssuingDistPoint</a> : Asn1Oid.oid
  val <a href="#val-extcertificateissuer">extCertificateIssuer</a> : Asn1Oid.oid
  val <a href="#val-extnameconstraints">extNameConstraints</a> : Asn1Oid.oid
  val <a href="#val-extcrldistpoints">extCrlDistPoints</a> : Asn1Oid.oid
  val <a href="#val-extcertificatepolicies">extCertificatePolicies</a> : Asn1Oid.oid
  val <a href="#val-anypolicy">anyPolicy</a> : Asn1Oid.oid
  val <a href="#val-extpolicymappings">extPolicyMappings</a> : Asn1Oid.oid
  val <a href="#val-extauthoritykeyid">extAuthorityKeyId</a> : Asn1Oid.oid
  val <a href="#val-extpolicyconstraints">extPolicyConstraints</a> : Asn1Oid.oid
  val <a href="#val-extextkeyusage">extExtKeyUsage</a> : Asn1Oid.oid
  val <a href="#val-extfreshestcrl">extFreshestCrl</a> : Asn1Oid.oid
  val <a href="#val-extinhibitanypolicy">extInhibitAnyPolicy</a> : Asn1Oid.oid
  val <a href="#val-extauthorityinfoaccess">extAuthorityInfoAccess</a> : Asn1Oid.oid
  val <a href="#val-extsubjectinfoaccess">extSubjectInfoAccess</a> : Asn1Oid.oid
  val <a href="#val-adocsp">adOcsp</a> : Asn1Oid.oid
  val <a href="#val-adcaissuers">adCaIssuers</a> : Asn1Oid.oid
  val <a href="#val-ocspbasic">ocspBasic</a> : Asn1Oid.oid
  val <a href="#val-ocspnonce">ocspNonce</a> : Asn1Oid.oid
  val <a href="#val-extocspnocheck">extOcspNoCheck</a> : Asn1Oid.oid
  val <a href="#val-exttlsfeature">extTlsFeature</a> : Asn1Oid.oid
  val <a href="#val-extctprecertscts">extCtPrecertScts</a> : Asn1Oid.oid
  val <a href="#val-extctprecertpoison">extCtPrecertPoison</a> : Asn1Oid.oid
  val <a href="#val-extctocspscts">extCtOcspScts</a> : Asn1Oid.oid
  val <a href="#val-ekuany">ekuAny</a> : Asn1Oid.oid
  val <a href="#val-ekuserverauth">ekuServerAuth</a> : Asn1Oid.oid
  val <a href="#val-ekuclientauth">ekuClientAuth</a> : Asn1Oid.oid
  val <a href="#val-ekucodesigning">ekuCodeSigning</a> : Asn1Oid.oid
  val <a href="#val-ekuemailprotection">ekuEmailProtection</a> : Asn1Oid.oid
  val <a href="#val-ekutimestamping">ekuTimeStamping</a> : Asn1Oid.oid
  val <a href="#val-ekuocspsigning">ekuOcspSigning</a> : Asn1Oid.oid
  val <a href="#val-cmsdata">cmsData</a> : Asn1Oid.oid
  val <a href="#val-cmssigneddata">cmsSignedData</a> : Asn1Oid.oid
  val <a href="#val-cmsenvelopeddata">cmsEnvelopedData</a> : Asn1Oid.oid
  val <a href="#val-cmsencrypteddata">cmsEncryptedData</a> : Asn1Oid.oid
  val <a href="#val-attrcontenttype">attrContentType</a> : Asn1Oid.oid
  val <a href="#val-attrmessagedigest">attrMessageDigest</a> : Asn1Oid.oid
  val <a href="#val-attrsigningtime">attrSigningTime</a> : Asn1Oid.oid
  val <a href="#val-attrextensionrequest">attrExtensionRequest</a> : Asn1Oid.oid
  val <a href="#val-attrfriendlyname">attrFriendlyName</a> : Asn1Oid.oid
  val <a href="#val-attrlocalkeyid">attrLocalKeyId</a> : Asn1Oid.oid
  val <a href="#val-pkcs9x509cert">pkcs9X509Cert</a> : Asn1Oid.oid
  val <a href="#val-pkcs12keybag">pkcs12KeyBag</a> : Asn1Oid.oid
  val <a href="#val-pkcs12shroudedkeybag">pkcs12ShroudedKeyBag</a> : Asn1Oid.oid
  val <a href="#val-pkcs12certbag">pkcs12CertBag</a> : Asn1Oid.oid
  val <a href="#val-pkcs12crlbag">pkcs12CrlBag</a> : Asn1Oid.oid
  val <a href="#val-idcttstinfo">idCtTstInfo</a> : Asn1Oid.oid
  val <a href="#val-shortname">shortName</a> : Asn1Oid.oid -&gt; string option
end
</pre>

## Key &amp; Signature Algorithms

### <a name="val-rsaencryption"></a>`rsaEncryption`

```sml
val rsaEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.1` ([`rsaEncryption`](#val-rsaencryption)).

### <a name="val-md5withrsaencryption"></a>`md5WithRSAEncryption`

```sml
val md5WithRSAEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.4` ([`md5WithRSAEncryption`](#val-md5withrsaencryption)).

### <a name="val-sha1withrsaencryption"></a>`sha1WithRSAEncryption`

```sml
val sha1WithRSAEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.5` ([`sha1WithRSAEncryption`](#val-sha1withrsaencryption)).

### <a name="val-sha224withrsaencryption"></a>`sha224WithRSAEncryption`

```sml
val sha224WithRSAEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.14` ([`sha224WithRSAEncryption`](#val-sha224withrsaencryption)).

### <a name="val-sha256withrsaencryption"></a>`sha256WithRSAEncryption`

```sml
val sha256WithRSAEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.11` ([`sha256WithRSAEncryption`](#val-sha256withrsaencryption)).

### <a name="val-sha384withrsaencryption"></a>`sha384WithRSAEncryption`

```sml
val sha384WithRSAEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.12` ([`sha384WithRSAEncryption`](#val-sha384withrsaencryption)).

### <a name="val-sha512withrsaencryption"></a>`sha512WithRSAEncryption`

```sml
val sha512WithRSAEncryption : Asn1Oid.oid
```

`1.2.840.113549.1.1.13` ([`sha512WithRSAEncryption`](#val-sha512withrsaencryption)).

### <a name="val-rsassapss"></a>`rsassaPss`

```sml
val rsassaPss : Asn1Oid.oid
```

`1.2.840.113549.1.1.10` (`id-RSASSA-PSS`).

### <a name="val-idmgf1"></a>`idMgf1`

```sml
val idMgf1 : Asn1Oid.oid
```

`1.2.840.113549.1.1.8` (`id-mgf1`).

### <a name="val-rsaesoaep"></a>`rsaesOaep`

```sml
val rsaesOaep : Asn1Oid.oid
```

`1.2.840.113549.1.1.7` (`id-RSAES-OAEP`).

### <a name="val-idpspecified"></a>`idPSpecified`

```sml
val idPSpecified : Asn1Oid.oid
```

`1.2.840.113549.1.1.9` (`id-pSpecified`).

### <a name="val-idecpublickey"></a>`idEcPublicKey`

```sml
val idEcPublicKey : Asn1Oid.oid
```

`1.2.840.10045.2.1` (`id-ecPublicKey`).

### <a name="val-secp256r1"></a>`secp256r1`

```sml
val secp256r1 : Asn1Oid.oid
```

`1.2.840.10045.3.1.7` ([`secp256r1`](#val-secp256r1) / NIST P-256).

### <a name="val-secp384r1"></a>`secp384r1`

```sml
val secp384r1 : Asn1Oid.oid
```

`1.3.132.0.34` ([`secp384r1`](#val-secp384r1) / NIST P-384).

### <a name="val-secp521r1"></a>`secp521r1`

```sml
val secp521r1 : Asn1Oid.oid
```

`1.3.132.0.35` ([`secp521r1`](#val-secp521r1) / NIST P-521).

### <a name="val-secp256k1"></a>`secp256k1`

```sml
val secp256k1 : Asn1Oid.oid
```

`1.3.132.0.10` ([`secp256k1`](#val-secp256k1)).

### <a name="val-ecdsawithsha1"></a>`ecdsaWithSha1`

```sml
val ecdsaWithSha1 : Asn1Oid.oid
```

`1.2.840.10045.4.1` (`ecdsa-with-SHA1`).

### <a name="val-ecdsawithsha224"></a>`ecdsaWithSha224`

```sml
val ecdsaWithSha224 : Asn1Oid.oid
```

`1.2.840.10045.4.3.1` (`ecdsa-with-SHA224`).

### <a name="val-ecdsawithsha256"></a>`ecdsaWithSha256`

```sml
val ecdsaWithSha256 : Asn1Oid.oid
```

`1.2.840.10045.4.3.2` (`ecdsa-with-SHA256`).

### <a name="val-ecdsawithsha384"></a>`ecdsaWithSha384`

```sml
val ecdsaWithSha384 : Asn1Oid.oid
```

`1.2.840.10045.4.3.3` (`ecdsa-with-SHA384`).

### <a name="val-ecdsawithsha512"></a>`ecdsaWithSha512`

```sml
val ecdsaWithSha512 : Asn1Oid.oid
```

`1.2.840.10045.4.3.4` (`ecdsa-with-SHA512`).

### <a name="val-ided25519"></a>`idEd25519`

```sml
val idEd25519 : Asn1Oid.oid
```

`1.3.101.112` (`id-Ed25519`).

### <a name="val-ided448"></a>`idEd448`

```sml
val idEd448 : Asn1Oid.oid
```

`1.3.101.113` (`id-Ed448`).

### <a name="val-idx25519"></a>`idX25519`

```sml
val idX25519 : Asn1Oid.oid
```

`1.3.101.110` (`id-X25519`).

### <a name="val-idx448"></a>`idX448`

```sml
val idX448 : Asn1Oid.oid
```

`1.3.101.111` (`id-X448`).

## Digest Algorithms

### <a name="val-idmd5"></a>`idMd5`

```sml
val idMd5 : Asn1Oid.oid
```

`1.2.840.113549.2.5` (`md5`).

### <a name="val-idsha1"></a>`idSha1`

```sml
val idSha1 : Asn1Oid.oid
```

`1.3.14.3.2.26` (`id-sha1`).

### <a name="val-idsha224"></a>`idSha224`

```sml
val idSha224 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.4` (`id-sha224`).

### <a name="val-idsha256"></a>`idSha256`

```sml
val idSha256 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.1` (`id-sha256`).

### <a name="val-idsha384"></a>`idSha384`

```sml
val idSha384 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.2` (`id-sha384`).

### <a name="val-idsha512"></a>`idSha512`

```sml
val idSha512 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.3` (`id-sha512`).

### <a name="val-idsha3_256"></a>`idSha3_256`

```sml
val idSha3_256 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.8` (`id-sha3-256`).

### <a name="val-idsha3_384"></a>`idSha3_384`

```sml
val idSha3_384 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.9` (`id-sha3-384`).

### <a name="val-idsha3_512"></a>`idSha3_512`

```sml
val idSha3_512 : Asn1Oid.oid
```

`2.16.840.1.101.3.4.2.10` (`id-sha3-512`).

## Symmetric, PBE, HMAC &amp; KDF

### <a name="val-aes128cbc"></a>`aes128Cbc`

```sml
val aes128Cbc : Asn1Oid.oid
```

`2.16.840.1.101.3.4.1.2` (`aes128-CBC`).

### <a name="val-aes192cbc"></a>`aes192Cbc`

```sml
val aes192Cbc : Asn1Oid.oid
```

`2.16.840.1.101.3.4.1.22` (`aes192-CBC`).

### <a name="val-aes256cbc"></a>`aes256Cbc`

```sml
val aes256Cbc : Asn1Oid.oid
```

`2.16.840.1.101.3.4.1.42` (`aes256-CBC`).

### <a name="val-aes128gcm"></a>`aes128Gcm`

```sml
val aes128Gcm : Asn1Oid.oid
```

`2.16.840.1.101.3.4.1.6` (`aes128-GCM`).

### <a name="val-aes256gcm"></a>`aes256Gcm`

```sml
val aes256Gcm : Asn1Oid.oid
```

`2.16.840.1.101.3.4.1.46` (`aes256-GCM`).

### <a name="val-desede3cbc"></a>`desEde3Cbc`

```sml
val desEde3Cbc : Asn1Oid.oid
```

`1.2.840.113549.3.7` (`des-EDE3-CBC`).

### <a name="val-idpbes2"></a>`idPbes2`

```sml
val idPbes2 : Asn1Oid.oid
```

`1.2.840.113549.1.5.13` (`id-PBES2`).

### <a name="val-idpbkdf2"></a>`idPbkdf2`

```sml
val idPbkdf2 : Asn1Oid.oid
```

`1.2.840.113549.1.5.12` (`id-PBKDF2`).

### <a name="val-idscrypt"></a>`idScrypt`

```sml
val idScrypt : Asn1Oid.oid
```

`1.3.6.1.4.1.11591.4.11` (`id-scrypt`).

### <a name="val-hmacwithsha1"></a>`hmacWithSha1`

```sml
val hmacWithSha1 : Asn1Oid.oid
```

`1.2.840.113549.2.7` (`hmacWithSHA1`).

### <a name="val-hmacwithsha256"></a>`hmacWithSha256`

```sml
val hmacWithSha256 : Asn1Oid.oid
```

`1.2.840.113549.2.9` (`hmacWithSHA256`).

### <a name="val-hmacwithsha384"></a>`hmacWithSha384`

```sml
val hmacWithSha384 : Asn1Oid.oid
```

`1.2.840.113549.2.10` (`hmacWithSHA384`).

### <a name="val-hmacwithsha512"></a>`hmacWithSha512`

```sml
val hmacWithSha512 : Asn1Oid.oid
```

`1.2.840.113549.2.11` (`hmacWithSHA512`).

### <a name="val-pbewithshaand3keytripledescbc"></a>`pbeWithShaAnd3KeyTripleDesCbc`

```sml
val pbeWithShaAnd3KeyTripleDesCbc : Asn1Oid.oid
```

`1.2.840.113549.1.12.1.3` (`pbeWithSHAAnd3-KeyTripleDES-CBC`).

### <a name="val-pbewithshaand40bitrc2cbc"></a>`pbeWithShaAnd40BitRc2Cbc`

```sml
val pbeWithShaAnd40BitRc2Cbc : Asn1Oid.oid
```

`1.2.840.113549.1.12.1.6` (`pbeWithSHAAnd40BitRC2-CBC`).

### <a name="val-pbewithshaand128bitrc4"></a>`pbeWithShaAnd128BitRc4`

```sml
val pbeWithShaAnd128BitRc4 : Asn1Oid.oid
```

`1.2.840.113549.1.12.1.1` (`pbeWithSHAAnd128BitRC4`).

## Distinguished Name Attribute Types

### <a name="val-commonname"></a>`commonName`

```sml
val commonName : Asn1Oid.oid
```

`2.5.4.3` (`CN` / [`commonName`](#val-commonname)).

### <a name="val-surname"></a>`surname`

```sml
val surname : Asn1Oid.oid
```

`2.5.4.4` (`SN` / [`surname`](#val-surname)).

### <a name="val-serialnumber"></a>`serialNumber`

```sml
val serialNumber : Asn1Oid.oid
```

`2.5.4.5` ([`serialNumber`](#val-serialnumber)).

### <a name="val-countryname"></a>`countryName`

```sml
val countryName : Asn1Oid.oid
```

`2.5.4.6` (`C` / [`countryName`](#val-countryname)).

### <a name="val-localityname"></a>`localityName`

```sml
val localityName : Asn1Oid.oid
```

`2.5.4.7` (`L` / [`localityName`](#val-localityname)).

### <a name="val-stateorprovincename"></a>`stateOrProvinceName`

```sml
val stateOrProvinceName : Asn1Oid.oid
```

`2.5.4.8` (`ST` / [`stateOrProvinceName`](#val-stateorprovincename)).

### <a name="val-streetaddress"></a>`streetAddress`

```sml
val streetAddress : Asn1Oid.oid
```

`2.5.4.9` (`STREET` / [`streetAddress`](#val-streetaddress)).

### <a name="val-organizationname"></a>`organizationName`

```sml
val organizationName : Asn1Oid.oid
```

`2.5.4.10` (`O` / [`organizationName`](#val-organizationname)).

### <a name="val-organizationalunitname"></a>`organizationalUnitName`

```sml
val organizationalUnitName : Asn1Oid.oid
```

`2.5.4.11` (`OU` / [`organizationalUnitName`](#val-organizationalunitname)).

### <a name="val-title"></a>`title`

```sml
val title : Asn1Oid.oid
```

`2.5.4.12` ([`title`](#val-title)).

### <a name="val-emailaddress"></a>`emailAddress`

```sml
val emailAddress : Asn1Oid.oid
```

`1.2.840.113549.1.9.1` ([`emailAddress`](#val-emailaddress)).

### <a name="val-domaincomponent"></a>`domainComponent`

```sml
val domainComponent : Asn1Oid.oid
```

`0.9.2342.19200300.100.1.25` (`DC` / [`domainComponent`](#val-domaincomponent)).

### <a name="val-userid"></a>`userId`

```sml
val userId : Asn1Oid.oid
```

`0.9.2342.19200300.100.1.1` (`UID` / [`userId`](#val-userid)).

## X.509 Certificate &amp; CRL Extensions

### <a name="val-extsubjectkeyid"></a>`extSubjectKeyId`

```sml
val extSubjectKeyId : Asn1Oid.oid
```

`2.5.29.14` (`subjectKeyIdentifier`).

### <a name="val-extkeyusage"></a>`extKeyUsage`

```sml
val extKeyUsage : Asn1Oid.oid
```

`2.5.29.15` (`keyUsage`).

### <a name="val-extsubjectaltname"></a>`extSubjectAltName`

```sml
val extSubjectAltName : Asn1Oid.oid
```

`2.5.29.17` (`subjectAltName`).

### <a name="val-extissueraltname"></a>`extIssuerAltName`

```sml
val extIssuerAltName : Asn1Oid.oid
```

`2.5.29.18` (`issuerAltName`).

### <a name="val-extbasicconstraints"></a>`extBasicConstraints`

```sml
val extBasicConstraints : Asn1Oid.oid
```

`2.5.29.19` (`basicConstraints`).

### <a name="val-extcrlnumber"></a>`extCrlNumber`

```sml
val extCrlNumber : Asn1Oid.oid
```

`2.5.29.20` (`cRLNumber`).

### <a name="val-extcrlreason"></a>`extCrlReason`

```sml
val extCrlReason : Asn1Oid.oid
```

`2.5.29.21` (`cRLReason`).

### <a name="val-extinvaliditydate"></a>`extInvalidityDate`

```sml
val extInvalidityDate : Asn1Oid.oid
```

`2.5.29.24` (`invalidityDate`).

### <a name="val-extdeltacrlindicator"></a>`extDeltaCrlIndicator`

```sml
val extDeltaCrlIndicator : Asn1Oid.oid
```

`2.5.29.27` (`deltaCRLIndicator`).

### <a name="val-extissuingdistpoint"></a>`extIssuingDistPoint`

```sml
val extIssuingDistPoint : Asn1Oid.oid
```

`2.5.29.28` (`issuingDistributionPoint`).

### <a name="val-extcertificateissuer"></a>`extCertificateIssuer`

```sml
val extCertificateIssuer : Asn1Oid.oid
```

`2.5.29.29` (`certificateIssuer`).

### <a name="val-extnameconstraints"></a>`extNameConstraints`

```sml
val extNameConstraints : Asn1Oid.oid
```

`2.5.29.30` (`nameConstraints`).

### <a name="val-extcrldistpoints"></a>`extCrlDistPoints`

```sml
val extCrlDistPoints : Asn1Oid.oid
```

`2.5.29.31` (`cRLDistributionPoints`).

### <a name="val-extcertificatepolicies"></a>`extCertificatePolicies`

```sml
val extCertificatePolicies : Asn1Oid.oid
```

`2.5.29.32` (`certificatePolicies`).

### <a name="val-anypolicy"></a>`anyPolicy`

```sml
val anyPolicy : Asn1Oid.oid
```

`2.5.29.32.0` ([`anyPolicy`](#val-anypolicy)).

### <a name="val-extpolicymappings"></a>`extPolicyMappings`

```sml
val extPolicyMappings : Asn1Oid.oid
```

`2.5.29.33` (`policyMappings`).

### <a name="val-extauthoritykeyid"></a>`extAuthorityKeyId`

```sml
val extAuthorityKeyId : Asn1Oid.oid
```

`2.5.29.35` (`authorityKeyIdentifier`).

### <a name="val-extpolicyconstraints"></a>`extPolicyConstraints`

```sml
val extPolicyConstraints : Asn1Oid.oid
```

`2.5.29.36` (`policyConstraints`).

### <a name="val-extextkeyusage"></a>`extExtKeyUsage`

```sml
val extExtKeyUsage : Asn1Oid.oid
```

`2.5.29.37` ([`extKeyUsage`](#val-extkeyusage)).

### <a name="val-extfreshestcrl"></a>`extFreshestCrl`

```sml
val extFreshestCrl : Asn1Oid.oid
```

`2.5.29.46` (`freshestCRL`).

### <a name="val-extinhibitanypolicy"></a>`extInhibitAnyPolicy`

```sml
val extInhibitAnyPolicy : Asn1Oid.oid
```

`2.5.29.54` (`inhibitAnyPolicy`).

### <a name="val-extauthorityinfoaccess"></a>`extAuthorityInfoAccess`

```sml
val extAuthorityInfoAccess : Asn1Oid.oid
```

`1.3.6.1.5.5.7.1.1` (`authorityInfoAccess`).

### <a name="val-extsubjectinfoaccess"></a>`extSubjectInfoAccess`

```sml
val extSubjectInfoAccess : Asn1Oid.oid
```

`1.3.6.1.5.5.7.1.11` (`subjectInfoAccess`).

### <a name="val-adocsp"></a>`adOcsp`

```sml
val adOcsp : Asn1Oid.oid
```

`1.3.6.1.5.5.7.48.1` (`id-ad-ocsp`).

### <a name="val-adcaissuers"></a>`adCaIssuers`

```sml
val adCaIssuers : Asn1Oid.oid
```

`1.3.6.1.5.5.7.48.2` (`id-ad-caIssuers`).

### <a name="val-ocspbasic"></a>`ocspBasic`

```sml
val ocspBasic : Asn1Oid.oid
```

`1.3.6.1.5.5.7.48.1.1` (`id-pkix-ocsp-basic`).

### <a name="val-ocspnonce"></a>`ocspNonce`

```sml
val ocspNonce : Asn1Oid.oid
```

`1.3.6.1.5.5.7.48.1.2` (`id-pkix-ocsp-nonce`).

### <a name="val-extocspnocheck"></a>`extOcspNoCheck`

```sml
val extOcspNoCheck : Asn1Oid.oid
```

`1.3.6.1.5.5.7.48.1.5` (`id-pkix-ocsp-nocheck`).

### <a name="val-exttlsfeature"></a>`extTlsFeature`

```sml
val extTlsFeature : Asn1Oid.oid
```

`1.3.6.1.5.5.7.1.24` (`id-pe-tlsfeature` / OCSP Must-Staple).

### <a name="val-extctprecertscts"></a>`extCtPrecertScts`

```sml
val extCtPrecertScts : Asn1Oid.oid
```

`1.3.6.1.4.1.11129.2.4.2` (RFC 6962 embedded CT SCT list).

### <a name="val-extctprecertpoison"></a>`extCtPrecertPoison`

```sml
val extCtPrecertPoison : Asn1Oid.oid
```

`1.3.6.1.4.1.11129.2.4.3` (RFC 6962 CT precertificate poison).

### <a name="val-extctocspscts"></a>`extCtOcspScts`

```sml
val extCtOcspScts : Asn1Oid.oid
```

`1.3.6.1.4.1.11129.2.4.5` (RFC 6962 OCSP CT SCT list).

## Extended Key Usage (EKU) Purposes

### <a name="val-ekuany"></a>`ekuAny`

```sml
val ekuAny : Asn1Oid.oid
```

`2.5.29.37.0` (`anyExtendedKeyUsage`).

### <a name="val-ekuserverauth"></a>`ekuServerAuth`

```sml
val ekuServerAuth : Asn1Oid.oid
```

`1.3.6.1.5.5.7.3.1` (`id-kp-serverAuth`).

### <a name="val-ekuclientauth"></a>`ekuClientAuth`

```sml
val ekuClientAuth : Asn1Oid.oid
```

`1.3.6.1.5.5.7.3.2` (`id-kp-clientAuth`).

### <a name="val-ekucodesigning"></a>`ekuCodeSigning`

```sml
val ekuCodeSigning : Asn1Oid.oid
```

`1.3.6.1.5.5.7.3.3` (`id-kp-codeSigning`).

### <a name="val-ekuemailprotection"></a>`ekuEmailProtection`

```sml
val ekuEmailProtection : Asn1Oid.oid
```

`1.3.6.1.5.5.7.3.4` (`id-kp-emailProtection`).

### <a name="val-ekutimestamping"></a>`ekuTimeStamping`

```sml
val ekuTimeStamping : Asn1Oid.oid
```

`1.3.6.1.5.5.7.3.8` (`id-kp-timeStamping`).

### <a name="val-ekuocspsigning"></a>`ekuOcspSigning`

```sml
val ekuOcspSigning : Asn1Oid.oid
```

`1.3.6.1.5.5.7.3.9` (`id-kp-OCSPSigning`).

## CMS / PKCS\#7 / PKCS\#9 / PKCS\#12 / TSA

### <a name="val-cmsdata"></a>`cmsData`

```sml
val cmsData : Asn1Oid.oid
```

`1.2.840.113549.1.7.1` (`id-data`).

### <a name="val-cmssigneddata"></a>`cmsSignedData`

```sml
val cmsSignedData : Asn1Oid.oid
```

`1.2.840.113549.1.7.2` (`id-signedData`).

### <a name="val-cmsenvelopeddata"></a>`cmsEnvelopedData`

```sml
val cmsEnvelopedData : Asn1Oid.oid
```

`1.2.840.113549.1.7.3` (`id-envelopedData`).

### <a name="val-cmsencrypteddata"></a>`cmsEncryptedData`

```sml
val cmsEncryptedData : Asn1Oid.oid
```

`1.2.840.113549.1.7.6` (`id-encryptedData`).

### <a name="val-attrcontenttype"></a>`attrContentType`

```sml
val attrContentType : Asn1Oid.oid
```

`1.2.840.113549.1.9.3` (`id-contentType`).

### <a name="val-attrmessagedigest"></a>`attrMessageDigest`

```sml
val attrMessageDigest : Asn1Oid.oid
```

`1.2.840.113549.1.9.4` (`id-messageDigest`).

### <a name="val-attrsigningtime"></a>`attrSigningTime`

```sml
val attrSigningTime : Asn1Oid.oid
```

`1.2.840.113549.1.9.5` (`id-signingTime`).

### <a name="val-attrextensionrequest"></a>`attrExtensionRequest`

```sml
val attrExtensionRequest : Asn1Oid.oid
```

`1.2.840.113549.1.9.14` (`pkcs-9-at-extensionRequest`).

### <a name="val-attrfriendlyname"></a>`attrFriendlyName`

```sml
val attrFriendlyName : Asn1Oid.oid
```

`1.2.840.113549.1.9.20` (`pkcs-9-at-friendlyName`).

### <a name="val-attrlocalkeyid"></a>`attrLocalKeyId`

```sml
val attrLocalKeyId : Asn1Oid.oid
```

`1.2.840.113549.1.9.21` (`pkcs-9-at-localKeyId`).

### <a name="val-pkcs9x509cert"></a>`pkcs9X509Cert`

```sml
val pkcs9X509Cert : Asn1Oid.oid
```

`1.2.840.113549.1.9.22.1` (`x509Certificate` certType in PKCS\#12).

### <a name="val-pkcs12keybag"></a>`pkcs12KeyBag`

```sml
val pkcs12KeyBag : Asn1Oid.oid
```

`1.2.840.113549.1.12.10.1.1` (`keyBag`).

### <a name="val-pkcs12shroudedkeybag"></a>`pkcs12ShroudedKeyBag`

```sml
val pkcs12ShroudedKeyBag : Asn1Oid.oid
```

`1.2.840.113549.1.12.10.1.2` (`pkcs8ShroudedKeyBag`).

### <a name="val-pkcs12certbag"></a>`pkcs12CertBag`

```sml
val pkcs12CertBag : Asn1Oid.oid
```

`1.2.840.113549.1.12.10.1.3` (`certBag`).

### <a name="val-pkcs12crlbag"></a>`pkcs12CrlBag`

```sml
val pkcs12CrlBag : Asn1Oid.oid
```

`1.2.840.113549.1.12.10.1.4` (`crlBag`).

### <a name="val-idcttstinfo"></a>`idCtTstInfo`

```sml
val idCtTstInfo : Asn1Oid.oid
```

`1.2.840.113549.1.9.16.1.4` (`id-ct-TSTInfo` RFC 3161).

### <a name="val-shortname"></a>`shortName`

```sml
val shortName : Asn1Oid.oid -> string option
```

`shortName oid` returns a standard human-readable short name for well-known OIDs (e.g. `"CN"`, `"sha256WithRSAEncryption"`), or `NONE`.

**Example** `PkiOid.shortName PkiOid.commonName = SOME "CN"`

---

<sub>Generated by runedoc from lib/pki/pki\_oid\_sig.sml; do not edit.</sub>
