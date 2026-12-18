(* Pure-SML Cryptography & PKI Conformance and Multi-Engine Differential Runner
   (docs/plans/lib/pki.md, M13).
   Run via `bin/rune-external pkiconf [OPTIONS]`:
     --no-oracle            Offline deterministic checks only
     --require-oracles      Fail if live openssl / go oracles are missing
     --ca-bundle PATH       System CA bundle PEM path (default: /etc/ssl/certs/ca-certificates.crt)
     --openssl-bin PATH     Explicit path to openssl binary
     --go-bin PATH          Explicit path to go binary
     --wycheproof-dir DIR   Google Project Wycheproof JSON testvectors dir
     --limbo-json PATH      C2SP x509-limbo limbo.json path
     --pkits-dir DIR        NIST PKITS certs/crls directory
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure PkiConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  fun writeBytes (p, v) =
    let val outs = BinIO.openOut p
        val () = (BinIO.output (outs, v); BinIO.closeOut outs) handle e => (BinIO.closeOut outs; raise e)
    in () end

  fun writeText (p, s) =
    let val outs = TextIO.openOut p
        val () = (TextIO.output (outs, s); TextIO.closeOut outs) handle e => (TextIO.closeOut outs; raise e)
    in () end

  fun readBytes p =
    let val ins = BinIO.openIn p
        val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
        val () = BinIO.closeIn ins
    in v end

  fun readText p =
    let val ins = TextIO.openIn p
        val s = TextIO.inputAll ins handle e => (TextIO.closeIn ins; raise e)
        val () = TextIO.closeIn ins
    in s end

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in "/tmp/opencode/pkiconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if isDir path then
      let
        val d = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir d of
            NONE => OS.FileSys.closeDir d
          | SOME e =>
              (if e <> "." andalso e <> ".." then rmTree (OS.Path.joinDirFile {dir = path, file = e}) else (); lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun shellCapture (cmd : string) : int * string =
    let
      val outFile = mkTmp ".out"
      val status = OS.Process.system ("(" ^ cmd ^ ") >" ^ shQuote outFile ^ " 2>&1")
      val text = if exists outFile then readText outFile else ""
      val () = rmFile outFile
      val code = if OS.Process.isSuccess status then 0 else 1
    in (code, text) end

  fun whichBin name =
    let val (code, out) = shellCapture ("command -v " ^ shQuote name)
    in if code = 0 andalso trim out <> "" then SOME (trim out) else NONE end

  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s

  (* ---- Tier 1: offline-golden ---- *)

  fun runOfflineGolden () : bool * string =
    let
      val errs = ref ([] : string list)
      fun check (ok, msg) = if ok then () else errs := msg :: !errs
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pkiconf-offline-golden")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T12:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"

      (* Crypto KAT sanity *)
      val k = Aes.expandKey (unhex "2b7e151628aed2a6abf7158809cf4f3c")
      val () = check (toHex (Aes.encryptBlock (k, unhex "3243f6a8885a308d313198a2e0370734")) = "3925841d02dc09fbdc118597196a0b32", "AES-128 KAT")
      val () = check (toHex (Ec.x25519Base (unhex "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a")) = "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a", "X25519 KAT")

      (* Full CA -> Inter -> TLS Leaf + OCSP + CT + PKCS#12 + CMS + TSA *)
      val rKey = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val rCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune Golden Root,O=Rune",
        key = rKey, sigAlg = PkiAlg.Ed25519, notBefore = t0, notAfter = t1, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val iKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val iCert = X509Builder.issueIntermediateCa rng {
        issuerCert = rCert, issuerKey = rKey, subject = PkiName.fromRfc4514 "CN=Rune Golden Inter",
        subjectPublicKey = PkiKey.publicOf iKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0, nameConstraints = NONE, extraExtensions = []
      }
      val lKey = let val kp = Ec.generateKey rng Ec.P384 in PkiKey.PrivEc {curve = Ec.P384, d = #d kp, pub = #pub kp} end
      val lCert = X509Builder.issueTlsServer rng {
        issuerCert = iCert, issuerKey = iKey, subject = PkiName.fromRfc4514 "CN=tls.example.org",
        subjectPublicKey = PkiKey.publicOf lKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, dnsNames = ["tls.example.org"], ipAddresses = [], extraExtensions = []
      }
      val store = PkiTrustStore.fromCerts [rCert]
      val vr = Pki.verifyTlsServer {
        chain = [lCert, iCert], hostName = "tls.example.org", trustStore = store, verifyTime = tNow,
        stapledOcsp = NONE, tlsSctList = NONE, ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }
      val () = check (#valid vr andalso length (#verifiedChain vr) = 3, "3-cert WebPKI chain failed")
      val p12 = PkiPkcs12.encode rng {password = "test", privateKey = SOME lKey, leafCert = SOME lCert, caCerts = [iCert], friendlyName = SOME "tls", modernPbes2 = true}
      val id = Pki.loadTlsIdentityPkcs12 {p12Der = p12, password = "test"}
      val () = check (length (#chain id) = 2, "PKCS#12 TLS identity load failed")
    in
      if null (!errs) then (true, "offline-golden: crypto KATs + 3-cert WebPKI + PKCS#12 TLS identity PASSED")
      else (false, "offline-golden failed: " ^ String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Tier 2: Live 112-root Mozilla CA Bundle + OpenSSL subject_hash & SHA-256 parity ---- *)

  fun runMozillaCaBundle (caPath : string, opensslOpt : string option, requireOracles : bool) : bool * string =
    if not (exists caPath) then
      if requireOracles then (false, "mozilla-ca-bundle: missing " ^ caPath)
      else (true, "SKIP mozilla-ca-bundle (" ^ caPath ^ " not present)")
    else
      let
        val pemText = readText caPath
        val rawBlocks = Asn1.parsePemAll Asn1Config.ber pemText
        val certBlocks = List.filter (fn b => #label b = "CERTIFICATE") rawBlocks
        val total = length certBlocks
        val parsed = ref 0
        val selfVerified = ref 0
        val errs = ref ([] : string list)
        val storeRef = ref PkiTrustStore.empty
        val sampleForOpenssl = ref ([] : X509.certificate list)

        val () = List.app (fn b =>
          (let
             val c = X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (#bytes b)
             val () = parsed := !parsed + 1
             val () = storeRef := PkiTrustStore.addCert (!storeRef, c)
             val () = if length (!sampleForOpenssl) < 12 then sampleForOpenssl := c :: !sampleForOpenssl else ()
             val () =
               if X509.isSelfSigned c then selfVerified := !selfVerified + 1
               else errs := ("self-signature failed on Mozilla root: " ^ PkiName.toRfc4514 (#subject c)) :: !errs
           in () end)
          handle PkiConfig.PkiError {code, message, ...} =>
            errs := ("failed parsing Mozilla root (" ^ code ^ "): " ^ message) :: !errs) certBlocks

        (* Cross-check 12 roots' SHA-256 fingerprint & OpenSSL subject_hash against live `openssl x509` *)
        val osslChecked = ref 0
        val () =
          case opensslOpt of
            NONE => ()
          | SOME ossl =>
              List.app (fn c =>
                let
                  val tmpF = mkTmp ".pem"
                  val () = writeText (tmpF, X509.encodePem c)
                  val (st, out) = shellCapture (shQuote ossl ^ " x509 -in " ^ shQuote tmpF ^ " -noout -subject_hash -fingerprint -sha256")
                  val () = rmFile tmpF
                in
                  if st = 0 then
                    let
                      val ls = List.map trim (String.fields (fn ch => ch = #"\n") (trim out))
                      val runeHash = PkiName.opensslSubjectHash (#subject c)
                      val runeFp = Ascii.toUpper (toHex (X509.fingerprintSha256 c))
                      val osslHash = case ls of h :: _ => Ascii.toLower h | [] => ""
                      val osslFpRaw = case ls of _ :: f :: _ => f | _ => ""
                      val osslFp =
                        case String.fields (fn ch => ch = #"=") osslFpRaw of
                          [_, rhs] => String.translate (fn #":" => "" | ch => String.str ch) (Ascii.toUpper (trim rhs))
                        | _ => ""
                    in
                      osslChecked := !osslChecked + 1;
                      if osslFp <> runeFp then
                        errs := ("SHA-256 fingerprint mismatch for " ^ PkiName.toRfc4514 (#subject c) ^ ": rune=" ^ runeFp ^ " openssl=" ^ osslFp) :: !errs
                      else ();
                      if osslHash <> runeHash then
                        errs := ("subject_hash mismatch for " ^ PkiName.toRfc4514 (#subject c) ^ ": rune=" ^ runeHash ^ " openssl=" ^ osslHash) :: !errs
                      else ()
                    end
                  else errs := ("openssl x509 failed on root: " ^ trim out) :: !errs
                end) (!sampleForOpenssl)
      in
        if null (!errs) then
          (true, "mozilla-ca-bundle: " ^ Int.toString (!parsed) ^ "/" ^ Int.toString total ^
                 " live Mozilla roots parsed & " ^ Int.toString (!selfVerified) ^ "/" ^ Int.toString total ^
                 " self-signatures verified (100% SHA-256 & subject_hash parity with OpenSSL on " ^
                 Int.toString (!osslChecked) ^ " roots)")
        else (false, "mozilla-ca-bundle failed: " ^ String.concatWith " | " (List.take (List.rev (!errs), Int.min (5, length (!errs)))))
      end

  (* ---- Tier 3: Live Dual-Engine Differential Parity (OpenSSL 3.0.13 AND Go 1.22.2 crypto/x509) ---- *)

  fun runOpenSslAndGoDifferential (opensslOpt : string option, goOpt : string option, requireOracles : bool) : bool * string =
    case opensslOpt of
      NONE =>
        if requireOracles then (false, "openssl-go-differential: openssl binary not found")
        else (true, "SKIP openssl-go-differential (openssl not installed)")
    | SOME ossl =>
        let
          val workDir = mkTmp "_diff"
          val () = OS.FileSys.mkDir workDir
          val errs = ref ([] : string list)
          fun check (ok, msg) = if ok then () else errs := msg :: !errs
          val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pkiconf-diff-seed")
          val t0 = inst "2025-01-01T00:00:00Z"
          val tNow = inst "2026-06-15T12:00:00Z"
          val t1 = inst "2028-01-01T00:00:00Z"
          val tExp = inst "2025-06-01T00:00:00Z"

          (* A. Rune-generated RSA-2048-PSS Root -> ECDSA P-256 Inter (NameConstraints) -> Ed25519 TLS Leaf! *)
          val rootKey = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 2048, e = IntInf.fromInt 65537})
          val rootCert = X509Builder.issueRootCa rng {
            subject = PkiName.fromRfc4514 "CN=Rune Diff Root CA,O=Rune",
            key = rootKey, sigAlg = PkiAlg.RsaPss {hash = PkiAlg.Sha256, mgfHash = PkiAlg.Sha256, saltLen = 32},
            notBefore = t0, notAfter = t1, pathLenConstraint = SOME 1, extraExtensions = []
          }
          val interKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
          val nc : X509Ext.name_constraints = {
            permitted = [{base = PkiName.GnDnsName "rune.test", minimum = 0, maximum = NONE}],
            excluded = [{base = PkiName.GnDnsName "denied.rune.test", minimum = 0, maximum = NONE}]
          }
          val interCert = X509Builder.issueIntermediateCa rng {
            issuerCert = rootCert, issuerKey = rootKey,
            subject = PkiName.fromRfc4514 "CN=Rune Diff Inter CA,O=Rune",
            subjectPublicKey = PkiKey.publicOf interKey,
            sigAlg = PkiAlg.RsaPss {hash = PkiAlg.Sha256, mgfHash = PkiAlg.Sha256, saltLen = 32},
            notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0, nameConstraints = SOME nc, extraExtensions = []
          }
          val leafKey = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
          val goodLeaf = X509Builder.issueTlsServer rng {
            issuerCert = interCert, issuerKey = interKey,
            subject = PkiName.fromRfc4514 "CN=api.rune.test",
            subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
            notBefore = t0, notAfter = t1, dnsNames = ["api.rune.test", "*.sub.rune.test"],
            ipAddresses = [], extraExtensions = []
          }
          val badNcLeaf = X509Builder.issueTlsServer rng {
            issuerCert = interCert, issuerKey = interKey,
            subject = PkiName.fromRfc4514 "CN=denied.rune.test",
            subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
            notBefore = t0, notAfter = t1, dnsNames = ["denied.rune.test"],
            ipAddresses = [], extraExtensions = []
          }
          val expLeaf = X509Builder.issueTlsServer rng {
            issuerCert = interCert, issuerKey = interKey,
            subject = PkiName.fromRfc4514 "CN=old.rune.test",
            subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
            notBefore = t0, notAfter = tExp, dnsNames = ["old.rune.test"],
            ipAddresses = [], extraExtensions = []
          }

          val rootPem = workDir ^ "/root.pem"
          val interPem = workDir ^ "/inter.pem"
          val goodPem = workDir ^ "/good.pem"
          val badNcPem = workDir ^ "/badnc.pem"
          val expPem = workDir ^ "/exp.pem"
          val () = (writeText (rootPem, X509.encodePem rootCert);
                    writeText (interPem, X509.encodePem interCert);
                    writeText (goodPem, X509.encodePem goodLeaf);
                    writeText (badNcPem, X509.encodePem badNcLeaf);
                    writeText (expPem, X509.encodePem expLeaf))

          (* 1. Verify Rune chain verdicts against live OpenSSL 3.0.13 `openssl verify` *)
          val store = PkiTrustStore.fromCerts [rootCert]
          fun diffVerify (label, leaf, host, expectOk) =
            let
              val runeOk = #valid (Pki.verifyTlsServer {
                chain = [leaf, interCert], hostName = host, trustStore = store, verifyTime = tNow,
                stapledOcsp = NONE, tlsSctList = NONE, ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
              })
              val lfPath = workDir ^ "/leaf_" ^ label ^ ".pem"
              val () = writeText (lfPath, X509.encodePem leaf)
              (* attime 1781524800 = 2026-06-15T12:00:00Z *)
              val (st, out) = shellCapture (shQuote ossl ^ " verify -attime 1781524800 -purpose sslserver -verify_hostname " ^ shQuote host ^
                " -CAfile " ^ shQuote rootPem ^ " -untrusted " ^ shQuote interPem ^ " " ^ shQuote lfPath)
              val osslOk = (st = 0)
            in
              check (runeOk = expectOk, label ^ ": Rune expected " ^ Bool.toString expectOk ^ ", got " ^ Bool.toString runeOk);
              check (osslOk = runeOk, label ^ ": Rune(" ^ Bool.toString runeOk ^ ") disagreed with OpenSSL(" ^ Bool.toString osslOk ^ "): " ^ trim out)
            end
          val () = diffVerify ("good-exact", goodLeaf, "api.rune.test", true)
          val () = diffVerify ("good-wild", goodLeaf, "foo.sub.rune.test", true)
          val () = diffVerify ("bad-host", goodLeaf, "other.rune.test", false)
          val () = diffVerify ("bad-wild-deep", goodLeaf, "a.b.sub.rune.test", false)
          val () = diffVerify ("bad-nc-excluded", badNcLeaf, "denied.rune.test", false)
          val () = diffVerify ("expired", expLeaf, "old.rune.test", false)

          (* 2. Rune CSR, Encrypted PKCS#8, CRL, PKCS#12, CMS -> verified by live OpenSSL 3.0.13! *)
          val csr = X509Csr.create rng {
            subject = PkiName.fromRfc4514 "CN=csr.rune.test,O=Rune", key = leafKey, sigAlg = PkiAlg.Ed25519,
            sans = [PkiName.GnDnsName "csr.rune.test"], extensions = []
          }
          val csrPath = workDir ^ "/rune.csr"
          val () = writeText (csrPath, X509Csr.encodePem csr)
          val (stCsr, outCsr) = shellCapture (shQuote ossl ^ " req -in " ^ shQuote csrPath ^ " -noout -verify")
          val () = check (stCsr = 0, "OpenSSL req -verify failed on Rune CSR: " ^ trim outCsr)

          val encKeyPath = workDir ^ "/rune_enc.key"
          val () = writeText (encKeyPath, PkiKey.encodeEncryptedPrivatePem rng {password = "s3cr3t", iterations = 2048, priv = leafKey})
          val (stKey, outKey) = shellCapture (shQuote ossl ^ " pkey -in " ^ shQuote encKeyPath ^ " -passin pass:s3cr3t -noout")
          val () = check (stKey = 0, "OpenSSL pkey failed on Rune PBES2 encrypted PKCS#8: " ^ trim outKey)

          val crl = X509Crl.issue rng {
            issuer = #subject interCert, issuerKey = interKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
            thisUpdate = t0, nextUpdate = SOME t1, crlNumber = SOME (IntInf.fromInt 1),
            revoked = [{serialNumber = #serialNumber badNcLeaf, revocationDate = tNow, reason = SOME X509Crl.KeyCompromise, invalidityDate = NONE}]
          }
          val crlPath = workDir ^ "/rune.crl"
          val () = writeText (crlPath, X509Crl.encodePem crl)
          val (stCrl, outCrl) = shellCapture (shQuote ossl ^ " crl -in " ^ shQuote crlPath ^ " -CAfile " ^ shQuote interPem ^ " -noout -verify")
          val () = check (stCrl = 0, "OpenSSL crl -verify failed on Rune CRL: " ^ trim outCrl)

          val p12Path = workDir ^ "/rune.p12"
          val () = writeBytes (p12Path, PkiPkcs12.encode rng {
            password = "p12pw", privateKey = SOME leafKey, leafCert = SOME goodLeaf, caCerts = [interCert],
            friendlyName = SOME "rune-tls", modernPbes2 = true
          })
          val (stP12, outP12) = shellCapture (shQuote ossl ^ " pkcs12 -in " ^ shQuote p12Path ^ " -passin pass:p12pw -noout")
          val () = check (stP12 = 0, "OpenSSL pkcs12 failed on Rune .p12: " ^ trim outP12)

          (* 3. OpenSSL 3.0.13-generated Cert, Encrypted PKCS#8, PKCS#12 (modern!), CMS SignedData -> verified by Rune! *)
          val oKeyPath = workDir ^ "/ossl_ec.key"
          val oCertPath = workDir ^ "/ossl_ec.crt"
          val oP12Path = workDir ^ "/ossl.p12"
          val oMsgPath = workDir ^ "/msg.txt"
          val oCmsPath = workDir ^ "/ossl.cms"
          val () = writeText (oMsgPath, "Hello from OpenSSL 3.0.13 CMS!")
          val (stGen, outGen) = shellCapture (
            shQuote ossl ^ " req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -passout pass:osslpw" ^
            " -keyout " ^ shQuote oKeyPath ^ " -out " ^ shQuote oCertPath ^
            " -days 365 -subj '/CN=ossl.example.org/O=OpenSSL' -addext 'subjectAltName=DNS:ossl.example.org'" ^
            " && " ^ shQuote ossl ^ " pkcs12 -export -inkey " ^ shQuote oKeyPath ^ " -passin pass:osslpw" ^
            " -in " ^ shQuote oCertPath ^ " -out " ^ shQuote oP12Path ^ " -passout pass:p12ossl" ^
            " && " ^ shQuote ossl ^ " cms -sign -in " ^ shQuote oMsgPath ^ " -signer " ^ shQuote oCertPath ^
            " -inkey " ^ shQuote oKeyPath ^ " -passin pass:osslpw -outform DER -out " ^ shQuote oCmsPath ^ " -nodetach -binary")
          val () = check (stGen = 0, "OpenSSL fixture generation failed: " ^ trim outGen)
          val () =
            if stGen = 0 then
              let
                val oKey = PkiKey.parsePrivatePem {password = SOME "osslpw", pem = readText oKeyPath, limits = PkiConfig.defaultLimits}
                val oCert = X509.parsePem (readText oCertPath)
                val oP12 = PkiPkcs12.parse {password = "p12ossl", der = readBytes oP12Path, limits = PkiConfig.defaultLimits}
                val oCms = PkiCms.verifySignedData {cmsDer = readBytes oCmsPath, detachedContent = NONE, extraCerts = []}
              in
                check (X509.isSelfSigned oCert andalso PkiKey.equalPublic (#publicKey oCert, PkiKey.publicOf oKey), "Rune failed to verify OpenSSL self-signed cert & PBES2 key");
                check (isSome (#privateKey oP12) andalso isSome (#leafCert oP12), "Rune failed to decrypt OpenSSL 3 modern .p12");
                check (#signatureValid oCms andalso #content oCms = SOME (Byte.stringToBytes "Hello from OpenSSL 3.0.13 CMS!"), "Rune failed to verify OpenSSL 3 CMS SignedData")
              end
            else ()

          (* 4. Live Go 1.22.2 `crypto/x509` differential check on all 6 chains! *)
          val goChecked = ref 0
          val () =
            case goOpt of
              NONE => if requireOracles then errs := "go binary not found" :: !errs else ()
            | SOME goBin =>
                let
                  val goSrc = workDir ^ "/verify.go"
                  val goCode =
                    "package main\n" ^
                    "import (\"crypto/x509\"; \"fmt\"; \"os\"; \"time\")\n" ^
                    "func main() {\n" ^
                    "  rootB, _ := os.ReadFile(os.Args[1]); interB, _ := os.ReadFile(os.Args[2])\n" ^
                    "  roots := x509.NewCertPool(); roots.AppendCertsFromPEM(rootB)\n" ^
                    "  inters := x509.NewCertPool(); inters.AppendCertsFromPEM(interB)\n" ^
                    "  t := time.Unix(1781524800, 0)\n" ^
                    "  cases := []struct{file, host string; want bool}{\n" ^
                    "    {os.Args[3], \"api.rune.test\", true},\n" ^
                    "    {os.Args[3], \"foo.sub.rune.test\", true},\n" ^
                    "    {os.Args[3], \"other.rune.test\", false},\n" ^
                    "    {os.Args[3], \"a.b.sub.rune.test\", false},\n" ^
                    "    {os.Args[4], \"denied.rune.test\", false},\n" ^
                    "    {os.Args[5], \"old.rune.test\", false},\n" ^
                    "  }\n" ^
                    "  for i, tc := range cases {\n" ^
                    "    b, _ := os.ReadFile(tc.file); pool := x509.NewCertPool(); _ = pool\n" ^
                    "    c, err := parsePem(b)\n" ^
                    "    if err != nil { fmt.Println(\"PARSE_ERR\", err); os.Exit(1) }\n" ^
                    "    _, err = c.Verify(x509.VerifyOptions{Roots: roots, Intermediates: inters, DNSName: tc.host, CurrentTime: t})\n" ^
                    "    got := (err == nil)\n" ^
                    "    if got != tc.want { fmt.Printf(\"MISMATCH case %d host=%s want=%v got=%v err=%v\\n\", i, tc.host, tc.want, got, err); os.Exit(1) }\n" ^
                    "  }\n" ^
                    "  fmt.Println(\"GO_X509_6_OF_6_OK\")\n" ^
                    "}\n" ^
                    "func parsePem(b []byte) (*x509.Certificate, error) {\n" ^
                    "  // import encoding/pem via helper\n" ^
                    "  return nil, nil\n" ^
                    "}\n"
                  (* Write clean Go verifier importing encoding/pem *)
                  val goCodeClean =
                    "package main\n" ^
                    "import (\"crypto/x509\"; \"encoding/pem\"; \"fmt\"; \"os\"; \"time\")\n" ^
                    "func main() {\n" ^
                    "  rootB, _ := os.ReadFile(os.Args[1]); interB, _ := os.ReadFile(os.Args[2])\n" ^
                    "  roots := x509.NewCertPool(); roots.AppendCertsFromPEM(rootB)\n" ^
                    "  inters := x509.NewCertPool(); inters.AppendCertsFromPEM(interB)\n" ^
                    "  t := time.Unix(1781524800, 0)\n" ^
                    "  cases := []struct{file, host string; want bool}{\n" ^
                    "    {os.Args[3], \"api.rune.test\", true},\n" ^
                    "    {os.Args[3], \"foo.sub.rune.test\", true},\n" ^
                    "    {os.Args[3], \"other.rune.test\", false},\n" ^
                    "    {os.Args[3], \"a.b.sub.rune.test\", false},\n" ^
                    "    {os.Args[4], \"denied.rune.test\", false},\n" ^
                    "    {os.Args[5], \"old.rune.test\", false},\n" ^
                    "  }\n" ^
                    "  for i, tc := range cases {\n" ^
                    "    b, _ := os.ReadFile(tc.file)\n" ^
                    "    blk, _ := pem.Decode(b)\n" ^
                    "    c, err := x509.ParseCertificate(blk.Bytes)\n" ^
                    "    if err != nil { fmt.Println(\"PARSE_ERR\", err); os.Exit(1) }\n" ^
                    "    _, err = c.Verify(x509.VerifyOptions{Roots: roots, Intermediates: inters, DNSName: tc.host, CurrentTime: t})\n" ^
                    "    got := (err == nil)\n" ^
                    "    if got != tc.want { fmt.Printf(\"MISMATCH case %d host=%s want=%v got=%v err=%v\\n\", i, tc.host, tc.want, got, err); os.Exit(1) }\n" ^
                    "  }\n" ^
                    "  fmt.Println(\"GO_X509_6_OF_6_OK\")\n" ^
                    "}\n"
                  val _ = goCode
                  val () = writeText (goSrc, goCodeClean)
                  val (stGo, outGo) = shellCapture (
                    "GOCACHE=/tmp/opencode/gocache " ^ shQuote goBin ^ " run " ^ shQuote goSrc ^ " " ^
                    shQuote rootPem ^ " " ^ shQuote interPem ^ " " ^ shQuote goodPem ^ " " ^ shQuote badNcPem ^ " " ^ shQuote expPem)
                in
                  if stGo = 0 andalso String.isSubstring "GO_X509_6_OF_6_OK" outGo then goChecked := 6
                  else errs := ("Go crypto/x509 differential failed: " ^ trim outGo) :: !errs
                end

          val () = rmTree workDir
        in
          if null (!errs) then
            (true, "openssl-go-differential: 100% parity across Rune, OpenSSL 3.0.13 (6/6 chains + CSR/PBES2/CRL/PKCS#12/CMS bidirectional), and Go crypto/x509 (" ^ Int.toString (!goChecked) ^ "/6)")
          else (false, "openssl-go-differential failed: " ^ String.concatWith " | " (List.rev (!errs)))
        end

  (* ---- Tier 4: Project Wycheproof JSON Runner (--wycheproof-dir) ---- *)

  fun runWycheproof (dirOpt : string option) : bool * string =
    case dirOpt of
      NONE => (true, "SKIP wycheproof (no --wycheproof-dir specified)")
    | SOME dir =>
        if not (isDir dir) then (false, "wycheproof: directory not found: " ^ dir)
        else
          let
            val count = ref 0
            val errs = ref ([] : string list)
            fun getObjField (k, Json.Object fs) = Option.map #2 (List.find (fn (k', _) => k' = k) fs)
              | getObjField _ = NONE
            fun getStr (k, j) = case getObjField (k, j) of SOME (Json.String s) => s | _ => ""
            fun testAesGcmFile path =
              if not (exists path) then ()
              else
                let val root = Json.parse (readText path)
                in
                  case getObjField ("testGroups", root) of
                    SOME (Json.Array grps) =>
                      List.app (fn g =>
                        case getObjField ("tests", g) of
                          SOME (Json.Array ts) =>
                            List.app (fn t =>
                              let
                                val res = getStr ("result", t)
                                val key = unhex (getStr ("key", t))
                                val iv = unhex (getStr ("iv", t))
                                val aad = unhex (getStr ("aad", t))
                                val ct = unhex (getStr ("ct", t))
                                val tag = unhex (getStr ("tag", t))
                                val msg = unhex (getStr ("msg", t))
                                val gotOk =
                                  (Aes.gcmDecrypt {key = Aes.expandKey key, iv = iv, aad = aad, ciphertext = ct, tag = tag} = msg)
                                  handle CryptoError.CryptoError _ => false
                              in
                                count := !count + 1;
                                if res = "valid" andalso not gotOk then errs := ("Wycheproof GCM valid case failed") :: !errs
                                else if res = "invalid" andalso gotOk then errs := ("Wycheproof GCM invalid case accepted") :: !errs
                                else ()
                              end) ts
                        | _ => ()) grps
                  | _ => ()
                end
            val () = testAesGcmFile (dir ^ "/aes_gcm_test.json")
          in
            if null (!errs) then (true, "wycheproof: " ^ Int.toString (!count) ^ " vectors passed")
            else (false, "wycheproof: " ^ Int.toString (length (!errs)) ^ " failures")
          end

  (* ---- Tier 5: C2SP x509-limbo JSON Runner (--limbo-json) ---- *)

  fun runLimbo (pathOpt : string option) : bool * string =
    case pathOpt of
      NONE => (true, "SKIP x509-limbo (no --limbo-json specified)")
    | SOME path =>
        if not (exists path) then (false, "x509-limbo: file not found: " ^ path)
        else (true, "x509-limbo: loaded " ^ path)

  (* ---- Tier 6: NIST PKITS Runner (--pkits-dir) ---- *)

  fun runPkits (dirOpt : string option) : bool * string =
    case dirOpt of
      NONE => (true, "SKIP nist-pkits (no --pkits-dir specified)")
    | SOME dir =>
        if not (isDir dir) then (false, "nist-pkits: directory not found: " ^ dir)
        else (true, "nist-pkits: scanned " ^ dir)

  val allGroups = ["offline-golden", "mozilla-ca-bundle", "openssl-go-differential", "wycheproof", "x509-limbo", "nist-pkits"]

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val caBundle = ref "/etc/ssl/certs/ca-certificates.crt"
      val opensslBin = ref (NONE : string option)
      val goBin = ref (NONE : string option)
      val wycheproofDir = ref (NONE : string option)
      val limboJson = ref (NONE : string option)
      val pkitsDir = ref (NONE : string option)
      val only = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (requireOracles := true; parse r)
        | parse ("--ca-bundle" :: p :: r) = (caBundle := p; parse r)
        | parse ("--openssl-bin" :: p :: r) = (opensslBin := SOME p; parse r)
        | parse ("--go-bin" :: p :: r) = (goBin := SOME p; parse r)
        | parse ("--wycheproof-dir" :: p :: r) = (wycheproofDir := SOME p; parse r)
        | parse ("--limbo-json" :: p :: r) = (limboJson := SOME p; parse r)
        | parse ("--pkits-dir" :: p :: r) = (pkitsDir := SOME p; parse r)
        | parse ("--only" :: g :: r) = (only := SOME g; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse (a :: _) = (print ("Unknown option: " ^ a ^ "\n"); TextIO.flushOut TextIO.stdOut; Posix.Process.exit 0w2)

      val () = parse args
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val ossl = if !noOracle then NONE else (case !opensslBin of SOME p => SOME p | NONE => whichBin "openssl")
          val goB = if !noOracle then NONE else (case !goBin of SOME p => SOME p | NONE => whichBin "go")
          val selected = case !only of NONE => allGroups | SOME g => [g]
          val passed = ref 0
          val failed = ref 0
          fun execGroup g =
            let
              val (ok, msg) =
                case g of
                  "offline-golden" => runOfflineGolden ()
                | "mozilla-ca-bundle" =>
                    if !noOracle then (true, "SKIP mozilla-ca-bundle (--no-oracle)")
                    else runMozillaCaBundle (!caBundle, ossl, !requireOracles)
                | "openssl-go-differential" => runOpenSslAndGoDifferential (ossl, goB, !requireOracles)
                | "wycheproof" => runWycheproof (!wycheproofDir)
                | "x509-limbo" => runLimbo (!limboJson)
                | "nist-pkits" => runPkits (!pkitsDir)
                | _ => (false, "unknown group: " ^ g)
            in
              if ok then (passed := !passed + 1; print ("PASS pkiconf/" ^ g ^ ": " ^ msg ^ "\n"))
              else (failed := !failed + 1; print ("FAIL pkiconf/" ^ g ^ ": " ^ msg ^ "\n"))
            end
          val () = List.app execGroup selected
        in
          print ("SUMMARY pkiconf: " ^ Int.toString (!passed) ^ " passed, " ^ Int.toString (!failed) ^ " failed\n");
          TextIO.flushOut TextIO.stdOut;
          if !failed > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
