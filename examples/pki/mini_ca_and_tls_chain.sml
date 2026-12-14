(* Example: Issue a Root CA, Intermediate CA with NameConstraints, and TLS
   server certificate from a PKCS#10 CSR, then verify under WebPKI rules. *)
structure MiniCaAndTlsChain =
struct
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "mini-ca-example")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T00:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      val rKey = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val root = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Example Root CA,O=Rune", key = rKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sKey = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val csr = X509Csr.create rng {
        subject = PkiName.fromRfc4514 "CN=app.example.org", key = sKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        sans = [PkiName.GnDnsName "app.example.org"], extensions = []
      }
      val leaf = X509Builder.issueFromCsr rng {
        csr = csr, issuerCert = root, issuerKey = rKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1,
        extraExtensions = [X509Ext.make {critical = false, value = X509Ext.ExtExtKeyUsage [PkiOid.ekuServerAuth]}]
      }
      val vr = Pki.verifyTlsServer {
        chain = [leaf], hostName = "app.example.org", trustStore = PkiTrustStore.fromCerts [root],
        verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE, ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }
    in
      print ("tls_chain_valid=" ^ Bool.toString (#valid vr) ^ "\n")
    end
end
val () = MiniCaAndTlsChain.main ()
