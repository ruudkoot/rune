(* Comprehensive PKIX / X.509 / PKCS / CMS / OCSP / CT / TSA Object Identifier
   registry built over `lib/asn1` `Asn1Oid`.

   Area: Cryptography and digests *)
signature PKI_OID =
sig
  (* ---- Key & Signature Algorithms ---- *)
  (* `1.2.840.113549.1.1.1` (`rsaEncryption`). *)
  val rsaEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.4` (`md5WithRSAEncryption`). *)
  val md5WithRSAEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.5` (`sha1WithRSAEncryption`). *)
  val sha1WithRSAEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.14` (`sha224WithRSAEncryption`). *)
  val sha224WithRSAEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.11` (`sha256WithRSAEncryption`). *)
  val sha256WithRSAEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.12` (`sha384WithRSAEncryption`). *)
  val sha384WithRSAEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.13` (`sha512WithRSAEncryption`). *)
  val sha512WithRSAEncryption : Asn1Oid.oid
  (* `1.2.840.113549.1.1.10` (`id-RSASSA-PSS`). *)
  val rsassaPss : Asn1Oid.oid
  (* `1.2.840.113549.1.1.8` (`id-mgf1`). *)
  val idMgf1 : Asn1Oid.oid
  (* `1.2.840.113549.1.1.7` (`id-RSAES-OAEP`). *)
  val rsaesOaep : Asn1Oid.oid
  (* `1.2.840.113549.1.1.9` (`id-pSpecified`). *)
  val idPSpecified : Asn1Oid.oid

  (* `1.2.840.10045.2.1` (`id-ecPublicKey`). *)
  val idEcPublicKey : Asn1Oid.oid
  (* `1.2.840.10045.3.1.7` (`secp256r1` / NIST P-256). *)
  val secp256r1 : Asn1Oid.oid
  (* `1.3.132.0.34` (`secp384r1` / NIST P-384). *)
  val secp384r1 : Asn1Oid.oid
  (* `1.3.132.0.35` (`secp521r1` / NIST P-521). *)
  val secp521r1 : Asn1Oid.oid
  (* `1.3.132.0.10` (`secp256k1`). *)
  val secp256k1 : Asn1Oid.oid

  (* `1.2.840.10045.4.1` (`ecdsa-with-SHA1`). *)
  val ecdsaWithSha1 : Asn1Oid.oid
  (* `1.2.840.10045.4.3.1` (`ecdsa-with-SHA224`). *)
  val ecdsaWithSha224 : Asn1Oid.oid
  (* `1.2.840.10045.4.3.2` (`ecdsa-with-SHA256`). *)
  val ecdsaWithSha256 : Asn1Oid.oid
  (* `1.2.840.10045.4.3.3` (`ecdsa-with-SHA384`). *)
  val ecdsaWithSha384 : Asn1Oid.oid
  (* `1.2.840.10045.4.3.4` (`ecdsa-with-SHA512`). *)
  val ecdsaWithSha512 : Asn1Oid.oid

  (* `1.3.101.112` (`id-Ed25519`). *)
  val idEd25519 : Asn1Oid.oid
  (* `1.3.101.113` (`id-Ed448`). *)
  val idEd448 : Asn1Oid.oid
  (* `1.3.101.110` (`id-X25519`). *)
  val idX25519 : Asn1Oid.oid
  (* `1.3.101.111` (`id-X448`). *)
  val idX448 : Asn1Oid.oid

  (* ---- Digest Algorithms ---- *)
  (* `1.2.840.113549.2.5` (`md5`). *)
  val idMd5 : Asn1Oid.oid
  (* `1.3.14.3.2.26` (`id-sha1`). *)
  val idSha1 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.4` (`id-sha224`). *)
  val idSha224 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.1` (`id-sha256`). *)
  val idSha256 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.2` (`id-sha384`). *)
  val idSha384 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.3` (`id-sha512`). *)
  val idSha512 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.8` (`id-sha3-256`). *)
  val idSha3_256 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.9` (`id-sha3-384`). *)
  val idSha3_384 : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.2.10` (`id-sha3-512`). *)
  val idSha3_512 : Asn1Oid.oid

  (* ---- Symmetric, PBE, HMAC & KDF ---- *)
  (* `2.16.840.1.101.3.4.1.2` (`aes128-CBC`). *)
  val aes128Cbc : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.1.22` (`aes192-CBC`). *)
  val aes192Cbc : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.1.42` (`aes256-CBC`). *)
  val aes256Cbc : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.1.6` (`aes128-GCM`). *)
  val aes128Gcm : Asn1Oid.oid
  (* `2.16.840.1.101.3.4.1.46` (`aes256-GCM`). *)
  val aes256Gcm : Asn1Oid.oid
  (* `1.2.840.113549.3.7` (`des-EDE3-CBC`). *)
  val desEde3Cbc : Asn1Oid.oid
  (* `1.2.840.113549.1.5.13` (`id-PBES2`). *)
  val idPbes2 : Asn1Oid.oid
  (* `1.2.840.113549.1.5.12` (`id-PBKDF2`). *)
  val idPbkdf2 : Asn1Oid.oid
  (* `1.3.6.1.4.1.11591.4.11` (`id-scrypt`). *)
  val idScrypt : Asn1Oid.oid
  (* `1.2.840.113549.2.7` (`hmacWithSHA1`). *)
  val hmacWithSha1 : Asn1Oid.oid
  (* `1.2.840.113549.2.9` (`hmacWithSHA256`). *)
  val hmacWithSha256 : Asn1Oid.oid
  (* `1.2.840.113549.2.10` (`hmacWithSHA384`). *)
  val hmacWithSha384 : Asn1Oid.oid
  (* `1.2.840.113549.2.11` (`hmacWithSHA512`). *)
  val hmacWithSha512 : Asn1Oid.oid
  (* `1.2.840.113549.1.12.1.3` (`pbeWithSHAAnd3-KeyTripleDES-CBC`). *)
  val pbeWithShaAnd3KeyTripleDesCbc : Asn1Oid.oid
  (* `1.2.840.113549.1.12.1.6` (`pbeWithSHAAnd40BitRC2-CBC`). *)
  val pbeWithShaAnd40BitRc2Cbc : Asn1Oid.oid
  (* `1.2.840.113549.1.12.1.1` (`pbeWithSHAAnd128BitRC4`). *)
  val pbeWithShaAnd128BitRc4 : Asn1Oid.oid

  (* ---- Distinguished Name Attribute Types ---- *)
  (* `2.5.4.3` (`CN` / `commonName`). *)
  val commonName : Asn1Oid.oid
  (* `2.5.4.4` (`SN` / `surname`). *)
  val surname : Asn1Oid.oid
  (* `2.5.4.5` (`serialNumber`). *)
  val serialNumber : Asn1Oid.oid
  (* `2.5.4.6` (`C` / `countryName`). *)
  val countryName : Asn1Oid.oid
  (* `2.5.4.7` (`L` / `localityName`). *)
  val localityName : Asn1Oid.oid
  (* `2.5.4.8` (`ST` / `stateOrProvinceName`). *)
  val stateOrProvinceName : Asn1Oid.oid
  (* `2.5.4.9` (`STREET` / `streetAddress`). *)
  val streetAddress : Asn1Oid.oid
  (* `2.5.4.10` (`O` / `organizationName`). *)
  val organizationName : Asn1Oid.oid
  (* `2.5.4.11` (`OU` / `organizationalUnitName`). *)
  val organizationalUnitName : Asn1Oid.oid
  (* `2.5.4.12` (`title`). *)
  val title : Asn1Oid.oid
  (* `1.2.840.113549.1.9.1` (`emailAddress`). *)
  val emailAddress : Asn1Oid.oid
  (* `0.9.2342.19200300.100.1.25` (`DC` / `domainComponent`). *)
  val domainComponent : Asn1Oid.oid
  (* `0.9.2342.19200300.100.1.1` (`UID` / `userId`). *)
  val userId : Asn1Oid.oid

  (* ---- X.509 Certificate & CRL Extensions ---- *)
  (* `2.5.29.14` (`subjectKeyIdentifier`). *)
  val extSubjectKeyId : Asn1Oid.oid
  (* `2.5.29.15` (`keyUsage`). *)
  val extKeyUsage : Asn1Oid.oid
  (* `2.5.29.17` (`subjectAltName`). *)
  val extSubjectAltName : Asn1Oid.oid
  (* `2.5.29.18` (`issuerAltName`). *)
  val extIssuerAltName : Asn1Oid.oid
  (* `2.5.29.19` (`basicConstraints`). *)
  val extBasicConstraints : Asn1Oid.oid
  (* `2.5.29.20` (`cRLNumber`). *)
  val extCrlNumber : Asn1Oid.oid
  (* `2.5.29.21` (`cRLReason`). *)
  val extCrlReason : Asn1Oid.oid
  (* `2.5.29.24` (`invalidityDate`). *)
  val extInvalidityDate : Asn1Oid.oid
  (* `2.5.29.27` (`deltaCRLIndicator`). *)
  val extDeltaCrlIndicator : Asn1Oid.oid
  (* `2.5.29.28` (`issuingDistributionPoint`). *)
  val extIssuingDistPoint : Asn1Oid.oid
  (* `2.5.29.29` (`certificateIssuer`). *)
  val extCertificateIssuer : Asn1Oid.oid
  (* `2.5.29.30` (`nameConstraints`). *)
  val extNameConstraints : Asn1Oid.oid
  (* `2.5.29.31` (`cRLDistributionPoints`). *)
  val extCrlDistPoints : Asn1Oid.oid
  (* `2.5.29.32` (`certificatePolicies`). *)
  val extCertificatePolicies : Asn1Oid.oid
  (* `2.5.29.32.0` (`anyPolicy`). *)
  val anyPolicy : Asn1Oid.oid
  (* `2.5.29.33` (`policyMappings`). *)
  val extPolicyMappings : Asn1Oid.oid
  (* `2.5.29.35` (`authorityKeyIdentifier`). *)
  val extAuthorityKeyId : Asn1Oid.oid
  (* `2.5.29.36` (`policyConstraints`). *)
  val extPolicyConstraints : Asn1Oid.oid
  (* `2.5.29.37` (`extKeyUsage`). *)
  val extExtKeyUsage : Asn1Oid.oid
  (* `2.5.29.46` (`freshestCRL`). *)
  val extFreshestCrl : Asn1Oid.oid
  (* `2.5.29.54` (`inhibitAnyPolicy`). *)
  val extInhibitAnyPolicy : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.1.1` (`authorityInfoAccess`). *)
  val extAuthorityInfoAccess : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.1.11` (`subjectInfoAccess`). *)
  val extSubjectInfoAccess : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.48.1` (`id-ad-ocsp`). *)
  val adOcsp : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.48.2` (`id-ad-caIssuers`). *)
  val adCaIssuers : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.48.1.1` (`id-pkix-ocsp-basic`). *)
  val ocspBasic : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.48.1.2` (`id-pkix-ocsp-nonce`). *)
  val ocspNonce : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.48.1.5` (`id-pkix-ocsp-nocheck`). *)
  val extOcspNoCheck : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.1.24` (`id-pe-tlsfeature` / OCSP Must-Staple). *)
  val extTlsFeature : Asn1Oid.oid
  (* `1.3.6.1.4.1.11129.2.4.2` (RFC 6962 embedded CT SCT list). *)
  val extCtPrecertScts : Asn1Oid.oid
  (* `1.3.6.1.4.1.11129.2.4.3` (RFC 6962 CT precertificate poison). *)
  val extCtPrecertPoison : Asn1Oid.oid
  (* `1.3.6.1.4.1.11129.2.4.5` (RFC 6962 OCSP CT SCT list). *)
  val extCtOcspScts : Asn1Oid.oid

  (* ---- Extended Key Usage (EKU) Purposes ---- *)
  (* `2.5.29.37.0` (`anyExtendedKeyUsage`). *)
  val ekuAny : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.3.1` (`id-kp-serverAuth`). *)
  val ekuServerAuth : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.3.2` (`id-kp-clientAuth`). *)
  val ekuClientAuth : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.3.3` (`id-kp-codeSigning`). *)
  val ekuCodeSigning : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.3.4` (`id-kp-emailProtection`). *)
  val ekuEmailProtection : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.3.8` (`id-kp-timeStamping`). *)
  val ekuTimeStamping : Asn1Oid.oid
  (* `1.3.6.1.5.5.7.3.9` (`id-kp-OCSPSigning`). *)
  val ekuOcspSigning : Asn1Oid.oid

  (* ---- CMS / PKCS#7 / PKCS#9 / PKCS#12 / TSA ---- *)
  (* `1.2.840.113549.1.7.1` (`id-data`). *)
  val cmsData : Asn1Oid.oid
  (* `1.2.840.113549.1.7.2` (`id-signedData`). *)
  val cmsSignedData : Asn1Oid.oid
  (* `1.2.840.113549.1.7.3` (`id-envelopedData`). *)
  val cmsEnvelopedData : Asn1Oid.oid
  (* `1.2.840.113549.1.7.6` (`id-encryptedData`). *)
  val cmsEncryptedData : Asn1Oid.oid
  (* `1.2.840.113549.1.9.3` (`id-contentType`). *)
  val attrContentType : Asn1Oid.oid
  (* `1.2.840.113549.1.9.4` (`id-messageDigest`). *)
  val attrMessageDigest : Asn1Oid.oid
  (* `1.2.840.113549.1.9.5` (`id-signingTime`). *)
  val attrSigningTime : Asn1Oid.oid
  (* `1.2.840.113549.1.9.14` (`pkcs-9-at-extensionRequest`). *)
  val attrExtensionRequest : Asn1Oid.oid
  (* `1.2.840.113549.1.9.20` (`pkcs-9-at-friendlyName`). *)
  val attrFriendlyName : Asn1Oid.oid
  (* `1.2.840.113549.1.9.21` (`pkcs-9-at-localKeyId`). *)
  val attrLocalKeyId : Asn1Oid.oid
  (* `1.2.840.113549.1.9.22.1` (`x509Certificate` certType in PKCS#12). *)
  val pkcs9X509Cert : Asn1Oid.oid
  (* `1.2.840.113549.1.12.10.1.1` (`keyBag`). *)
  val pkcs12KeyBag : Asn1Oid.oid
  (* `1.2.840.113549.1.12.10.1.2` (`pkcs8ShroudedKeyBag`). *)
  val pkcs12ShroudedKeyBag : Asn1Oid.oid
  (* `1.2.840.113549.1.12.10.1.3` (`certBag`). *)
  val pkcs12CertBag : Asn1Oid.oid
  (* `1.2.840.113549.1.12.10.1.4` (`crlBag`). *)
  val pkcs12CrlBag : Asn1Oid.oid
  (* `1.2.840.113549.1.9.16.1.4` (`id-ct-TSTInfo` RFC 3161). *)
  val idCtTstInfo : Asn1Oid.oid

  (* `shortName oid` returns a standard human-readable short name for well-known OIDs (e.g. `"CN"`, `"sha256WithRSAEncryption"`), or `NONE`.

     Example: `PkiOid.shortName PkiOid.commonName = SOME "CN"` *)
  val shortName : Asn1Oid.oid -> string option
end
