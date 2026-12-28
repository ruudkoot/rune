(* libraries: test/unit binary calendar asn1 crypto *)
(* Unit tests for X509Crl (+ delta CRL), X509Ocsp (+ TLS stapling & Must-Staple),
   PkiCt (RFC 6962 SCTs), PkiPkcs12 (modern PBES2 & legacy 3DES/RC2), PkiCms
   (SignedData, .p7b, EnvelopedData), and PkiTsa (RFC 3161)
   (docs/plans/lib/pki.md, M9-M10, M12). *)
structure PkiEcosystemTests =
struct
  fun check msg b = Expect.that (msg, b)
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s

  fun testCrlOcspCtPkcs12CmsTsa () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-eco-seed")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T12:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"

      val caKey = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 65537})
      val caCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune Eco CA,O=Rune",
        key = caKey, sigAlg = PkiAlg.RsaPkcs1 PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val leafKey = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val leafCert = X509Builder.issueTlsServer rng {
        issuerCert = caCert, issuerKey = caKey,
        subject = PkiName.fromRfc4514 "CN=eco.example.org",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.RsaPkcs1 PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, dnsNames = ["eco.example.org"], ipAddresses = [],
        extraExtensions = [X509Ext.make {critical = false, value = X509Ext.ExtTlsFeature [5]}] (* OCSP Must-Staple! *)
      }

      (* 1. CRL + Delta CRL *)
      val baseCrl = X509Crl.issue rng {
        issuer = #subject caCert, issuerKey = caKey, sigAlg = PkiAlg.RsaPkcs1 PkiAlg.Sha256,
        thisUpdate = t0, nextUpdate = SOME t1, crlNumber = SOME (IntInf.fromInt 1),
        revoked = [{serialNumber = #serialNumber leafCert, revocationDate = t0, reason = SOME X509Crl.CertificateHold, invalidityDate = NONE}]
      }
      val deltaCrl = X509Crl.issue rng {
        issuer = #subject caCert, issuerKey = caKey, sigAlg = PkiAlg.RsaPkcs1 PkiAlg.Sha256,
        thisUpdate = tNow, nextUpdate = SOME t1, crlNumber = SOME (IntInf.fromInt 2),
        revoked = [{serialNumber = #serialNumber leafCert, revocationDate = tNow, reason = SOME X509Crl.RemoveFromCrl, invalidityDate = NONE}]
      }
      val mergedCrl = X509Crl.mergeDelta {base = baseCrl, delta = deltaCrl}

      (* 2. OCSP Request, Delegated Responder, Stapling & Must-Staple *)
      val cid = X509Ocsp.makeCertId {hash = PkiAlg.Sha256, issuer = caCert, subject = leafCert}
      val nonce = Byte.stringToBytes "1234567890abcdef"
      val reqDer = X509Ocsp.buildRequest {certIds = [cid], nonce = SOME nonce}
      val ocspKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val ocspCert = X509Builder.issue rng {
        serialNumber = NONE, issuer = #subject caCert, issuerKey = caKey, issuerCert = SOME caCert,
        subject = PkiName.fromRfc4514 "CN=Rune OCSP Responder",
        subjectPublicKey = PkiKey.publicOf ocspKey, sigAlg = PkiAlg.RsaPkcs1 PkiAlg.Sha256,
        notBefore = t0, notAfter = t1,
        extensions = [
          X509Ext.make {critical = false, value = X509Ext.ExtExtKeyUsage [PkiOid.ekuOcspSigning]},
          X509Ext.make {critical = false, value = X509Ext.ExtOcspNoCheck}
        ]
      }
      val respDer = X509Ocsp.issueBasicResponse rng {
        responderCert = ocspCert, responderKey = ocspKey, sigAlg = PkiAlg.Ed25519,
        producedAt = tNow,
        responses = [{certId = cid, status = X509Ocsp.Good, thisUpdate = t0, nextUpdate = SOME t1}],
        nonce = SOME nonce, includeCerts = [ocspCert]
      }
      val stapleOk = X509Ocsp.verifyStapled {responseDer = respDer, subject = leafCert, issuer = caCert, verifyTime = tNow, expectedNonce = SOME nonce}

      (* 3. Certificate Transparency SCT (RFC 6962) *)
      val ctLogKey = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val ctLog = PkiCt.makeLog (PkiKey.publicOf ctLogKey)
      val sct = PkiCt.issueSct rng {logKey = ctLogKey, cert = leafCert, origin = PkiCt.TlsOrOcsp, timestampMs = IntInf.fromInt 1781524800000}
      val sctListBytes = PkiCt.encodeSctList [sct]
      val store = PkiTrustStore.fromCerts [caCert]
      val baseOpts = PkiVerify.defaultWebPkiOptions {trustStore = store, verifyTime = tNow}
      val vResOk = PkiVerify.verify {
        profile = #profile baseOpts, verifyTime = tNow, trustStore = store, intermediates = [],
        requiredEku = SOME PkiOid.ekuServerAuth, host = SOME (PkiHost.parseHostId "eco.example.org"),
        allowCommonNameFallback = false, minRsaBits = 1024, allowSha1 = false,
        requireCtScts = 1, ctLogs = [ctLog], stapledOcsp = SOME respDer, tlsSctList = SOME sctListBytes,
        crls = [mergedCrl], revocationMode = PkiVerify.StapledOcspOnly, fetchCrl = NONE, fetchOcsp = NONE,
        spkiPinsSha256 = [], initialPolicySet = [PkiOid.anyPolicy], requireExplicitPolicy = false,
        inhibitPolicyMapping = false, inhibitAnyPolicy = false, limits = PkiConfig.defaultLimits
      } leafCert
      (* Without stapled OCSP, Must-Staple leaf MUST fail! *)
      val vResNoStaple = PkiVerify.verify {
        profile = #profile baseOpts, verifyTime = tNow, trustStore = store, intermediates = [],
        requiredEku = SOME PkiOid.ekuServerAuth, host = SOME (PkiHost.parseHostId "eco.example.org"),
        allowCommonNameFallback = false, minRsaBits = 1024, allowSha1 = false,
        requireCtScts = 0, ctLogs = [], stapledOcsp = NONE, tlsSctList = NONE,
        crls = [], revocationMode = PkiVerify.StapledOcspOnly, fetchCrl = NONE, fetchOcsp = NONE,
        spkiPinsSha256 = [], initialPolicySet = [PkiOid.anyPolicy], requireExplicitPolicy = false,
        inhibitPolicyMapping = false, inhibitAnyPolicy = false, limits = PkiConfig.defaultLimits
      } leafCert

      (* 4. PKCS#12 modern PBES2 AND legacy RC2-40 roundtrips *)
      val p12Mod = PkiPkcs12.encode rng {password = "p12pass", privateKey = SOME leafKey, leafCert = SOME leafCert, caCerts = [caCert], friendlyName = SOME "eco-tls", modernPbes2 = true}
      val bMod = PkiPkcs12.parse {password = "p12pass", der = p12Mod, limits = PkiConfig.defaultLimits}
      val p12Leg = PkiPkcs12.encode rng {password = "legpass", privateKey = SOME leafKey, leafCert = SOME leafCert, caCerts = [caCert], friendlyName = SOME "legacy", modernPbes2 = false}
      val bLeg = PkiPkcs12.parse {password = "legpass", der = p12Leg, limits = PkiConfig.defaultLimits}

      (* 5. CMS SignedData (attached + detached), .p7b, EnvelopedData *)
      val payload = Byte.stringToBytes "Signed CMS document payload"
      val cmsDet = PkiCms.signData rng {
        contentType = PkiOid.cmsData, content = payload, detached = true,
        signerCert = leafCert, signerKey = leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        extraCerts = [caCert], signingTime = SOME tNow
      }
      val cmsVer = PkiCms.verifySignedData {cmsDer = cmsDet, detachedContent = SOME payload, extraCerts = []}
      val p7b = PkiCms.encodeCertsOnly [leafCert, caCert]
      val envDer = PkiCms.encryptEnvelopedData rng {recipientCert = caCert, plaintext = payload}
      val envPt = PkiCms.decryptEnvelopedData rng {recipientKey = caKey, cmsDer = envDer}

      (* 6. RFC 3161 Time-Stamp Protocol *)
      val tsaReq = PkiTsa.buildRequest {hash = PkiAlg.Sha256, message = payload, nonce = SOME (IntInf.fromInt 777), certReq = true}
      val tsaResp = PkiTsa.issueResponse rng {
        tsaCert = caCert, tsaKey = caKey, sigAlg = PkiAlg.RsaPkcs1 PkiAlg.Sha256,
        policy = Asn1Oid.parse "1.2.3.4.1", hash = PkiAlg.Sha256, message = payload,
        serialNumber = IntInf.fromInt 99, genTime = tNow, nonce = SOME (IntInf.fromInt 777)
      }
      val tstOpt = PkiTsa.verifyResponse {respDer = tsaResp, message = payload, expectedNonce = SOME (IntInf.fromInt 777), extraCerts = []}
    in
      check "CRL signature & delta RemoveFromCrl"
        (X509Crl.verifySignature {crl = baseCrl, issuerKey = #publicKey caCert}
         andalso (case X509Crl.checkCert (baseCrl, #serialNumber leafCert) of X509Crl.Revoked _ => true | _ => false)
         andalso (case X509Crl.checkCert (mergedCrl, #serialNumber leafCert) of X509Crl.NotRevoked => true | _ => false));
      check "OCSP request + delegated Ed25519 responder stapled Good" (Word8Vector.length reqDer > 20 andalso stapleOk = SOME X509Ocsp.Good);
      check "WebPKI + OCSP Must-Staple + CT SCT passes" (#valid vResOk andalso #validScts vResOk = 1);
      check "OCSP Must-Staple rejected when staple omitted" (not (#valid vResNoStaple));
      check "PKCS#12 modern PBES2 & legacy RC2 roundtrip"
        (isSome (#privateKey bMod) andalso #friendlyName bMod = SOME "eco-tls"
         andalso isSome (#privateKey bLeg) andalso length (#caCerts bLeg) = 1);
      check "CMS SignedData + .p7b + EnvelopedData"
        (#signatureValid cmsVer andalso length (PkiCms.parseCertsOnly p7b) = 2 andalso envPt = payload);
      check "RFC 3161 TSA request & verified TSTInfo"
        (Word8Vector.length tsaReq > 20 andalso isSome tstOpt andalso #serialNumber (valOf tstOpt) = IntInf.fromInt 99)
    end

  fun testEcosystemSecurityRegressions () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-eco-sec-3")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T12:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      fun mkEd () = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      fun raisesPki f = (ignore (f ()); false) handle PkiConfig.PkiError _ => true

      val caKey = mkEd ()
      val caCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Eco Sec CA", key = caKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val otherCaKey = mkEd ()
      val otherCaCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Other CA", key = otherCaKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val leafKey = mkEd ()
      val leafCert = X509Builder.issueTlsServer rng {
        issuerCert = caCert, issuerKey = caKey, subject = PkiName.fromRfc4514 "CN=leaf.sec.test",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["leaf.sec.test"], ipAddresses = [], extraExtensions = []
      }

      (* 1. X509Crl.mergeDelta rejects mismatched issuer *)
      val crlA = X509Crl.issue rng {
        issuer = #subject caCert, issuerKey = caKey, sigAlg = PkiAlg.Ed25519,
        thisUpdate = t0, nextUpdate = SOME t1, crlNumber = SOME (IntInf.fromInt 1), revoked = []
      }
      val crlB = X509Crl.issue rng {
        issuer = #subject otherCaCert, issuerKey = otherCaKey, sigAlg = PkiAlg.Ed25519,
        thisUpdate = tNow, nextUpdate = SOME t1, crlNumber = SOME (IntInf.fromInt 2), revoked = []
      }

      (* 2. OCSP delegated responder signed by WRONG issuer or with wrong ResponderID rejected; Revoked reason preserved *)
      val cid = X509Ocsp.makeCertId {hash = PkiAlg.Sha256, issuer = caCert, subject = leafCert}
      val rogueOcspKey = mkEd ()
      val rogueOcspCert = X509Builder.issue rng {
        serialNumber = NONE, issuer = #subject otherCaCert, issuerKey = otherCaKey, issuerCert = SOME otherCaCert,
        subject = PkiName.fromRfc4514 "CN=Rogue OCSP", subjectPublicKey = PkiKey.publicOf rogueOcspKey,
        sigAlg = PkiAlg.Ed25519, notBefore = t0, notAfter = t1,
        extensions = [X509Ext.make {critical = false, value = X509Ext.ExtExtKeyUsage [PkiOid.ekuOcspSigning]}]
      }
      val rogueResp = X509Ocsp.issueBasicResponse rng {
        responderCert = rogueOcspCert, responderKey = rogueOcspKey, sigAlg = PkiAlg.Ed25519,
        producedAt = tNow, responses = [{certId = cid, status = X509Ocsp.Good, thisUpdate = t0, nextUpdate = SOME t1}],
        nonce = NONE, includeCerts = [rogueOcspCert]
      }
      val rogueVer = X509Ocsp.verifyStapled {responseDer = rogueResp, subject = leafCert, issuer = caCert, verifyTime = tNow, expectedNonce = NONE}
      val revResp = X509Ocsp.issueBasicResponse rng {
        responderCert = caCert, responderKey = caKey, sigAlg = PkiAlg.Ed25519,
        producedAt = tNow,
        responses = [{certId = cid, status = X509Ocsp.Revoked {revocationTime = t0, reason = SOME X509Crl.KeyCompromise}, thisUpdate = t0, nextUpdate = SOME t1}],
        nonce = NONE, includeCerts = []
      }
      val revVer = X509Ocsp.verifyStapled {responseDer = revResp, subject = leafCert, issuer = caCert, verifyTime = tNow, expectedNonce = NONE}

      (* 3. CT SCT list rejects trailing garbage *)
      val ctLogKey = mkEd ()
      val sct = PkiCt.issueSct rng {logKey = ctLogKey, cert = leafCert, origin = PkiCt.TlsOrOcsp, timestampMs = IntInf.fromInt 1781524800000}
      val sctList = PkiCt.encodeSctList [sct]
      val sctWithTrail = Word8Vector.concat [sctList, Word8Vector.fromList [0w0]]

      (* 4. PKCS#12 empty password roundtrip + Pki.loadTlsIdentityPkcs12 mismatched key rejection *)
      val p12EmptyPw = PkiPkcs12.encode rng {
        password = "", privateKey = SOME leafKey, leafCert = SOME leafCert, caCerts = [caCert],
        friendlyName = SOME "empty-pw", modernPbes2 = true
      }
      val bEmptyPw = PkiPkcs12.parse {password = "", der = p12EmptyPw, limits = PkiConfig.defaultLimits}
      val p12Mismatch = PkiPkcs12.encode rng {
        password = "pw", privateKey = SOME otherCaKey, leafCert = SOME leafCert, caCerts = [],
        friendlyName = NONE, modernPbes2 = true
      }

      (* 5. CMS SignedData contentType substitution attack MUST fail! *)
      val payload = Byte.stringToBytes "not really a TSTInfo"
      val cmsDataDer = PkiCms.signData rng {
        contentType = PkiOid.cmsData, content = payload, detached = false,
        signerCert = leafCert, signerKey = leafKey, sigAlg = PkiAlg.Ed25519,
        extraCerts = [], signingTime = SOME tNow
      }
      (* Swap outer EncapsulatedContentInfo eContentType OID from cmsData -> idCtTstInfo without re-signing *)
      val tamperedCms =
        case Asn1.parseTlvDer cmsDataDer of
          Asn1.TlvConstructed {tag = tg0, children = [ctOid, Asn1.TlvConstructed {tag = tg1, children = [
            Asn1.TlvConstructed {tag = tg2, children = v :: dAlgs :: Asn1.TlvConstructed {tag = tg3, children = _ :: eciRest} :: sdRest}
          ]}]} =>
            Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = tg0, children = [ctOid, Asn1.TlvConstructed {tag = tg1, children = [
              Asn1.TlvConstructed {tag = tg2, children = v :: dAlgs :: Asn1.TlvConstructed {tag = tg3, children =
                Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.idCtTstInfo} :: eciRest} :: sdRest}
            ]}]})
        | _ => cmsDataDer
      val tamperedVer = PkiCms.verifySignedData {cmsDer = tamperedCms, detachedContent = NONE, extraCerts = []}

      (* 6. TSA response signed by a serverAuth-only leaf cert (lacking id-kp-timeStamping EKU) MUST be rejected! *)
      val badTsaResp = PkiTsa.issueResponse rng {
        tsaCert = leafCert, tsaKey = leafKey, sigAlg = PkiAlg.Ed25519,
        policy = Asn1Oid.parse "1.2.3.4.1", hash = PkiAlg.Sha256, message = payload,
        serialNumber = IntInf.fromInt 100, genTime = tNow, nonce = SOME (IntInf.fromInt 1)
      }
      val badTsaVer = PkiTsa.verifyResponse {respDer = badTsaResp, message = payload, expectedNonce = SOME (IntInf.fromInt 1), extraCerts = []}
    in
      check "X509Crl.mergeDelta rejects mismatched issuer"
        (raisesPki (fn () => X509Crl.mergeDelta {base = crlA, delta = crlB}));
      check "OCSP rejects rogue-issuer delegated responder and preserves Revoked reason"
        (rogueVer = NONE
         andalso (case revVer of SOME (X509Ocsp.Revoked {reason = SOME X509Crl.KeyCompromise, ...}) => true | _ => false));
      check "PkiCt.parseSctList rejects trailing garbage bytes"
        (length (PkiCt.parseSctList sctList) = 1 andalso null (PkiCt.parseSctList sctWithTrail));
      check "PKCS#12 empty password roundtrips and loadTlsIdentityPkcs12 rejects mismatched key/cert"
        (isSome (#privateKey bEmptyPw) andalso isSome (#leafCert bEmptyPw)
         andalso raisesPki (fn () => Pki.loadTlsIdentityPkcs12 {p12Der = p12Mismatch, password = "pw"}));
      check "CMS SignedData rejects eContentType substitution attack (attrContentType mismatch)"
        (not (#signatureValid tamperedVer));
      check "RFC 3161 TSA rejects signer cert with non-timeStamping EKU (serverAuth)"
        (badTsaVer = NONE)
    end

  val tests = Test.describe "pki/ecosystem" [
    Test.it "crl-ocsp-ct-p12-cms-tsa" testCrlOcspCtPkcs12CmsTsa,
    Test.it "ecosystem-security-regressions" testEcosystemSecurityRegressions
  ]
end

structure PkiEcosystemMain = Main (struct val name = "pki/ecosystem" val tests = PkiEcosystemTests.tests end)
val () = PkiEcosystemMain.main ()
