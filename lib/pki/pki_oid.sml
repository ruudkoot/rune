(* PkiOid: Pre-validated PKIX / X.509 / PKCS / CMS / OCSP / CT / TSA OID
   registry over Asn1Oid (docs/plans/lib/pki.md, M5).

   Implements: PKI_OID *)
structure PkiOid :> PKI_OID =
struct
  val mk = Asn1Oid.parse

  val rsaEncryption           = mk "1.2.840.113549.1.1.1"
  val md5WithRSAEncryption    = mk "1.2.840.113549.1.1.4"
  val sha1WithRSAEncryption   = mk "1.2.840.113549.1.1.5"
  val sha224WithRSAEncryption = mk "1.2.840.113549.1.1.14"
  val sha256WithRSAEncryption = mk "1.2.840.113549.1.1.11"
  val sha384WithRSAEncryption = mk "1.2.840.113549.1.1.12"
  val sha512WithRSAEncryption = mk "1.2.840.113549.1.1.13"
  val rsassaPss               = mk "1.2.840.113549.1.1.10"
  val idMgf1                  = mk "1.2.840.113549.1.1.8"
  val rsaesOaep               = mk "1.2.840.113549.1.1.7"
  val idPSpecified            = mk "1.2.840.113549.1.1.9"

  val idEcPublicKey           = mk "1.2.840.10045.2.1"
  val secp256r1               = mk "1.2.840.10045.3.1.7"
  val secp384r1               = mk "1.3.132.0.34"
  val secp521r1               = mk "1.3.132.0.35"
  val secp256k1               = mk "1.3.132.0.10"

  val ecdsaWithSha1           = mk "1.2.840.10045.4.1"
  val ecdsaWithSha224         = mk "1.2.840.10045.4.3.1"
  val ecdsaWithSha256         = mk "1.2.840.10045.4.3.2"
  val ecdsaWithSha384         = mk "1.2.840.10045.4.3.3"
  val ecdsaWithSha512         = mk "1.2.840.10045.4.3.4"

  val idEd25519               = mk "1.3.101.112"
  val idEd448                 = mk "1.3.101.113"
  val idX25519                = mk "1.3.101.110"
  val idX448                  = mk "1.3.101.111"

  val idMd5                   = mk "1.2.840.113549.2.5"
  val idSha1                  = mk "1.3.14.3.2.26"
  val idSha224                = mk "2.16.840.1.101.3.4.2.4"
  val idSha256                = mk "2.16.840.1.101.3.4.2.1"
  val idSha384                = mk "2.16.840.1.101.3.4.2.2"
  val idSha512                = mk "2.16.840.1.101.3.4.2.3"
  val idSha3_256              = mk "2.16.840.1.101.3.4.2.8"
  val idSha3_384              = mk "2.16.840.1.101.3.4.2.9"
  val idSha3_512              = mk "2.16.840.1.101.3.4.2.10"

  val aes128Cbc               = mk "2.16.840.1.101.3.4.1.2"
  val aes192Cbc               = mk "2.16.840.1.101.3.4.1.22"
  val aes256Cbc               = mk "2.16.840.1.101.3.4.1.42"
  val aes128Gcm               = mk "2.16.840.1.101.3.4.1.6"
  val aes256Gcm               = mk "2.16.840.1.101.3.4.1.46"
  val desEde3Cbc              = mk "1.2.840.113549.3.7"
  val idPbes2                 = mk "1.2.840.113549.1.5.13"
  val idPbkdf2                = mk "1.2.840.113549.1.5.12"
  val idScrypt                = mk "1.3.6.1.4.1.11591.4.11"
  val hmacWithSha1            = mk "1.2.840.113549.2.7"
  val hmacWithSha256          = mk "1.2.840.113549.2.9"
  val hmacWithSha384          = mk "1.2.840.113549.2.10"
  val hmacWithSha512          = mk "1.2.840.113549.2.11"
  val pbeWithShaAnd3KeyTripleDesCbc = mk "1.2.840.113549.1.12.1.3"
  val pbeWithShaAnd40BitRc2Cbc      = mk "1.2.840.113549.1.12.1.6"
  val pbeWithShaAnd128BitRc4        = mk "1.2.840.113549.1.12.1.1"

  val commonName              = mk "2.5.4.3"
  val surname                 = mk "2.5.4.4"
  val serialNumber            = mk "2.5.4.5"
  val countryName             = mk "2.5.4.6"
  val localityName            = mk "2.5.4.7"
  val stateOrProvinceName     = mk "2.5.4.8"
  val streetAddress           = mk "2.5.4.9"
  val organizationName        = mk "2.5.4.10"
  val organizationalUnitName  = mk "2.5.4.11"
  val title                   = mk "2.5.4.12"
  val emailAddress            = mk "1.2.840.113549.1.9.1"
  val domainComponent         = mk "0.9.2342.19200300.100.1.25"
  val userId                  = mk "0.9.2342.19200300.100.1.1"

  val extSubjectKeyId         = mk "2.5.29.14"
  val extKeyUsage             = mk "2.5.29.15"
  val extSubjectAltName       = mk "2.5.29.17"
  val extIssuerAltName        = mk "2.5.29.18"
  val extBasicConstraints     = mk "2.5.29.19"
  val extCrlNumber            = mk "2.5.29.20"
  val extCrlReason            = mk "2.5.29.21"
  val extInvalidityDate       = mk "2.5.29.24"
  val extDeltaCrlIndicator    = mk "2.5.29.27"
  val extIssuingDistPoint     = mk "2.5.29.28"
  val extCertificateIssuer    = mk "2.5.29.29"
  val extNameConstraints      = mk "2.5.29.30"
  val extCrlDistPoints        = mk "2.5.29.31"
  val extCertificatePolicies  = mk "2.5.29.32"
  val anyPolicy               = mk "2.5.29.32.0"
  val extPolicyMappings       = mk "2.5.29.33"
  val extAuthorityKeyId       = mk "2.5.29.35"
  val extPolicyConstraints    = mk "2.5.29.36"
  val extExtKeyUsage          = mk "2.5.29.37"
  val extFreshestCrl          = mk "2.5.29.46"
  val extInhibitAnyPolicy     = mk "2.5.29.54"
  val extAuthorityInfoAccess  = mk "1.3.6.1.5.5.7.1.1"
  val extSubjectInfoAccess    = mk "1.3.6.1.5.5.7.1.11"
  val adOcsp                  = mk "1.3.6.1.5.5.7.48.1"
  val adCaIssuers             = mk "1.3.6.1.5.5.7.48.2"
  val ocspBasic               = mk "1.3.6.1.5.5.7.48.1.1"
  val ocspNonce               = mk "1.3.6.1.5.5.7.48.1.2"
  val extOcspNoCheck          = mk "1.3.6.1.5.5.7.48.1.5"
  val extTlsFeature           = mk "1.3.6.1.5.5.7.1.24"
  val extCtPrecertScts        = mk "1.3.6.1.4.1.11129.2.4.2"
  val extCtPrecertPoison      = mk "1.3.6.1.4.1.11129.2.4.3"
  val extCtOcspScts           = mk "1.3.6.1.4.1.11129.2.4.5"

  val ekuAny                  = mk "2.5.29.37.0"
  val ekuServerAuth           = mk "1.3.6.1.5.5.7.3.1"
  val ekuClientAuth           = mk "1.3.6.1.5.5.7.3.2"
  val ekuCodeSigning          = mk "1.3.6.1.5.5.7.3.3"
  val ekuEmailProtection      = mk "1.3.6.1.5.5.7.3.4"
  val ekuTimeStamping         = mk "1.3.6.1.5.5.7.3.8"
  val ekuOcspSigning          = mk "1.3.6.1.5.5.7.3.9"

  val cmsData                 = mk "1.2.840.113549.1.7.1"
  val cmsSignedData           = mk "1.2.840.113549.1.7.2"
  val cmsEnvelopedData        = mk "1.2.840.113549.1.7.3"
  val cmsEncryptedData        = mk "1.2.840.113549.1.7.6"
  val attrContentType         = mk "1.2.840.113549.1.9.3"
  val attrMessageDigest       = mk "1.2.840.113549.1.9.4"
  val attrSigningTime         = mk "1.2.840.113549.1.9.5"
  val attrExtensionRequest    = mk "1.2.840.113549.1.9.14"
  val attrFriendlyName        = mk "1.2.840.113549.1.9.20"
  val attrLocalKeyId          = mk "1.2.840.113549.1.9.21"
  val pkcs9X509Cert           = mk "1.2.840.113549.1.9.22.1"
  val pkcs12KeyBag            = mk "1.2.840.113549.1.12.10.1.1"
  val pkcs12ShroudedKeyBag    = mk "1.2.840.113549.1.12.10.1.2"
  val pkcs12CertBag           = mk "1.2.840.113549.1.12.10.1.3"
  val pkcs12CrlBag            = mk "1.2.840.113549.1.12.10.1.4"
  val idCtTstInfo             = mk "1.2.840.113549.1.9.16.1.4"

  val nameTable : (Asn1Oid.oid * string) list = [
    (commonName, "CN"), (surname, "SN"), (serialNumber, "serialNumber"),
    (countryName, "C"), (localityName, "L"), (stateOrProvinceName, "ST"),
    (streetAddress, "STREET"), (organizationName, "O"), (organizationalUnitName, "OU"),
    (title, "title"), (emailAddress, "emailAddress"), (domainComponent, "DC"), (userId, "UID"),
    (rsaEncryption, "rsaEncryption"), (sha1WithRSAEncryption, "sha1WithRSAEncryption"),
    (sha256WithRSAEncryption, "sha256WithRSAEncryption"), (sha384WithRSAEncryption, "sha384WithRSAEncryption"),
    (sha512WithRSAEncryption, "sha512WithRSAEncryption"), (rsassaPss, "RSASSA-PSS"),
    (idEcPublicKey, "ecPublicKey"), (secp256r1, "P-256"), (secp384r1, "P-384"), (secp521r1, "P-521"),
    (secp256k1, "secp256k1"), (ecdsaWithSha256, "ecdsa-with-SHA256"), (ecdsaWithSha384, "ecdsa-with-SHA384"),
    (ecdsaWithSha512, "ecdsa-with-SHA512"), (idEd25519, "Ed25519"), (idEd448, "Ed448"),
    (idX25519, "X25519"), (idX448, "X448"),
    (ekuServerAuth, "serverAuth"), (ekuClientAuth, "clientAuth"), (ekuCodeSigning, "codeSigning"),
    (ekuEmailProtection, "emailProtection"), (ekuTimeStamping, "timeStamping"), (ekuOcspSigning, "OCSPSigning"),
    (extSubjectKeyId, "subjectKeyIdentifier"), (extKeyUsage, "keyUsage"), (extSubjectAltName, "subjectAltName"),
    (extBasicConstraints, "basicConstraints"), (extNameConstraints, "nameConstraints"),
    (extCrlDistPoints, "cRLDistributionPoints"), (extCertificatePolicies, "certificatePolicies"),
    (extAuthorityKeyId, "authorityKeyIdentifier"), (extExtKeyUsage, "extKeyUsage"),
    (extAuthorityInfoAccess, "authorityInfoAccess"), (extTlsFeature, "tlsFeature"),
    (extCtPrecertScts, "ctPrecertScts"), (extOcspNoCheck, "ocspNoCheck")
  ]

  fun shortName oid =
    Option.map #2 (List.find (fn (o', _) => o' = oid) nameTable)
end
