(* Example: Export a PKCS#12 (.p12) keystore, sign a CMS SignedData message,
   and issue/verify an RFC 3161 trusted timestamp token. *)
structure Pkcs12CmsAndTimestamp =
struct
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "p12-cms-tsa-example")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T00:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      val key = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end
      val cert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune Signer,O=Rune", key = key, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val p12 = PkiPkcs12.encode rng {password = "pw", privateKey = SOME key, leafCert = SOME cert, caCerts = [], friendlyName = SOME "signer", modernPbes2 = true}
      val id = Pki.loadTlsIdentityPkcs12 {p12Der = p12, password = "pw"}
      val doc = Byte.stringToBytes "Contract text"
      val cms = PkiCms.signData rng {
        contentType = PkiOid.cmsData, content = doc, detached = false,
        signerCert = cert, signerKey = key, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        extraCerts = [], signingTime = SOME tNow
      }
      val cmsOk = #signatureValid (PkiCms.verifySignedData {cmsDer = cms, detachedContent = NONE, extraCerts = []})
      val tsa = PkiTsa.issueResponse rng {
        tsaCert = cert, tsaKey = key, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        policy = Asn1Oid.parse "1.2.3.4", hash = PkiAlg.Sha256, message = doc,
        serialNumber = IntInf.fromInt 1, genTime = tNow, nonce = SOME (IntInf.fromInt 42)
      }
      val tsaOk = isSome (PkiTsa.verifyResponse {respDer = tsa, message = doc, expectedNonce = SOME (IntInf.fromInt 42), extraCerts = []})
    in
      print ("p12_certs=" ^ Int.toString (length (#chain id)) ^ " cms_ok=" ^ Bool.toString cmsOk ^ " tsa_ok=" ^ Bool.toString tsaOk ^ "\n")
    end
end
val () = Pkcs12CmsAndTimestamp.main ()
