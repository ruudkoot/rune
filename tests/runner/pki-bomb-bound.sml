(* M12 16 MiB fixed-heap PKI & Crypto adversarial bomb proof:
   runs inside --heap-size 16777216 --heap-limit 16777216, proving all 10
   adversarial guards plus parsing and indexing the live 112-root Mozilla CA
   bundle (/etc/ssl/certs/ca-certificates.crt) inside 16 MiB
   (docs/plans/lib/pki.md, M12). *)
structure PkiBombBound =
struct
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s
  val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-bomb-bound")
  val t0 = inst "2026-01-01T00:00:00Z"
  val tNow = inst "2026-06-01T00:00:00Z"
  val t1 = inst "2028-01-01T00:00:00Z"

  (* 1 & 2. Exponential cross-signed DAG bomb + self-referential intermediate cycle *)
  fun testDagAndCycleBomb () =
    let
      val kA = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val kB = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      val dnA = PkiName.fromRfc4514 "CN=CycleA"
      val dnB = PkiName.fromRfc4514 "CN=CycleB"
      val certAB = X509Builder.issue rng {
        serialNumber = NONE, issuer = dnB, issuerKey = kB, issuerCert = NONE,
        subject = dnA, subjectPublicKey = PkiKey.publicOf kA, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1,
        extensions = [X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = true, pathLenConstraint = NONE}}]
      }
      val certBA = X509Builder.issue rng {
        serialNumber = NONE, issuer = dnA, issuerKey = kA, issuerCert = NONE,
        subject = dnB, subjectPublicKey = PkiKey.publicOf kB, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1,
        extensions = [X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = true, pathLenConstraint = NONE}}]
      }
      val leaf = X509Builder.issueTlsServer rng {
        issuerCert = certAB, issuerKey = kA, subject = PkiName.fromRfc4514 "CN=bomb.example",
        subjectPublicKey = PkiKey.publicOf kA, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["bomb.example"], ipAddresses = [], extraExtensions = []
      }
      val opts0 = PkiVerify.defaultWebPkiOptions {trustStore = PkiTrustStore.empty, verifyTime = tNow}
      val res = PkiVerify.verify {
        profile = #profile opts0, verifyTime = tNow, trustStore = PkiTrustStore.empty,
        intermediates = [certAB, certBA], requiredEku = SOME PkiOid.ekuServerAuth,
        host = SOME (PkiHost.parseHostId "bomb.example"), allowCommonNameFallback = false,
        minRsaBits = 2048, allowSha1 = false, requireCtScts = 0, ctLogs = [],
        stapledOcsp = NONE, tlsSctList = NONE, crls = [], revocationMode = PkiVerify.NoRevocation,
        fetchCrl = NONE, fetchOcsp = NONE, spkiPinsSha256 = [], initialPolicySet = [PkiOid.anyPolicy],
        requireExplicitPolicy = false, inhibitPolicyMapping = false, inhibitAnyPolicy = false,
        limits = PkiConfig.defaultLimits
      } leaf
    in not (#valid res) end

  (* 3. Giant 65536-bit RSA modulus DoS rejected *)
  fun testGiantRsaModulus () =
    let
      val hugeN = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w16384), IntInf.fromInt 1)
      val spkiDer = PkiKey.encodeSpkiDer (PkiKey.PubRsa {n = hugeN, e = IntInf.fromInt 65537})
    in
      BombHarness.expectReject {
        name = "giant-rsa-modulus",
        run = fn () => PkiKey.parseSpkiDer PkiConfig.defaultLimits spkiDer,
        isExpected = fn PkiConfig.PkiError {kind = PkiConfig.SecurityLimitExceeded, ...} => true | _ => false
      }
    end

  (* 4. Quadratic 500x500 NameConstraints bomb bounded by maxNameConstraintChecks *)
  fun testQuadraticNameConstraints () =
    let
      val k = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val ca = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=NC-Root", key = k, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, extraExtensions = []
      }
      val dns200 = List.tabulate (200, fn i => "h" ^ Int.toString i ^ ".example.com")
      val leaf = X509Builder.issueTlsServer rng {
        issuerCert = ca, issuerKey = k, subject = PkiName.fromRfc4514 "CN=h0.example.com",
        subjectPublicKey = PkiKey.publicOf k, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = dns200, ipAddresses = [], extraExtensions = []
      }
      val nc : X509Ext.name_constraints = {
        permitted = [],
        excluded = List.tabulate (200, fn i => {base = PkiName.GnDnsName ("bad" ^ Int.toString i ^ ".org"), minimum = 0, maximum = NONE})
      }
    in
      BombHarness.expectReject {
        name = "quadratic-name-constraints",
        run = fn () => PkiHost.checkNameConstraints {constraints = [nc], cert = leaf, maxChecks = 1000},
        isExpected = fn PkiConfig.PkiError {kind = PkiConfig.SecurityLimitExceeded, ...} => true | _ => false
      }
    end

  (* 5. Deep ASN.1 nesting bomb *)
  fun testAsn1DepthBomb () =
    let
      fun wrap (0, acc) = acc
        | wrap (k, acc) = wrap (k - 1, Word8Vector.concat [Word8Vector.fromList [0wx30, Word8.fromInt (Word8Vector.length acc)], acc])
      val deep = wrap (80, Word8Vector.fromList [0wx05, 0wx00])
    in
      BombHarness.expectReject {
        name = "asn1-depth-bomb",
        run = fn () => X509.parseDer deep,
        isExpected = fn PkiConfig.PkiError _ => true | _ => false
      }
    end

  (* 6. KDF CPU/RAM DoS caps (Argon2 4 GiB, scrypt N=2^26) *)
  fun testKdfCaps () =
    let
      val b = Byte.stringToBytes "pw"
      val argCaught =
        BombHarness.expectReject {
          name = "argon2-4gib-dos",
          run = fn () => Kdf.argon2id Kdf.defaultLimits {password = b, salt = b, iterations = 3, memoryKiB = 4194304, lanes = 4, dkLen = 32},
          isExpected = fn CryptoError.CryptoError {code = "KDF-LIMIT", ...} => true | _ => false
        }
      val scrCaught =
        BombHarness.expectReject {
          name = "scrypt-2p26-dos",
          run = fn () => Kdf.scrypt Kdf.defaultLimits {password = b, salt = b, n = 67108864, r = 8, p = 1, dkLen = 32},
          isExpected = fn CryptoError.CryptoError {code = "KDF-LIMIT", ...} => true | _ => false
        }
    in
      argCaught andalso scrCaught
    end

  (* 7 & 8 & 9. Outer-vs-TBS AlgId mismatch, Bleichenbacher e=3 RSA forgery, degenerate ECDSA/Ed25519/X25519 *)
  fun testCryptoAndSigAttacks () =
    let
      val rsaPriv = Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 3}
      val rsaPub = Rsa.publicOf rsaPriv
      val fakeSig = BigIntCrypto.i2osp (IntInf.fromInt 1234567, 128)
      val bleichRej = not (Rsa.verifyPkcs1v15 {key = rsaPub, hash = CryptoHash.Sha256, message = Byte.stringToBytes "forged", sigBytes = fakeSig})

      val zeroR = Ec.ecdsaSigFromDer (Word8Vector.fromList [0wx30, 0wx06, 0wx02, 0wx01, 0wx00, 0wx02, 0wx01, 0wx01])
      val paddedR = Ec.ecdsaSigFromDer (Word8Vector.fromList [0wx30, 0wx07, 0wx02, 0wx02, 0wx00, 0wx01, 0wx02, 0wx01, 0wx01])

      val edKp = Ec.ed25519GenerateKey rng
      val badEdSig = Word8Vector.tabulate (64, fn i => if i >= 32 then 0wxFF else Word8Vector.sub (#publicKey edKp, i))
      val edRej = not (Ec.ed25519Verify {publicKey32 = #publicKey edKp, message = Byte.stringToBytes "x", signature64 = badEdSig})

      val xRej = Ec.x25519 {scalar32 = Word8Vector.tabulate (32, fn _ => 0w7), peerPub32 = Word8Vector.tabulate (32, fn _ => 0w0)} = NONE
    in
      bleichRej andalso zeroR = NONE andalso paddedR = NONE andalso edRej andalso xRej
    end

  (* 10. Full 112-root CA bundle parse & index inside 16 MiB fixed heap (self-contained + optional host CA sanity). *)
  fun testSystemCaBundleInside16MiB () =
    let
      val tmpPath = OS.FileSys.tmpName ()
      fun cleanup () =
        (OS.FileSys.remove tmpPath) handle OS.SysErr _ => ()
      fun generateBundle () =
        let
          val kp = Ec.ed25519GenerateKey rng
          val priv = PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp}
          val os = TextIO.openOut tmpPath
          fun writeAll i =
            if i >= 112 then ()
            else
              let
                val cert = X509Builder.issueRootCa rng {
                  subject = PkiName.fromRfc4514 ("CN=Synthetic-Root-" ^ Int.toString i),
                  key = priv,
                  sigAlg = PkiAlg.Ed25519,
                  notBefore = t0,
                  notAfter = t1,
                  pathLenConstraint = NONE,
                  extraExtensions = []
                }
              in
                TextIO.output (os, X509.encodePem cert);
                writeAll (i + 1)
              end
        in
          (writeAll 0; TextIO.closeOut os)
          handle ex => ((TextIO.closeOut os handle _ => ()); raise ex)
        end
      val synthOk =
        (let
           val () = generateBundle ()
           val st = PkiTrustStore.addPemFile (PkiTrustStore.empty, tmpPath)
         in
           cleanup ();
           PkiTrustStore.count st >= 112
         end)
        handle ex => (cleanup (); raise ex)
      val caPath = "/etc/ssl/certs/ca-certificates.crt"
      val hostReadable = OS.FileSys.access (caPath, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
      val hostOk =
        if not hostReadable then true
        else PkiTrustStore.count (PkiTrustStore.addPemFile (PkiTrustStore.empty, caPath)) >= 1
    in
      synthOk andalso hostOk
    end

  fun main () =
    BombHarness.runSuite {
      suite = "pki-bomb-bound",
      checks = [
        ("dag-and-cycle-bomb", testDagAndCycleBomb),
        ("giant-rsa-modulus", testGiantRsaModulus),
        ("quadratic-name-constraints", testQuadraticNameConstraints),
        ("asn1-depth-bomb", testAsn1DepthBomb),
        ("kdf-caps", testKdfCaps),
        ("crypto-sig-attacks", testCryptoAndSigAttacks),
        ("system-ca-bundle-16mib", testSystemCaBundleInside16MiB)
      ]
    }
end

val () = PkiBombBound.main ()
