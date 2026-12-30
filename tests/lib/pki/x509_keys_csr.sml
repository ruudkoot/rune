(* libraries: test/unit binary calendar digest asn1 crypto *)
(* Unit tests for PkiName, PkiAlg (14 TLS 1.3 SignatureSchemes), PkiKey
   (SPKI/PKCS#8/PBES2/JWK/Ed25519/Ed448/P-256/P-384/P-521/RSA-PSS), X509Ext,
   X509, and X509Csr (docs/plans/lib/pki.md, M5-M7, M12). *)
structure PkiKeysCsrTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun testNamesAndAlgs () =
    let
      val nm = PkiName.fromRfc4514 "CN=Example Corp,OU=Engineering,O=Rune Org,C=NL"
      val nmDer = PkiName.encodeDer nm
      val nmRt = PkiName.parseDer nmDer
      val nmCase = PkiName.fromRfc4514 "cn=  example   corp , ou=engineering , o=rune org , c=nl"
      val hash8 = PkiName.opensslSubjectHash nm

      val schemes = [
        PkiAlg.TlsRsaPkcs1Sha256, PkiAlg.TlsRsaPkcs1Sha384, PkiAlg.TlsRsaPkcs1Sha512,
        PkiAlg.TlsEcdsaSecp256r1Sha256, PkiAlg.TlsEcdsaSecp384r1Sha384, PkiAlg.TlsEcdsaSecp521r1Sha512,
        PkiAlg.TlsRsaPssRsaeSha256, PkiAlg.TlsRsaPssRsaeSha384, PkiAlg.TlsRsaPssRsaeSha512,
        PkiAlg.TlsEd25519, PkiAlg.TlsEd448,
        PkiAlg.TlsRsaPssPssSha256, PkiAlg.TlsRsaPssPssSha384, PkiAlg.TlsRsaPssPssSha512
      ]
      val schemesOk = List.all (fn s => PkiAlg.tlsSchemeFromCode (PkiAlg.tlsSchemeCode s) = SOME s) schemes
      val pssAlg = PkiAlg.RsaPss {hash = PkiAlg.Sha256, mgfHash = PkiAlg.Sha256, saltLen = 32}
      val pssRt = PkiAlg.parseSigAlgId PkiConfig.StrictDer (PkiAlg.encodeSigAlgId pssAlg)
    in
      check "RFC 4514 roundtrip & CN extraction" (PkiName.toRfc4514 nmRt = "CN=Example Corp,OU=Engineering,O=Rune Org,C=NL" andalso PkiName.commonNames nmRt = ["Example Corp"]);
      check "RFC 4518 case/space-folded Name equality" (PkiName.equal (nm, nmCase));
      check "OpenSSL subject hash is 8 hex chars" (String.size hash8 = 8);
      check "All 14 TLS 1.3 SignatureSchemes roundtrip" schemesOk;
      check "RSASSA-PSS AlgorithmIdentifier DER roundtrip" (pssRt = pssAlg)
    end

  fun testKeysPbes2TlsSchemesAndCsr () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-keys-test")
      val rsaPriv = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 65537})
      val ec256 = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val ec384 = let val k = Ec.generateKey rng Ec.P384 in PkiKey.PrivEc {curve = Ec.P384, d = #d k, pub = #pub k} end
      val ec521 = let val k = Ec.generateKey rng Ec.P521 in PkiKey.PrivEc {curve = Ec.P521, d = #d k, pub = #pub k} end
      val ed25519 = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val ed448 = let val k = Ec.ed448GenerateKey rng in PkiKey.PrivEd448 {seed = #seed k, pub = #publicKey k} end
      val x25519 = let val k = Ec.x25519GenerateKey rng in PkiKey.PrivX25519 {priv = #privateKey k, pub = #publicKey k} end

      val msg = Byte.stringToBytes "TLS 1.3 CertificateVerify transcript"
      fun checkKeyRt (priv, schemeOpt) =
        let
          val pub = PkiKey.publicOf priv
          val spkiRt = PkiKey.parsePublicPem PkiConfig.defaultLimits (PkiKey.encodePublicPem pub)
          val pkcs8Rt = PkiKey.parsePrivatePem {password = NONE, pem = PkiKey.encodePrivatePem priv, limits = PkiConfig.defaultLimits}
          val encPem = PkiKey.encodeEncryptedPrivatePem rng {password = "top-secret", iterations = 256, priv = priv}
          val encRt = PkiKey.parsePrivatePem {password = SOME "top-secret", pem = encPem, limits = PkiConfig.defaultLimits}
          val badPw =
            (ignore (PkiKey.parsePrivatePem {password = SOME "wrong", pem = encPem, limits = PkiConfig.defaultLimits}); false)
            handle PkiConfig.PkiError {kind = PkiConfig.WrongPassword, ...} => true
          val jwkOk = not (null (PkiKey.toJwkParams pub))
          val tlsOk =
            case schemeOpt of
              NONE => true
            | SOME sch =>
                let val s = PkiKey.signTlsScheme rng {key = priv, scheme = sch, data = msg}
                in PkiKey.verifyTlsScheme {key = pub, scheme = sch, data = msg, sigBytes = s} end
        in
          PkiKey.equalPublic (pub, spkiRt)
          andalso PkiKey.equalPublic (pub, PkiKey.publicOf pkcs8Rt)
          andalso PkiKey.equalPublic (pub, PkiKey.publicOf encRt)
          andalso badPw andalso jwkOk andalso tlsOk
        end

      (* PKCS#10 CSR with extensionRequest SANs *)
      val csr = X509Csr.create rng {
        subject = PkiName.fromRfc4514 "CN=acme.example.org,O=Rune",
        key = ed25519, sigAlg = PkiAlg.Ed25519,
        sans = [PkiName.GnDnsName "acme.example.org", PkiName.GnDnsName "www.acme.example.org"],
        extensions = []
      }
      val csrRt = X509Csr.parsePem (X509Csr.encodePem csr)
    in
      check "RSA PKCS#8/PBES2/SPKI/JWK/TLS-PSS" (checkKeyRt (rsaPriv, SOME PkiAlg.TlsRsaPssRsaeSha256));
      check "EC P-256 PKCS#8/PBES2/SPKI/JWK/TLS" (checkKeyRt (ec256, SOME PkiAlg.TlsEcdsaSecp256r1Sha256));
      check "EC P-384 PKCS#8/PBES2/SPKI/JWK/TLS" (checkKeyRt (ec384, SOME PkiAlg.TlsEcdsaSecp384r1Sha384));
      check "EC P-521 PKCS#8/PBES2/SPKI/JWK/TLS" (checkKeyRt (ec521, SOME PkiAlg.TlsEcdsaSecp521r1Sha512));
      check "Ed25519 PKCS#8/PBES2/SPKI/JWK/TLS" (checkKeyRt (ed25519, SOME PkiAlg.TlsEd25519));
      check "Ed448 PKCS#8/PBES2/SPKI/JWK/TLS" (checkKeyRt (ed448, SOME PkiAlg.TlsEd448));
      check "X25519 PKCS#8/PBES2/SPKI/JWK" (checkKeyRt (x25519, NONE));
      check "PKCS#10 CSR PEM roundtrip + PoP + SAN extensionRequest"
        (X509Csr.verifyPop csrRt andalso length (#requestedExtensions csrRt) = 1)
    end

  fun testSecurityRegressions () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-sec-reg-1")
      fun raisesPki f = (ignore (f ()); false) handle PkiConfig.PkiError _ => true
      fun raisesKind (k : PkiConfig.error_kind, f) =
        (ignore (f ()); false) handle PkiConfig.PkiError {kind, ...} => kind = k

      (* 1. DN collision resistance (delimiter injection in values) *)
      val dnMulti = PkiName.fromRfc4514 "CN=Root,O=Evil"
      val dnSpoofSlash = PkiName.make [[{oid = PkiOid.organizationName, tag = PkiName.Utf8, value = "Evil/2.5.4.3=Root"}]]
      val dnMultiAtv = PkiName.fromRfc4514 "CN=a+O=b"
      val dnSpoofPlus = PkiName.make [[{oid = PkiOid.commonName, tag = PkiName.Utf8, value = "a+2.5.4.10=b"}]]
      val dnHexEsc = PkiName.fromRfc4514 "CN=A\\20B"

      (* 2. PkiAlg PSS smuggling, digest non-NULL param, weak MGF hash *)
      val pssNoParam = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
        Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.rsassaPss}]}
      val sha256Alg = PkiAlg.encodeHashAlgId PkiAlg.Sha256
      val pssDupField = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
        Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.rsassaPss},
        Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
          Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [sha256Alg]},
          Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [sha256Alg]}
        ]}
      ]}
      val badHashAlg = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
        Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idSha256},
        Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt 1))
      ]}
      val pssWeakMgf = PkiAlg.RsaPss {hash = PkiAlg.Sha256, mgfHash = PkiAlg.Sha1, saltLen = 32}

      (* 3. Ed25519 SPKI with smuggled NULL parameter must fail *)
      val edKp = Ec.ed25519GenerateKey rng
      val edPriv = PkiKey.PrivEd25519 {seed = #seed edKp, pub = #publicKey edKp}
      val badEdSpki = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
        Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
          Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idEd25519},
          Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}
        ]},
        Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], #publicKey edKp]}
      ]})

      (* 4. PBES2 gigantic iterationCount (> 2^64) raises SecurityLimitExceeded, never Overflow *)
      val hugeIter = IntInf.<< (IntInf.fromInt 1, 0w80)
      val hugePbes2Der = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
        Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
          Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idPbes2},
          Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
            Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
              Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idPbkdf2},
              Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = Word8Vector.tabulate (16, fn _ => 0w1)},
                Asn1.toTlv Asn1Config.der (Asn1.Integer hugeIter)
              ]}
            ]},
            Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
              Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.aes256Cbc},
              Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = Word8Vector.tabulate (16, fn _ => 0w2)}
            ]}
          ]}
        ]},
        Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = Word8Vector.tabulate (32, fn _ => 0w3)}
      ]})

      (* 5. MD5-RSA signature with s >= n must be rejected *)
      val rsaPriv = Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 65537}
      val rsaPub = PkiKey.PubRsa (Rsa.publicOf rsaPriv)
      val hugeSig = Word8Vector.tabulate (BigIntCrypto.byteLength (#n (Rsa.publicOf rsaPriv)), fn _ => 0wxFF)

      (* 6. CSR privilege escalation: CSR requesting BasicConstraints cA=true MUST be stripped by issueFromCsr *)
      val t0 = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2026-01-01T00:00:00Z"
      val t1 = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2028-01-01T00:00:00Z"
      val caKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val caCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=CSR Test CA", key = caKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val evilCsr = X509Csr.create rng {
        subject = PkiName.fromRfc4514 "CN=evil.example.com",
        key = edPriv, sigAlg = PkiAlg.Ed25519,
        sans = [PkiName.GnDnsName "evil.example.com"],
        extensions = [X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = true, pathLenConstraint = NONE}}]
      }
      val issuedFromEvil = X509Builder.issueFromCsr rng {
        csr = evilCsr, issuerCert = caCert, issuerKey = caKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1,
        extraExtensions = [X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = false, pathLenConstraint = NONE}}]
      }

      (* 7. PBES2 AES-256-CBC wrong password that decrypts to valid PKCS#7 pad (0x01)
            must still raise WrongPassword with identical error as bad padding
            (no CBC padding oracle). *)
      val padSalt = Word8Vector.tabulate (16, fn i => Word8.fromInt (i + 1))
      val padIv = Word8Vector.tabulate (16, fn i => Word8.fromInt (i + 17))
      val padKey = Pbkdf2Sha256.derive {password = Byte.stringToBytes "wrong", salt = padSalt, iterations = 1, dkLen = 32}
      val padExpKey = Aes.expandKey padKey
      val validPadGarbageCt = Aes.cbcEncryptPkcs7 {key = padExpKey, iv = padIv, data = Word8Vector.tabulate (15, fn _ => 0wxFF)}
      val badPadCt = Aes.cbcEncrypt {key = padExpKey, iv = padIv, data = Word8Vector.tabulate (16, fn _ => 0w0)}
      fun mkPbes2Der ct =
        Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
          Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
            Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idPbes2},
            Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
              Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idPbkdf2},
                Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                  Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = padSalt},
                  Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt 1)),
                  Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                    Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.hmacWithSha256},
                    Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}
                  ]}
                ]}
              ]},
              Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.aes256Cbc},
                Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = padIv}
              ]}
            ]}
          ]},
          Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = ct}
        ]})
      fun errTuple f =
        (ignore (f ()); NONE)
        handle PkiConfig.PkiError {kind, code, message} => SOME (kind, code, message)
      val errValidPad = errTuple (fn () =>
        PkiKey.parseEncryptedPrivateDer {password = "wrong", der = mkPbes2Der validPadGarbageCt, limits = PkiConfig.defaultLimits})
      val errBadPad = errTuple (fn () =>
        PkiKey.parseEncryptedPrivateDer {password = "wrong", der = mkPbes2Der badPadCt, limits = PkiConfig.defaultLimits})
    in
      check "DN canonicalKey/equal immune to '/' and '+' delimiter injection"
        (not (PkiName.equal (dnMulti, dnSpoofSlash))
         andalso not (PkiName.equal (dnMultiAtv, dnSpoofPlus))
         andalso PkiName.commonNames dnHexEsc = ["A B"]
         andalso raisesPki (fn () => PkiName.fromRfc4514 "CN"));
      check "PkiAlg rejects missing/duplicate PSS params, non-NULL digest param, flags weak MGF"
        (raisesPki (fn () => PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat pssNoParam)
         andalso raisesPki (fn () => PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat pssDupField)
         andalso raisesPki (fn () => PkiAlg.parseHashAlgId badHashAlg)
         andalso PkiAlg.isWeakSigAlg pssWeakMgf);
      check "Ed25519 SPKI rejects smuggled NULL parameter"
        (raisesPki (fn () => PkiKey.parseSpkiDer PkiConfig.defaultLimits badEdSpki));
      check "PBES2 gigantic iterationCount raises SecurityLimitExceeded (not Overflow)"
        (raisesKind (PkiConfig.SecurityLimitExceeded, fn () =>
           PkiKey.parseEncryptedPrivateDer {password = "pw", der = hugePbes2Der, limits = PkiConfig.defaultLimits}));
      check "MD5-RSA rejects s >= n"
        (not (PkiKey.verify {key = rsaPub, alg = PkiAlg.RsaPkcs1 PkiAlg.Md5, data = Byte.stringToBytes "x", sigBytes = hugeSig}));
      check "X509Builder.issueFromCsr strips CSR BasicConstraints cA=true escalation"
        (not (X509.isCa issuedFromEvil) andalso length (X509.subjectAltNames issuedFromEvil) = 1);
      check "PBES2 CBC wrong password with accidental valid PKCS#7 pad raises uniform WrongPassword"
        (errValidPad = errBadPad
         andalso (case errValidPad of SOME (PkiConfig.WrongPassword, _, _) => true | _ => false))
    end

  val tests =
    Test.describe "pki/keys-csr"
      [Test.it "names-and-algs" testNamesAndAlgs,
       Test.it "keys-pbes2-tls-schemes-and-csr" testKeysPbes2TlsSchemesAndCsr,
       Test.it "security-regressions" testSecurityRegressions]
end

structure PkiKeysCsrMain = Main (struct val name = "pki/keys-csr" val tests = PkiKeysCsrTests.tests end)
val () = PkiKeysCsrMain.main ()
