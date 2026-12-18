(* TlsTypes: TLS 1.3 and TLS 1.2 versions, cipher suites, key-exchange groups,
   signature schemes, and connection metadata (docs/plans/lib/tls.md, M2).

   Implements: TLS_TYPES *)
structure TlsTypes :> TLS_TYPES =
struct
  datatype version = Tls12 | Tls13

  datatype cipher_suite =
      Tls13Aes128GcmSha256
    | Tls13Aes256GcmSha384
    | Tls13ChaCha20Poly1305Sha256
    | Tls13Aes128CcmSha256
    | Tls13Aes128Ccm8Sha256
    | Tls12EcdheEcdsaAes128GcmSha256
    | Tls12EcdheRsaAes128GcmSha256
    | Tls12EcdheEcdsaAes256GcmSha384
    | Tls12EcdheRsaAes256GcmSha384
    | Tls12EcdheEcdsaChaCha20Poly1305Sha256
    | Tls12EcdheRsaChaCha20Poly1305Sha256

  datatype named_group =
      X25519
    | Secp256r1
    | Secp384r1
    | Secp521r1
    | X448
    | Ffdhe2048
    | Ffdhe3072
    | Ffdhe4096

  type sig_scheme = PkiAlg.tls_sig_scheme

  datatype auth_type = AuthAny | AuthEcdsa | AuthRsa

  type connection_info = {
    version : version,
    cipherSuite : cipher_suite,
    namedGroup : named_group option,
    alpnProtocol : string option,
    serverName : string option,
    peerCertificates : X509.certificate list,
    verifiedChain : X509.certificate list,
    ocspResponse : Word8Vector.vector option,
    ocspStatus : X509Ocsp.cert_status option,
    sctList : Word8Vector.vector option,
    validScts : int,
    resumed : bool,
    earlyDataAccepted : bool,
    extendedMasterSecret : bool,
    keyUpdates : int
  }

  val defaultTls13Suites = [
    Tls13Aes128GcmSha256,
    Tls13Aes256GcmSha384,
    Tls13ChaCha20Poly1305Sha256
  ]

  val defaultTls12Suites = [
    Tls12EcdheEcdsaAes128GcmSha256,
    Tls12EcdheRsaAes128GcmSha256,
    Tls12EcdheEcdsaAes256GcmSha384,
    Tls12EcdheRsaAes256GcmSha384,
    Tls12EcdheEcdsaChaCha20Poly1305Sha256,
    Tls12EcdheRsaChaCha20Poly1305Sha256
  ]

  val defaultSuites = defaultTls13Suites @ defaultTls12Suites

  val defaultGroups = [X25519, Secp256r1, Secp384r1, Secp521r1, X448]

  val defaultSigSchemes = [
    PkiAlg.TlsEcdsaSecp256r1Sha256,
    PkiAlg.TlsRsaPssRsaeSha256,
    PkiAlg.TlsEd25519,
    PkiAlg.TlsEcdsaSecp384r1Sha384,
    PkiAlg.TlsRsaPssRsaeSha384,
    PkiAlg.TlsEcdsaSecp521r1Sha512,
    PkiAlg.TlsRsaPssRsaeSha512,
    PkiAlg.TlsEd448,
    PkiAlg.TlsRsaPssPssSha256,
    PkiAlg.TlsRsaPssPssSha384,
    PkiAlg.TlsRsaPssPssSha512,
    PkiAlg.TlsRsaPkcs1Sha256,
    PkiAlg.TlsRsaPkcs1Sha384,
    PkiAlg.TlsRsaPkcs1Sha512
  ]

  fun versionCode Tls12 : Word16.word = 0wx0303
    | versionCode Tls13 = 0wx0304

  fun versionFromCode (0wx0303 : Word16.word) = SOME Tls12
    | versionFromCode 0wx0304 = SOME Tls13
    | versionFromCode _ = NONE

  fun versionToString Tls12 = "TLS 1.2"
    | versionToString Tls13 = "TLS 1.3"

  fun versionOrder (Tls12, Tls12) = EQUAL
    | versionOrder (Tls13, Tls13) = EQUAL
    | versionOrder (Tls12, Tls13) = LESS
    | versionOrder (Tls13, Tls12) = GREATER

  fun suiteCode s : Word16.word =
    case s of
      Tls13Aes128GcmSha256                 => 0wx1301
    | Tls13Aes256GcmSha384                 => 0wx1302
    | Tls13ChaCha20Poly1305Sha256          => 0wx1303
    | Tls13Aes128CcmSha256                 => 0wx1304
    | Tls13Aes128Ccm8Sha256                => 0wx1305
    | Tls12EcdheEcdsaAes128GcmSha256       => 0wxC02B
    | Tls12EcdheRsaAes128GcmSha256         => 0wxC02F
    | Tls12EcdheEcdsaAes256GcmSha384       => 0wxC02C
    | Tls12EcdheRsaAes256GcmSha384         => 0wxC030
    | Tls12EcdheEcdsaChaCha20Poly1305Sha256 => 0wxCCA9
    | Tls12EcdheRsaChaCha20Poly1305Sha256   => 0wxCCA8

  fun suiteFromCode w =
    case Word16.toInt w of
      0x1301 => SOME Tls13Aes128GcmSha256
    | 0x1302 => SOME Tls13Aes256GcmSha384
    | 0x1303 => SOME Tls13ChaCha20Poly1305Sha256
    | 0x1304 => SOME Tls13Aes128CcmSha256
    | 0x1305 => SOME Tls13Aes128Ccm8Sha256
    | 0xC02B => SOME Tls12EcdheEcdsaAes128GcmSha256
    | 0xC02F => SOME Tls12EcdheRsaAes128GcmSha256
    | 0xC02C => SOME Tls12EcdheEcdsaAes256GcmSha384
    | 0xC030 => SOME Tls12EcdheRsaAes256GcmSha384
    | 0xCCA9 => SOME Tls12EcdheEcdsaChaCha20Poly1305Sha256
    | 0xCCA8 => SOME Tls12EcdheRsaChaCha20Poly1305Sha256
    | _      => NONE

  fun suiteVersion s =
    case s of
      Tls13Aes128GcmSha256        => Tls13
    | Tls13Aes256GcmSha384        => Tls13
    | Tls13ChaCha20Poly1305Sha256 => Tls13
    | Tls13Aes128CcmSha256        => Tls13
    | Tls13Aes128Ccm8Sha256       => Tls13
    | _                           => Tls12

  fun suiteHash s =
    case s of
      Tls13Aes256GcmSha384           => CryptoHash.Sha384
    | Tls12EcdheEcdsaAes256GcmSha384 => CryptoHash.Sha384
    | Tls12EcdheRsaAes256GcmSha384   => CryptoHash.Sha384
    | _                              => CryptoHash.Sha256

  fun suiteHashLen s =
    case suiteHash s of
      CryptoHash.Sha384 => 48
    | _                 => 32

  fun suiteAead s =
    case s of
      Tls13Aes128GcmSha256                 => CryptoAead.Aes128Gcm
    | Tls13Aes256GcmSha384                 => CryptoAead.Aes256Gcm
    | Tls13ChaCha20Poly1305Sha256          => CryptoAead.ChaCha20Poly1305
    | Tls13Aes128CcmSha256                 => CryptoAead.Aes128Ccm
    | Tls13Aes128Ccm8Sha256                => CryptoAead.Aes128Ccm8
    | Tls12EcdheEcdsaAes128GcmSha256       => CryptoAead.Aes128Gcm
    | Tls12EcdheRsaAes128GcmSha256         => CryptoAead.Aes128Gcm
    | Tls12EcdheEcdsaAes256GcmSha384       => CryptoAead.Aes256Gcm
    | Tls12EcdheRsaAes256GcmSha384         => CryptoAead.Aes256Gcm
    | Tls12EcdheEcdsaChaCha20Poly1305Sha256 => CryptoAead.ChaCha20Poly1305
    | Tls12EcdheRsaChaCha20Poly1305Sha256   => CryptoAead.ChaCha20Poly1305

  fun suiteAuth s =
    case s of
      Tls12EcdheEcdsaAes128GcmSha256        => AuthEcdsa
    | Tls12EcdheEcdsaAes256GcmSha384        => AuthEcdsa
    | Tls12EcdheEcdsaChaCha20Poly1305Sha256 => AuthEcdsa
    | Tls12EcdheRsaAes128GcmSha256          => AuthRsa
    | Tls12EcdheRsaAes256GcmSha384          => AuthRsa
    | Tls12EcdheRsaChaCha20Poly1305Sha256   => AuthRsa
    | _                                     => AuthAny

  fun suiteToString s =
    case s of
      Tls13Aes128GcmSha256                  => "TLS_AES_128_GCM_SHA256"
    | Tls13Aes256GcmSha384                  => "TLS_AES_256_GCM_SHA384"
    | Tls13ChaCha20Poly1305Sha256           => "TLS_CHACHA20_POLY1305_SHA256"
    | Tls13Aes128CcmSha256                  => "TLS_AES_128_CCM_SHA256"
    | Tls13Aes128Ccm8Sha256                 => "TLS_AES_128_CCM_8_SHA256"
    | Tls12EcdheEcdsaAes128GcmSha256        => "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256"
    | Tls12EcdheRsaAes128GcmSha256          => "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256"
    | Tls12EcdheEcdsaAes256GcmSha384        => "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384"
    | Tls12EcdheRsaAes256GcmSha384          => "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"
    | Tls12EcdheEcdsaChaCha20Poly1305Sha256 => "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256"
    | Tls12EcdheRsaChaCha20Poly1305Sha256   => "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256"

  fun groupCode g : Word16.word =
    case g of
      X25519    => 0wx001D
    | Secp256r1 => 0wx0017
    | Secp384r1 => 0wx0018
    | Secp521r1 => 0wx0019
    | X448      => 0wx001E
    | Ffdhe2048 => 0wx0100
    | Ffdhe3072 => 0wx0101
    | Ffdhe4096 => 0wx0102

  fun groupFromCode w =
    case Word16.toInt w of
      0x001D => SOME X25519
    | 0x0017 => SOME Secp256r1
    | 0x0018 => SOME Secp384r1
    | 0x0019 => SOME Secp521r1
    | 0x001E => SOME X448
    | 0x0100 => SOME Ffdhe2048
    | 0x0101 => SOME Ffdhe3072
    | 0x0102 => SOME Ffdhe4096
    | _      => NONE

  fun groupToString g =
    case g of
      X25519    => "x25519"
    | Secp256r1 => "secp256r1"
    | Secp384r1 => "secp384r1"
    | Secp521r1 => "secp521r1"
    | X448      => "x448"
    | Ffdhe2048 => "ffdhe2048"
    | Ffdhe3072 => "ffdhe3072"
    | Ffdhe4096 => "ffdhe4096"

  fun isFfdheGroup Ffdhe2048 = true
    | isFfdheGroup Ffdhe3072 = true
    | isFfdheGroup Ffdhe4096 = true
    | isFfdheGroup _ = false

  fun connectionInfoToPretty (info : connection_info) =
    let
      val grp = case #namedGroup info of SOME g => groupToString g | NONE => "none"
      val alpn = case #alpnProtocol info of SOME p => p | NONE => "none"
      val sni = case #serverName info of SOME s => s | NONE => "none"
      val line =
        versionToString (#version info) ^ " " ^ suiteToString (#cipherSuite info)
        ^ " group=" ^ grp ^ " alpn=" ^ alpn ^ " sni=" ^ sni
        ^ " resumed=" ^ Bool.toString (#resumed info)
        ^ " certs=" ^ Int.toString (length (#peerCertificates info))
        ^ " keyUpdates=" ^ Int.toString (#keyUpdates info)
    in Pretty.text line end
end
