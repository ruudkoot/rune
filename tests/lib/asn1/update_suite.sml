(* libraries: test/unit binary unicode asn1 *)
(* Lossless minimal-diff CST updating tests for both binary/PEM files
   (Asn1Doc + Asn1Cursor) and .asn schema source files (Asn1SchemaDoc +
   Asn1SchemaCursor), including atomic file persistence. *)
structure Asn1UpdateSuite =
struct
  val check = Expect.that

  fun testBinaryAndBerLosslessUpdate () =
    let
      (* Construct a synthetic certificate-like outer SEQUENCE { tbsSeq, algSeq, sigBits } *)
      val tbs = Asn1.Sequence [Asn1Build.int 1, Asn1Build.printableString "CN=Rune", Asn1Build.int 2026]
      val alg = Asn1.Sequence [Asn1Build.oid [1, 2, 840, 113549, 1, 1, 11], Asn1.Null]
      val sigVal = Asn1Build.bitStringFromBools [true, false, true, true, false, false, true, false]
      val origDer = Asn1.encodeDer (Asn1.Sequence [tbs, alg, sigVal])
      val d0 = Asn1Doc.parseDer origDer
      val () = check ("DER zero-edit byte identity",
                      Hex.encodeBytes (Asn1Doc.toBytes d0) = Hex.encodeBytes origDer)
      (* Keep exact original tbs raw bytes *)
      val tbsRaw0 = valOf (Asn1Doc.rawSlice (d0, Asn1Path.parse "[0]"))
      (* Edit ONLY the signature bits at [2] -- tbs at [0] and alg at [1] MUST stay byte-identical *)
      val newSig = Asn1Build.bitStringFromBools [false, true, true, true, true, true, true, true, true, false]
      val d1 = Asn1Doc.setValue (d0, Asn1Path.parse "[2]", newSig)
      val tbsRaw1 = valOf (Asn1Doc.rawSlice (d1, Asn1Path.parse "[0]"))
      val stats = Asn1Doc.diffStats d1
      (* BER indefinite-length zero-edit identity & surgical update preserving indefinite framing *)
      val indefBer = valOf (Hex.decodeBytes "308002010104034142430000")
      val b0 = Asn1Doc.parseBer indefBer
      val () = check ("BER indefinite zero-edit byte identity",
                      Hex.encodeBytes (Asn1Doc.toBytes b0) = Hex.encodeBytes indefBer)
      val b1 = Asn1Doc.setValue (b0, Asn1Path.parse "[0]", Asn1Build.int 99)
      val b1Bytes = Asn1Doc.toBytes b1
      val () = check ("BER surgical edit preserves indefinite 30 80 ... 00 00 framing",
                      Hex.encodeBytesUpper b1Bytes = "308002016304034142430000")
    in
      check ("untouched tbsCertificate slice is byte-for-byte identical after edit",
             Hex.encodeBytes tbsRaw0 = Hex.encodeBytes tbsRaw1);
      check ("diffStats reports preserved bytes & 1 modified node",
             #modifiedNodes stats = 1 andalso #untouchedBytes stats >= Word8Vector.length tbsRaw0);
      (* Cursor equivalence *)
      let
        val c0 = Asn1Cursor.fromDoc d0
        val c2 = valOf (Asn1Cursor.nthChild (c0, 2))
        val c2' = Asn1Cursor.replaceValue (c2, newSig)
        val dViaCursor = Asn1Cursor.toDoc c2'
      in
        check ("Asn1Cursor edit matches Asn1Doc.setValue byte-for-byte",
               Hex.encodeBytes (Asn1Doc.toBytes dViaCursor) = Hex.encodeBytes (Asn1Doc.toBytes d1))
      end
    end

  fun testPemBundleLosslessUpdate () =
    let
      val cert1 = Asn1.encodeDer (Asn1.Sequence [Asn1Build.int 1, Asn1Build.utf8String "Root CA"])
      val cert2 = Asn1.encodeDer (Asn1.Sequence [Asn1Build.int 2, Asn1Build.utf8String "Leaf Cert"])
      val bundleText =
        "# Company CA Trust Bundle\n" ^
        "# Do not strip comments!\n\n" ^
        Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = cert1} ^
        "\n# Leaf certificate below\n" ^
        Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = cert2} ^
        "# EOF footer\n"
      val d0 = Asn1Doc.parsePem bundleText
      val () = check ("PEM bundle zero-edit byte identity", Asn1Doc.toPem d0 = bundleText)
      (* Update ONLY serial number inside PEM block 1 ([0] of #pem[1]) *)
      val d1 = Asn1Doc.setValue (d0, Asn1Path.parse "#pem[1]/[0]", Asn1Build.int 999)
      val out = Asn1Doc.toPem d1
    in
      check ("PEM surgical edit preserves all comments & untouched block 0 verbatim",
             String.isSubstring "# Company CA Trust Bundle" out
             andalso String.isSubstring "# Leaf certificate below" out
             andalso String.isSubstring "# EOF footer" out
             andalso String.isSubstring (Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = cert1}) out);
      check ("PEM surgical edit updated block 1 serial to 999",
             case Asn1Doc.getPemBlock (d1, 1) of
                 SOME blk => Asn1.equal (Asn1.parseDer (#bytes blk),
                                         Asn1.Sequence [Asn1Build.int 999, Asn1Build.utf8String "Leaf Cert"])
               | NONE => false)
    end

  fun testSchemaDocLosslessUpdate () =
    let
      val schemaSrc =
        "-- Protocol v1 schema\n" ^
        "/* Multi-line /* nested */ license header */\n" ^
        "Proto DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n\n" ^
        "-- Main telemetry frame\n" ^
        "Frame ::= SEQUENCE {\n" ^
        "  version INTEGER (1..10), -- protocol version\n" ^
        "  device  UTF8String       -- device identifier\n" ^
        "}\n\n" ^
        "maxSize INTEGER ::= 1024\n\n" ^
        "END\n"
      val sd0 = Asn1SchemaDoc.parse schemaSrc
      val () = check ("Asn1SchemaDoc zero-edit identity", Asn1SchemaDoc.toString sd0 = schemaSrc)
      val extField : Asn1Schema.component = {
        name = "priority",
        typ = Asn1Schema.TInteger {named = []},
        optional = true,
        defaultVal = NONE,
        extensionGroup = SOME 1
      }
      val sd1 = Asn1SchemaDoc.addExtensionField (sd0, "Proto", "Frame", extField)
      val out1 = Asn1SchemaDoc.toString sd1
      val st1 = Asn1SchemaDoc.diffStats sd1
      val compiled1 = Asn1SchemaDoc.compile Asn1Config.der sd1
    in
      check ("addExtensionField preserves license, inline comments & adds comma BEFORE inline comment",
             String.isSubstring "/* Multi-line /* nested */ license header */" out1
             andalso String.isSubstring "device  UTF8String,       -- device identifier" out1
             andalso String.isSubstring "..." out1
             andalso String.isSubstring "priority INTEGER OPTIONAL" out1
             andalso String.isSubstring "maxSize INTEGER ::= 1024" out1);
      check ("updated .asn schema compiles cleanly", isSome (Asn1Schema.lookupType (compiled1, "Frame")));
      check ("diffStats preserves >85% of original bytes",
             #untouchedBytes st1 * 100 >= #originalBytes st1 * 85);
      (* Cursor navigation & edit *)
      let
        val cur = valOf (Asn1SchemaCursor.gotoAssignment (sd0, "Proto", "Frame"))
        val c1 = valOf (Asn1SchemaCursor.firstChild cur)
        val c2 = valOf (Asn1SchemaCursor.nextSibling c1)
        val cur' = Asn1SchemaCursor.insertComponentAfter (c2, extField)
        val outCur = Asn1SchemaDoc.toString (Asn1SchemaCursor.toDoc cur')
      in
        check ("Asn1SchemaCursor navigates fields & inserts cleanly",
               String.isSubstring "priority INTEGER OPTIONAL" outCur)
      end
    end

  fun testAtomicFileUpdates () =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val binPath = "/tmp/opencode/asn1_test_" ^ pid ^ ".der"
      val asnPath = "/tmp/opencode/asn1_test_" ^ pid ^ ".asn"
      val orig = Asn1.encodeDer (Asn1.Sequence [Asn1Build.int 1, Asn1Build.int 2])
      val () = Asn1.writeFile (binPath, orig)
      val stBin = Asn1Doc.updateFile (Asn1Config.der, binPath, fn d =>
        Asn1Doc.setValue (d, Asn1Path.parse "[1]", Asn1Build.int 42))
      val reloaded = Asn1.parseFile Asn1Config.der binPath
      val () = OS.FileSys.remove binPath
      val src = "M DEFINITIONS ::= BEGIN A ::= SEQUENCE { x INTEGER } END\n"
      val () = Asn1SchemaDoc.writeFile (asnPath, Asn1SchemaDoc.parse src)
      val stAsn = Asn1SchemaDoc.updateFile (Asn1Config.der, asnPath, fn d =>
        Asn1SchemaDoc.addField (d, "M", "A", {name = "y", typ = Asn1Schema.TBoolean, optional = true, defaultVal = NONE, extensionGroup = NONE}))
      val reloadedAsn = Asn1SchemaDoc.parseFile Asn1Config.der asnPath
      val () = OS.FileSys.remove asnPath
    in
      check ("atomic binary updateFile succeeds",
             #modifiedNodes stBin = 1 andalso Asn1.equal (reloaded, Asn1.Sequence [Asn1Build.int 1, Asn1Build.int 42]));
      check ("atomic .asn schema updateFile succeeds",
             #modifiedAssignments stAsn = 1 andalso String.isSubstring "y BOOLEAN OPTIONAL" (Asn1SchemaDoc.toString reloadedAsn))
    end

  val suite = Test.describe "asn1/update" [
    Test.it "binary-and-ber-lossless-cst" testBinaryAndBerLosslessUpdate,
    Test.it "pem-bundle-lossless-update" testPemBundleLosslessUpdate,
    Test.it "schema-doc-lossless-update" testSchemaDocLosslessUpdate,
    Test.it "atomic-file-updates" testAtomicFileUpdates
  ]
end

structure Asn1UpdateSuiteMain = Main (struct val name = "asn1/update" val tests = Asn1UpdateSuite.suite end)
val () = Asn1UpdateSuiteMain.main ()
