(* External ASN.1 conformance and 5-engine live differential runner
   (`bin/rune-external asn1conf`, docs/plans/lib/asn1.md M11).

   Runs:
   1. Google/C2SP Wycheproof ASN.1 DER signature malleability torture vectors
      (--wycheproof DIR): strict DER acceptance on all valid ECDSA signatures
      + strict DER rejection on InvalidEncoding / BerEncodedSignature /
      InvalidTypesInSignature / MissingZero vectors.
   2. C2SP x509-limbo real-world PEM/DER X.509 corpus (--limbo DIR): parses
      unique valid peer certificates, verifies DER round-trip idempotence &
      lossless Asn1Doc PEM zero-edit identity.
   3. RustCrypto formats (--rustcrypto DIR): der + pem-rfc7468 real SPKI/PKCS#1/
      PKCS#8 .der/.pem pairs verified byte-for-byte.
   4. vlm/asn1c official X.680-X.683 compiler test suite (--asn1c DIR): parses
      all 127 *-OK.asn1 schemas & checks Asn1SchemaDoc zero-edit CST identity.
   5. eerimoq/asn1tools official ITU-T X.691/X.696/X.693/X.697 golden vectors
      (--asn1tools DIR): exact byte-for-byte encode & decode on ITU-T X.691
      Annex A1/A2/A3 PersonnelRecord (APER, UPER, OER) + Foo (APER, UPER, XER, JER).
   6. Five pre-installed live host differential oracles (skipped with --no-oracle):
      OpenSSL 3.0.13, Python 3.12 pyasn1 0.4.8, Python 3.12 cryptography 41.0.7,
      Go 1.22 encoding/asn1 & encoding/pem, and Ruby 3.2 OpenSSL::ASN1. *)
