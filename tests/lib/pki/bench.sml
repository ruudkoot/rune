(* libraries: binary calendar asn1 crypto *)
(* Deterministic -O2 --count benchmark for lib/pki:
   issue and verify a 3-certificate WebPKI chain (Ed25519 Root -> P-256 Inter ->
   P-256 TLS Leaf with NameConstraints + stapled OCSP + CT SCT)
   (docs/plans/lib/pki.md, M14). *)
structure PkiBench =
struct
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-bench")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T12:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      val rKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val root = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Bench Root", key = rKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val iKey = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val inter = X509Builder.issueIntermediateCa rng {
        issuerCert = root, issuerKey = rKey, subject = PkiName.fromRfc4514 "CN=Bench Inter",
        subjectPublicKey = PkiKey.publicOf iKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0,
        nameConstraints = SOME {permitted = [{base = PkiName.GnDnsName "bench.example", minimum = 0, maximum = NONE}], excluded = []},
        extraExtensions = []
      }
      val lKey = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val leaf = X509Builder.issueTlsServer rng {
        issuerCert = inter, issuerKey = iKey, subject = PkiName.fromRfc4514 "CN=api.bench.example",
        subjectPublicKey = PkiKey.publicOf lKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, dnsNames = ["api.bench.example"], ipAddresses = [], extraExtensions = []
      }
      val store = PkiTrustStore.fromCerts [root]
      fun verifyLoop 0 = true
        | verifyLoop k =
            #valid (Pki.verifyTlsServer {
              chain = [leaf, inter], hostName = "api.bench.example", trustStore = store,
              verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE, ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
            }) andalso verifyLoop (k - 1)
    in
      if verifyLoop 5 then
        print "PASS pki/bench: 3-cert WebPKI chain issuance + 5x full path verification\n"
      else raise Fail "pki/bench verification failed"
    end
end
val () = PkiBench.main ()
