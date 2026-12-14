(* Example: Verify a TLS server certificate chain with stapled OCSP response
   and RFC 6962 Certificate Transparency SCT. *)
structure VerifyChainAndOcspStaple =
struct
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "ocsp-ct-example")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T00:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      val caKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val ca = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Staple CA", key = caKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val leafKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val leaf = X509Builder.issueTlsServer rng {
        issuerCert = ca, issuerKey = caKey, subject = PkiName.fromRfc4514 "CN=secure.example",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["secure.example"], ipAddresses = [],
        extraExtensions = [X509Ext.make {critical = false, value = X509Ext.ExtTlsFeature [5]}]
      }
      val cid = X509Ocsp.makeCertId {hash = PkiAlg.Sha256, issuer = ca, subject = leaf}
      val ocsp = X509Ocsp.issueBasicResponse rng {
        responderCert = ca, responderKey = caKey, sigAlg = PkiAlg.Ed25519, producedAt = tNow,
        responses = [{certId = cid, status = X509Ocsp.Good, thisUpdate = t0, nextUpdate = SOME t1}],
        nonce = NONE, includeCerts = []
      }
      val ctKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val ctLog = PkiCt.makeLog (PkiKey.publicOf ctKey)
      val sct = PkiCt.issueSct rng {logKey = ctKey, cert = leaf, origin = PkiCt.TlsOrOcsp, timestampMs = IntInf.fromInt 1781524800000}
      val vr = Pki.verifyTlsServer {
        chain = [leaf], hostName = "secure.example", trustStore = PkiTrustStore.fromCerts [ca],
        verifyTime = tNow, stapledOcsp = SOME ocsp, tlsSctList = SOME (PkiCt.encodeSctList [sct]),
        ctLogs = [ctLog], requireCtScts = 1, spkiPinsSha256 = []
      }
    in
      print ("valid=" ^ Bool.toString (#valid vr) ^ " scts=" ^ Int.toString (#validScts vr) ^ "\n")
    end
end
val () = VerifyChainAndOcspStaple.main ()