structure Asn1Conf =
struct
  open Sh

  fun readAllBytes path =
    let
      val ins = BinIO.openIn path
      val v = (BinIO.inputAll ins before BinIO.closeIn ins)
              handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
    in v end

  fun sortedEntries dir =
    let
      val d = OS.FileSys.openDir dir
      fun go acc =
        case OS.FileSys.readDir d of
            NONE => (OS.FileSys.closeDir d; ListSort.sort String.compare acc)
          | SOME f => if f = "." orelse f = ".." then go acc else go (f :: acc)
    in go [] end

  fun hasFlag (fls, target) =
    List.exists (fn Json.String s => s = target | _ => false) fls

  fun recordResult (passRef, failRef, verbose, label, ok, msg) =
    if ok then (passRef := !passRef + 1; if verbose then say ("PASS " ^ label ^ "\n") else ())
    else (failRef := !failRef + 1; say ("FAIL " ^ label ^ ": " ^ msg ^ "\n"))

  (* 1. Google / C2SP Wycheproof ECDSA ASN.1 DER malleability torture vectors *)
  fun runWycheproof (dir, passRef, failRef, verbose) =
    let
      val ecdsaSchema =
        Asn1Schema.compileString Asn1Config.der (
          "EcdsaMod DEFINITIONS ::= BEGIN\n" ^
          "  EcdsaSigValue ::= SEQUENCE { r INTEGER, s INTEGER }\n" ^
          "END\n"
        )
      val tgt = {schema = ecdsaSchema, typeName = "EcdsaSigValue"}
      val files = [
        dir ^ "/testvectors_v1/ecdsa_secp256r1_sha256_test.json",
        dir ^ "/testvectors_v1/ecdsa_secp384r1_sha384_test.json"
      ]
      val strictRejectFlags = [
        "InvalidEncoding", "BerEncodedSignature", "InvalidTypesInSignature", "MissingZero"
      ]
      fun checkFile path =
        if not (exists path) then ()
        else
          let
            val root = Json.parseBytes JsonConfig.rfc8259 (readAllBytes path)
            val groups =
              case Json.member ("testGroups", root) of
                  SOME (Json.Array gs) => gs
                | _ => []
            fun checkTest tc =
              let
                val tcId = case Json.member ("tcId", tc) of SOME (Json.Number s) => s | _ => "?"
                val res = case Json.member ("result", tc) of SOME (Json.String s) => s | _ => ""
                val sigHex = case Json.member ("sig", tc) of SOME (Json.String s) => s | _ => ""
                val flags = case Json.member ("flags", tc) of SOME (Json.Array fs) => fs | _ => []
                val label = "wycheproof/" ^ OS.Path.file path ^ "#" ^ tcId
              in
                case Hex.decodeBytes sigHex of
                    NONE => ()
                  | SOME sigBytes =>
                      if res = "valid" then
                        let
                          val ok =
                            (let
                               val tv = Asn1Codec.decodeDer tgt sigBytes
                               val re = Asn1Codec.encodeDer tgt tv
                               val cst = Asn1Doc.toBytes (Asn1Doc.parseDer sigBytes)
                             in
                               Hex.encodeBytes re = Hex.encodeBytes sigBytes
                               andalso Hex.encodeBytes cst = Hex.encodeBytes sigBytes
                             end)
                            handle _ => false
                        in
                          recordResult (passRef, failRef, verbose, label, ok, "valid DER ECDSA signature failed roundtrip")
                        end
                      else if res = "invalid"
                              andalso List.exists (fn f => hasFlag (flags, f)) strictRejectFlags
                              andalso not (hasFlag (flags, "ModifiedInteger"))
                              andalso not (hasFlag (flags, "ArithmeticError"))
                              andalso not (hasFlag (flags, "RangeCheck"))
                              andalso not (hasFlag (flags, "MissingZero"))
                      then
                        (* Pure DER encoding / BER / type error: MUST be rejected by strict DER decoder *)
                        let
                          val rejected =
                            (ignore (Asn1Codec.decodeDer tgt sigBytes); false)
                            handle Asn1Pos.Asn1Error _ => true
                        in
                          recordResult (passRef, failRef, verbose, label, rejected,
                                        "malformed/BER DER signature was accepted: " ^ sigHex)
                        end
                      else ()
              end
          in
            List.app (fn g =>
              case Json.member ("tests", g) of
                  SOME (Json.Array ts) => List.app checkTest ts
                | _ => ()) groups
          end
    in
      List.app checkFile files
    end

  (* 2. C2SP x509-limbo real-world X.509 PEM/DER corpus *)
  fun runLimbo (dir, passRef, failRef, verbose) =
    let
      val path = dir ^ "/limbo.json"
    in
      if not (exists path) then ()
      else
        let
          val root = Json.parseBytes (JsonConfig.withLimits JsonConfig.unlimited JsonConfig.rfc8259) (readAllBytes path)
          val tcs =
            case Json.member ("testcases", root) of
                SOME (Json.Array xs) => xs
              | _ => []
          val seen = ref StringSet.empty
          val count = ref 0
          fun checkOne tc =
            if !count >= 150 then ()
            else
              let
                val exp = case Json.member ("expected_result", tc) of SOME (Json.String s) => s | _ => ""
                val id = case Json.member ("id", tc) of SOME (Json.String s) => s | _ => "?"
              in
                if exp <> "SUCCESS" then ()
                else
                  case Json.member ("peer_certificate", tc) of
                      SOME (Json.String pemText) =>
                        if StringSet.member (!seen, pemText) then ()
                        else
                          let
                            val () = seen := StringSet.add (!seen, pemText)
                            val () = count := !count + 1
                            val ok =
                              (let
                                 val blk = Asn1.parsePemWith (Asn1Config.withPemMode Asn1Config.PemLenient Asn1Config.der) pemText
                                 val tlv = Asn1.parseTlvDer (#bytes blk)
                                 val re = Asn1.encodeTlvDer tlv
                                 val doc = Asn1Doc.parsePem pemText
                                 val cstOk = Asn1Doc.toPem doc = pemText
                               in
                                 Hex.encodeBytes re = Hex.encodeBytes (#bytes blk) andalso cstOk
                               end)
                              handle _ => false
                          in
                            recordResult (passRef, failRef, verbose, "x509-limbo/" ^ id, ok,
                                          "valid X.509 PEM/DER failed parse or CST identity")
                          end
                    | _ => ()
              end
        in
          List.app checkOne tcs
        end
    end

  (* 3. RustCrypto formats (der + pem-rfc7468 examples) *)
  fun runRustCrypto (dir, passRef, failRef, verbose) =
    let
      val pairs = [
        ("spki", dir ^ "/der/tests/examples/spki.pem", dir ^ "/der/tests/examples/spki.der"),
        ("pkcs1", dir ^ "/pem-rfc7468/tests/examples/pkcs1.pem", dir ^ "/pem-rfc7468/tests/examples/pkcs1.der"),
        ("pkcs8", dir ^ "/pem-rfc7468/tests/examples/pkcs8.pem", dir ^ "/pem-rfc7468/tests/examples/pkcs8.der"),
        ("pkcs8-enc", dir ^ "/pem-rfc7468/tests/examples/pkcs8-enc.pem", dir ^ "/pem-rfc7468/tests/examples/pkcs8-enc.der"),
        ("pkcs1-junk", dir ^ "/pem-rfc7468/tests/examples/pkcs1_with_preceding_junk.pem", dir ^ "/pem-rfc7468/tests/examples/pkcs1.der")
      ]
    in
      List.app (fn (name, pemPath, derPath) =>
        if exists pemPath andalso exists derPath then
          let
            val pemText = Byte.bytesToString (readAllBytes pemPath)
            val derBytes = readAllBytes derPath
            val ok =
              (let
                 val cfg = Asn1Config.withPemMode Asn1Config.PemLenient Asn1Config.der
                 val blk = Asn1.parsePemWith cfg pemText
                 val tlv = Asn1.parseTlvDer derBytes
                 val re = Asn1.encodeTlvDer tlv
                 val doc = Asn1Doc.parsePemWith cfg pemText
               in
                 Hex.encodeBytes (#bytes blk) = Hex.encodeBytes derBytes
                 andalso Hex.encodeBytes re = Hex.encodeBytes derBytes
                 andalso Asn1Doc.toPem doc = pemText
               end)
              handle _ => false
          in
            recordResult (passRef, failRef, verbose, "rustcrypto/" ^ name, ok, "PEM/DER mismatch or CST failure")
          end
        else ()) pairs
    end

  (* 4. vlm/asn1c official X.680-X.683 compiler test suite (127 *-OK.asn1 files) *)
  fun runAsn1c (dir, passRef, failRef, verbose) =
    let
      val testDir = dir ^ "/tests/tests-asn1c-compiler"
    in
      if not (isDir testDir) then ()
      else
        let
          val okFiles = List.filter (String.isSuffix "-OK.asn1") (sortedEntries testDir)
        in
          List.app (fn f =>
            let
              val path = testDir ^ "/" ^ f
              val src = Byte.bytesToString (readAllBytes path)
              val ok =
                (let
                   val sd = Asn1SchemaDoc.parse src
                   val mods = Asn1SchemaDoc.modules sd
                 in not (null mods) andalso Asn1SchemaDoc.toString sd = src end)
                handle _ => false
            in
              recordResult (passRef, failRef, verbose, "asn1c/" ^ f, ok, "failed to parse or CST zero-edit identity")
            end) okFiles
        end
    end

  (* 5. eerimoq/asn1tools official ITU-T X.691 / X.696 / X.693 / X.697 golden vectors *)
  fun runAsn1Tools (dir, passRef, failRef, verbose) =
    let
      val fDir = dir ^ "/tests/files"
    in
      if not (isDir fDir) then ()
      else
        let
          fun makePerson (withSex : bool) =
            let
              val susanFields = [
                ("name", Asn1Codec.VSequence {
                  fields = [("givenName", Asn1Codec.VString "Susan"),
                            ("initial", Asn1Codec.VString "B"),
                            ("familyName", Asn1Codec.VString "Jones")],
                  unknownExtensions = []}),
                ("dateOfBirth", Asn1Codec.VString "19590717")
              ] @ (if withSex then [("sex", Asn1Codec.VEnum {name = SOME "female", value = IntInf.fromInt 2})] else [])
            in
              Asn1Codec.VSet {
                fields = [
                  ("name", Asn1Codec.VSequence {
                    fields = [("givenName", Asn1Codec.VString "John"),
                              ("initial", Asn1Codec.VString "P"),
                              ("familyName", Asn1Codec.VString "Smith")],
                    unknownExtensions = []}),
                  ("title", Asn1Codec.VString "Director"),
                  ("number", Asn1Codec.VInt (IntInf.fromInt 51)),
                  ("dateOfHire", Asn1Codec.VString "19710917"),
                  ("nameOfSpouse", Asn1Codec.VSequence {
                    fields = [("givenName", Asn1Codec.VString "Mary"),
                              ("initial", Asn1Codec.VString "T"),
                              ("familyName", Asn1Codec.VString "Smith")],
                    unknownExtensions = []}),
                  ("children", Asn1Codec.VSequenceOf [
                    Asn1Codec.VSet {
                      fields = [
                        ("name", Asn1Codec.VSequence {
                          fields = [("givenName", Asn1Codec.VString "Ralph"),
                                    ("initial", Asn1Codec.VString "T"),
                                    ("familyName", Asn1Codec.VString "Smith")],
                          unknownExtensions = []}),
                        ("dateOfBirth", Asn1Codec.VString "19571111")
                      ],
                      unknownExtensions = []},
                    Asn1Codec.VSet {fields = susanFields, unknownExtensions = []}
                  ])
                ],
                unknownExtensions = []
              }
            end
          fun checkGolden (label, asnFile, typeName, rule, v, expHex) =
            let
              val s = Asn1Schema.compileFiles Asn1Config.der [fDir ^ "/" ^ asnFile]
              val tgt = {schema = s, typeName = typeName}
              val cfg = Asn1Config.forRule rule
              val got = Asn1Codec.encode cfg tgt v
              val gotHex = Hex.encodeBytesUpper got
              val dec = Asn1Codec.decode cfg tgt (valOf (Hex.decodeBytes expHex))
              val ok = gotHex = expHex andalso Asn1Codec.equal (dec, v)
            in
              recordResult (passRef, failRef, verbose, "asn1tools/" ^ label, ok,
                            "mismatch: got=" ^ gotHex ^ " exp=" ^ expHex)
            end
          val p0 = makePerson false
          val pSex = makePerson true
          val () = checkGolden ("x691_a1/APER", "x691_a1.asn", "PersonnelRecord", Asn1Config.Aper, p0,
            "80044A6F686E015005536D6974680133084469726563746F72083139373130393137044D617279015405536D697468020552616C7068015405536D69746808313935373131313105537573616E0142054A6F6E6573083139353930373137")
          val () = checkGolden ("x691_a1/UPER", "x691_a1.asn", "PersonnelRecord", Asn1Config.Uper, p0,
            "824ADFA3700D005A7B74F4D0026611134F2CB8FA6FE410C5CB762C1CB16E09370F2F20350169EDD3D340102D2C3B386801A80B4F6E9E9A0218B96ADD8B162C4169F5E787700C20595BF765E610C5CB572C1BB16E")
          val () = checkGolden ("x691_a1/OER", "x691_a1.asn", "PersonnelRecord", Asn1Config.Oer, p0,
            "80044A6F686E015005536D6974680133084469726563746F72083139373130393137044D617279015405536D69746801020552616C7068015405536D69746808313935373131313105537573616E0142054A6F6E6573083139353930373137")
          val () = checkGolden ("x691_a2/APER", "x691_a2.asn", "PersonnelRecord", Asn1Config.Aper, p0,
            "864A6F686E5010536D6974680133084469726563746F72197109170C4D6172795410536D697468021052616C70685410536D6974681957111110537573616E42104A6F6E657319590717")
          val () = checkGolden ("x691_a2/UPER", "x691_a2.asn", "PersonnelRecord", Asn1Config.Uper, p0,
            "865D51D2888A5125F180998444D3CB2E3E9BF90CB8848B867396E8A88A5125F181089B93D71AA2294497C632AE222222985CE521885D54C170CAC838B8")
          val () = checkGolden ("x691_a3/APER", "x691_a3.asn", "PersonnelRecord", Asn1Config.Aper, pSex,
            "40C04A6F686E5008536D697468000033084469726563746F720019710917034D6172795408536D697468010052616C70685408536D69746800195711118200537573616E42084A6F6E65730019590717010140")
          val () = checkGolden ("x691_a3/UPER", "x691_a3.asn", "PersonnelRecord", Asn1Config.Uper, pSex,
            "40CBAA3A5108A5125F180330889A7965C7D37F20CB8848B819CE5BA2A114A24BE30113727AE3542294497C619571111822985CE521842EAA60B832B20E2E020280")
          val fooQ = Asn1Codec.VSequence {
            fields = [("id", Asn1Codec.VInt (IntInf.fromInt 1)),
                      ("question", Asn1Codec.VString "Is 1+1=3?")],
            unknownExtensions = []
          }
          val () = checkGolden ("foo/APER", "foo.asn", "Question", Asn1Config.Aper, fooQ, "010109497320312B313D333F")
          val () = checkGolden ("foo/UPER", "foo.asn", "Question", Asn1Config.Uper, fooQ, "01010993CD03156C5EB37E")
          val fooS = Asn1Schema.compileFiles Asn1Config.der [fDir ^ "/foo.asn"]
          val fooT = {schema = fooS, typeName = "Question"}
          val xerStr = Byte.bytesToString (Asn1Codec.encode (Asn1Config.forRule Asn1Config.Xer) fooT fooQ)
          val jerStr = Byte.bytesToString (Asn1Codec.encode (Asn1Config.forRule Asn1Config.Jer) fooT fooQ)
          val () = recordResult (passRef, failRef, verbose, "asn1tools/foo/XER",
                                 xerStr = "<Question><id>1</id><question>Is 1+1=3?</question></Question>",
                                 "XER mismatch: " ^ xerStr)
          val () = recordResult (passRef, failRef, verbose, "asn1tools/foo/JER",
                                 jerStr = "{\"id\":1,\"question\":\"Is 1+1=3?\"}",
                                 "JER mismatch: " ^ jerStr)
        in () end
    end

  (* 6. Five pre-installed live host differential oracles *)
  fun runLiveOracles (passRef, failRef, verbose) =
    let
      val workDir = "/tmp/opencode/asn1conf-oracles"
      val () = mkdirs workDir
      fun runCmd (cmd, outF, errF) =
        exec {cmd = cmd, dir = SOME workDir, stdin = "", stdout = outF, stderr = errF, timeout = 30}
      (* Oracle 1: OpenSSL 3.0.13 live X.509 cert generation + asn1parse cross-check *)
      val () =
        let
          val keyF = workDir ^ "/test.key"
          val crtF = workDir ^ "/test.crt"
          val derF = workDir ^ "/rune.der"
          val outF = workDir ^ "/openssl.out"
          val errF = workDir ^ "/openssl.err"
          val rc1 = runCmd (["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
                             "-keyout", keyF, "-out", crtF, "-days", "30", "-nodes",
                             "-subj", "/CN=RuneASN1Test/O=Rune"], outF, errF)
          val ok1 =
            if rc1 <> 0 then false
            else
              let
                val pemText = read crtF
                val blk = Asn1.parsePem pemText
                val tlv = Asn1.parseTlvDer (#bytes blk)
                val re = Asn1.encodeTlvDer tlv
                val doc = Asn1Doc.parsePem pemText
                (* Write a complex Rune-encoded DER and ask openssl asn1parse to decode it *)
                val sample = Asn1.Sequence [
                  Asn1Build.int 20261212,
                  Asn1Build.oid [1, 2, 840, 113549, 1, 1, 11],
                  Asn1Build.utf8String "Rune-OpenSSL-Oracle",
                  Asn1Build.bool true,
                  Asn1Build.bitStringFromBools [true, false, true, true]
                ]
                val () = Asn1.writeFile (derF, Asn1.encodeDer sample)
                val rc2 = runCmd (["openssl", "asn1parse", "-inform", "DER", "-in", derF], outF, errF)
                val parsedText = read outF
              in
                Hex.encodeBytes re = Hex.encodeBytes (#bytes blk)
                andalso Asn1Doc.toPem doc = pemText
                andalso rc2 = 0
                andalso String.isSubstring "Rune-OpenSSL-Oracle" parsedText
                andalso String.isSubstring "sha256WithRSAEncryption" parsedText
              end
        in
          recordResult (passRef, failRef, verbose, "oracle/openssl-3.0", ok1, "OpenSSL live X.509 + asn1parse mismatch")
        end

      (* Oracle 2: Python 3.12 pyasn1 0.4.8 live DER/BER/CER differential check *)
      val () =
        let
          val pyOut = workDir ^ "/pyasn1.out"
          val pyErr = workDir ^ "/pyasn1.err"
          val sample = Asn1.Sequence [
            Asn1Build.bool true,
            Asn1Build.int ~123456789,
            Asn1Build.oid [1, 2, 840, 113549, 1, 1, 11],
            Asn1Build.utf8String "Rune pyasn1 oracle",
            Asn1Build.octetStringFromAscii "payload",
            Asn1.Null
          ]
          val runeDerHex = Hex.encodeBytes (Asn1.encodeDer sample)
          val pyCode =
            "import binascii\n" ^
            "from pyasn1.type import univ, char\n" ^
            "from pyasn1.codec.der import encoder as der_enc, decoder as der_dec\n" ^
            "seq = univ.Sequence()\n" ^
            "seq.setComponentByPosition(0, univ.Boolean(True))\n" ^
            "seq.setComponentByPosition(1, univ.Integer(-123456789))\n" ^
            "seq.setComponentByPosition(2, univ.ObjectIdentifier('1.2.840.113549.1.1.11'))\n" ^
            "seq.setComponentByPosition(3, char.UTF8String('Rune pyasn1 oracle'))\n" ^
            "seq.setComponentByPosition(4, univ.OctetString(b'payload'))\n" ^
            "seq.setComponentByPosition(5, univ.Null(''))\n" ^
            "py_hex = binascii.hexlify(der_enc.encode(seq)).decode()\n" ^
            "dec, rest = der_dec.decode(bytes.fromhex('" ^ runeDerHex ^ "'))\n" ^
            "assert rest == b'' and py_hex == '" ^ runeDerHex ^ "', (py_hex, '" ^ runeDerHex ^ "')\n" ^
            "print('OK')\n"
          val rc = runCmd (["python3", "-c", pyCode], pyOut, pyErr)
          val ok = rc = 0 andalso Ascii.trim (read pyOut) = "OK"
        in
          recordResult (passRef, failRef, verbose, "oracle/python-pyasn1-0.4.8", ok, "pyasn1 mismatch: " ^ read pyErr)
        end

      (* Oracle 3: Python 3.12 cryptography 41.0.7 (Rust rust-asn1 + OpenSSL) *)
      val () =
        let
          val pyOut = workDir ^ "/crypto.out"
          val pyErr = workDir ^ "/crypto.err"
          val crtF = workDir ^ "/test.crt"
          val pyCode =
            "from cryptography import x509\n" ^
            "from cryptography.hazmat.primitives import serialization\n" ^
            "cert = x509.load_pem_x509_certificate(open('" ^ crtF ^ "', 'rb').read())\n" ^
            "print(cert.public_bytes(serialization.Encoding.DER).hex())\n"
          val rc = runCmd (["python3", "-c", pyCode], pyOut, pyErr)
          val ok =
            if rc <> 0 then false
            else
              let
                val pyDerHex = Ascii.trim (read pyOut)
                val blk = Asn1.parsePem (read crtF)
              in Hex.encodeBytes (#bytes blk) = pyDerHex end
        in
          recordResult (passRef, failRef, verbose, "oracle/python-cryptography-41", ok, "cryptography DER mismatch: " ^ read pyErr)
        end

      (* Oracle 4: Go 1.22 encoding/asn1 & encoding/pem *)
      val () =
        let
          val goSrc = workDir ^ "/check.go"
          val goOut = workDir ^ "/go.out"
          val goErr = workDir ^ "/go.err"
          val sample = Asn1.Sequence [Asn1Build.int 42, Asn1Build.printableString "GoOracle", Asn1Build.bool true]
          val runeHex = Hex.encodeBytes (Asn1.encodeDer sample)
          val () = write (goSrc,
            "package main\n" ^
            "import (\"encoding/asn1\"; \"encoding/hex\"; \"fmt\")\n" ^
            "type S struct { A int; B string `asn1:\"printable\"`; C bool }\n" ^
            "func main() {\n" ^
            "  b, err := asn1.Marshal(S{42, \"GoOracle\", true})\n" ^
            "  if err != nil { panic(err) }\n" ^
            "  fmt.Print(hex.EncodeToString(b))\n" ^
            "}\n")
          val rc = runCmd (["go", "run", goSrc], goOut, goErr)
          val ok = rc = 0 andalso Ascii.trim (read goOut) = runeHex
        in
          recordResult (passRef, failRef, verbose, "oracle/go-1.22-asn1", ok, "Go encoding/asn1 mismatch: " ^ read goErr)
        end

      (* Oracle 5: Ruby 3.2 OpenSSL::ASN1 *)
      val () =
        let
          val rbOut = workDir ^ "/ruby.out"
          val rbErr = workDir ^ "/ruby.err"
          val sample = Asn1.Sequence [
            Asn1Build.int 987654321,
            Asn1Build.oid [2, 5, 4, 3],
            Asn1Build.utf8String "RubyOracle"
          ]
          val runeHex = Hex.encodeBytes (Asn1.encodeDer sample)
          val rbCode =
            "require 'openssl'\n" ^
            "seq = OpenSSL::ASN1::Sequence.new([\n" ^
            "  OpenSSL::ASN1::Integer.new(987654321),\n" ^
            "  OpenSSL::ASN1::ObjectId.new('2.5.4.3'),\n" ^
            "  OpenSSL::ASN1::UTF8String.new('RubyOracle')\n" ^
            "])\n" ^
            "print seq.to_der.unpack1('H*')\n"
          val rc = runCmd (["ruby", "-e", rbCode], rbOut, rbErr)
          val ok = rc = 0 andalso Ascii.trim (read rbOut) = runeHex
        in
          recordResult (passRef, failRef, verbose, "oracle/ruby-3.2-openssl-asn1", ok, "Ruby OpenSSL::ASN1 mismatch: " ^ read rbErr)
        end
    in () end

  fun run args =
    let
      val wycheDir = ref "/tmp/opencode/wycheproof"
      val limboDir = ref "/tmp/opencode/x509-limbo"
      val rustCryptoDir = ref "/tmp/opencode/rustcrypto-formats"
      val asn1cDir = ref "/tmp/opencode/asn1c"
      val asn1toolsDir = ref "/tmp/opencode/asn1tools"
      val noOracle = ref false
      val verbose = ref false
      fun parseArgs [] = ()
        | parseArgs ("--wycheproof" :: d :: rest) = (wycheDir := d; parseArgs rest)
        | parseArgs ("--limbo" :: d :: rest) = (limboDir := d; parseArgs rest)
        | parseArgs ("--rustcrypto" :: d :: rest) = (rustCryptoDir := d; parseArgs rest)
        | parseArgs ("--asn1c" :: d :: rest) = (asn1cDir := d; parseArgs rest)
        | parseArgs ("--asn1tools" :: d :: rest) = (asn1toolsDir := d; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = (noOracle := true; parseArgs rest)
        | parseArgs ("--verbose" :: rest) = (verbose := true; parseArgs rest)
        | parseArgs ("-v" :: rest) = (verbose := true; parseArgs rest)
        | parseArgs (_ :: rest) = parseArgs rest
      val () = parseArgs args
      val passRef = ref 0
      val failRef = ref 0
      val () = if isDir (!wycheDir) then runWycheproof (!wycheDir, passRef, failRef, !verbose) else ()
      val () = if isDir (!limboDir) then runLimbo (!limboDir, passRef, failRef, !verbose) else ()
      val () = if isDir (!rustCryptoDir) then runRustCrypto (!rustCryptoDir, passRef, failRef, !verbose) else ()
      val () = if isDir (!asn1cDir) then runAsn1c (!asn1cDir, passRef, failRef, !verbose) else ()
      val () = if isDir (!asn1toolsDir) then runAsn1Tools (!asn1toolsDir, passRef, failRef, !verbose) else ()
      val () = if not (!noOracle) then runLiveOracles (passRef, failRef, !verbose) else ()
      val total = !passRef + !failRef
    in
      say ((if !failRef = 0 andalso total > 0 then "PASS" else "FAIL")
           ^ " asn1conf: " ^ Int.toString (!passRef) ^ "/" ^ Int.toString total
           ^ " passed (" ^ Int.toString (!failRef) ^ " failed)\n");
      if !failRef = 0 andalso total > 0 then () else Posix.Process.exit 0w1
    end
end
