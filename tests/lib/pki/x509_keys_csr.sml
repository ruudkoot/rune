(* libraries: test/unit binary calendar asn1 crypto *)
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

  val tests =
    Test.describe "pki/keys-csr"
      [Test.it "names-and-algs" testNamesAndAlgs,
       Test.it "keys-pbes2-tls-schemes-and-csr" testKeysPbes2TlsSchemesAndCsr]
end

structure PkiKeysCsrMain = Main (struct val name = "pki/keys-csr" val tests = PkiKeysCsrTests.tests end)
val () = PkiKeysCsrMain.main ()
