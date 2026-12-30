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
                      Hex.encode (Asn1Doc.toBytes d0) = Hex.encode origDer)
      (* Keep exact original tbs raw bytes *)
      val tbsRaw0 = valOf (Asn1Doc.rawSlice (d0, Asn1Path.parse "[0]"))
      (* Edit ONLY the signature bits at [2] -- tbs at [0] and alg at [1] MUST stay byte-identical *)
      val newSig = Asn1Build.bitStringFromBools [false, true, true, true, true, true, true, true, true, false]
      val d1 = Asn1Doc.setValue (d0, Asn1Path.parse "[2]", newSig)
      val tbsRaw1 = valOf (Asn1Doc.rawSlice (d1, Asn1Path.parse "[0]"))
      val stats = Asn1Doc.diffStats d1
      (* BER indefinite-length zero-edit identity & surgical update preserving indefinite framing *)
      val indefBer = valOf (Hex.decode "308002010104034142430000")
      val b0 = Asn1Doc.parseBer indefBer
      val () = check ("BER indefinite zero-edit byte identity",
                      Hex.encode (Asn1Doc.toBytes b0) = Hex.encode indefBer)
      val b1 = Asn1Doc.setValue (b0, Asn1Path.parse "[0]", Asn1Build.int 99)
      val b1Bytes = Asn1Doc.toBytes b1
      val () = check ("BER surgical edit preserves indefinite 30 80 ... 00 00 framing",
                      Hex.encodeUpper b1Bytes = "308002016304034142430000")
    in
      check ("untouched tbsCertificate slice is byte-for-byte identical after edit",
             Hex.encode tbsRaw0 = Hex.encode tbsRaw1);
      check ("diffStats reports preserved bytes & 1 modified leaf + ancestor",
             #rewrittenNodes stats = 2 andalso #preservedBytes stats >= Word8Vector.length tbsRaw0);
      (* Cursor equivalence *)
      let
        val c0 = Asn1Cursor.fromDoc d0
        val c2 = valOf (Asn1Cursor.nthChild (c0, 2))
        val c2' = Asn1Cursor.replaceValue (c2, newSig)
        val dViaCursor = Asn1Cursor.toDoc c2'
      in
        check ("Asn1Cursor edit matches Asn1Doc.setValue byte-for-byte",
               Hex.encode (Asn1Doc.toBytes dViaCursor) = Hex.encode (Asn1Doc.toBytes d1))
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
      check ("diffStats preserves >80% of emitted bytes",
             #preservedBytes st1 * 100 >= #totalBytes st1 * 80);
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
      val binPath = OS.FileSys.tmpName ()
      val asnPath = OS.FileSys.tmpName ()
      val orig = Asn1.encodeDer (Asn1.Sequence [Asn1Build.int 1, Asn1Build.int 2])
      val () = Asn1.writeFile (binPath, orig)
      val stBin = Asn1Doc.updateFile Asn1Config.der binPath (fn d =>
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
             #rewrittenNodes stBin = 2 andalso Asn1.equal (reloaded, Asn1.Sequence [Asn1Build.int 1, Asn1Build.int 42]));
      check ("atomic .asn schema updateFile succeeds",
             #insertedNodes stAsn = 1 andalso String.isSubstring "y BOOLEAN OPTIONAL" (Asn1SchemaDoc.toString reloadedAsn))
    end

  fun testAsn1PatchAndCursorLinear () =
    let
      (* Asn1Patch over TLV, Doc, and Value *)
      val aTlv = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 1, Asn1Build.utf8String "x"])
      val bTlv = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 2, Asn1Build.utf8String "y", Asn1.Bool true])
      val pTlv = Asn1Patch.diff (aTlv, bTlv)
      val patchedTlv = Asn1Patch.apply (pTlv, aTlv)
      val dA = Asn1Doc.parseDer (Asn1.encodeDer (Asn1.Sequence [Asn1Build.int 1, Asn1Build.utf8String "x"]))
      val dB = Asn1Doc.parseDer (Asn1.encodeDer (Asn1.Sequence [Asn1Build.int 9, Asn1Build.utf8String "x"]))
      val pDoc = Asn1Patch.diffDoc (dA, dB)
      val dPatched = Asn1Patch.applyDoc (pDoc, dA)
      val vA = Asn1.Sequence [Asn1Build.int 10, Asn1Build.int 20]
      val vB = Asn1.Sequence [Asn1Build.int 10, Asn1Build.int 30]
      val pVal = Asn1Patch.diffValue Asn1Config.der (vA, vB)
      val vPatched = Asn1Patch.applyValue Asn1Config.der (pVal, vA)
      val int2 = Asn1.toTlv Asn1Config.der (Asn1Build.int 2)
      val testErr =
        (ignore (Asn1Patch.apply ([Asn1Patch.Test {path = Asn1Path.parse "[0]", tlv = int2}], aTlv)); false)
        handle Asn1Pos.Asn1Error _ => true
      val manual = Asn1Patch.apply (
        [Asn1Patch.Test {path = Asn1Path.parse "[0]", tlv = Asn1.toTlv Asn1Config.der (Asn1Build.int 1)},
         Asn1Patch.Copy {from = Asn1Path.parse "[0]", path = Asn1Path.parse "[2]"},
         Asn1Patch.Move {from = Asn1Path.parse "[0]", path = Asn1Path.parse "[1]"},
         Asn1Patch.Add {path = Asn1Path.parse "[0]", tlv = int2},
         Asn1Patch.Replace {path = Asn1Path.parse "[0]", tlv = Asn1.toTlv Asn1Config.der (Asn1Build.int 3)},
         Asn1Patch.Remove {path = Asn1Path.parse "[1]"}], aTlv)

      (* O(N) sequential sibling traversal on Asn1Cursor (600 children) *)
      val nTlv = 600
      val bigDer = Asn1.encodeDer (Asn1.Sequence (List.tabulate (nTlv, Asn1Build.int)))
      val cRoot = Asn1Cursor.fromDoc (Asn1Doc.parseDer bigDer)
      fun walkTlvFwd (c, acc) =
        case Asn1Cursor.nextSibling c of SOME c' => walkTlvFwd (c', acc + 1) | NONE => (c, acc)
      fun walkTlvBack (c, acc) =
        case Asn1Cursor.prevSibling c of SOME c' => walkTlvBack (c', acc + 1) | NONE => (c, acc)
      val (tlvLast, tlvFwd) = walkTlvFwd (valOf (Asn1Cursor.firstChild cRoot), 1)
      val (tlvFirst, tlvBack) = walkTlvBack (tlvLast, 1)

      (* O(N) sequential sibling traversal on Asn1SchemaCursor (250 fields) *)
      val nFld = 250
      val bigSchemaSrc =
        "BigSeq DEFINITIONS ::= BEGIN\nBig ::= SEQUENCE {\n"
        ^ String.concatWith ",\n" (List.tabulate (nFld, fn i => "  f" ^ Int.toString i ^ " INTEGER"))
        ^ "\n}\nEND\n"
      val scAssign = valOf (Asn1SchemaCursor.gotoAssignment (Asn1SchemaDoc.parse bigSchemaSrc, "BigSeq", "Big"))
      fun walkScFwd (c, acc) =
        case Asn1SchemaCursor.nextSibling c of SOME c' => walkScFwd (c', acc + 1) | NONE => (c, acc)
      fun walkScBack (c, acc) =
        case Asn1SchemaCursor.prevSibling c of SOME c' => walkScBack (c', acc + 1) | NONE => (c, acc)
      val (scLast, scFwd) = walkScFwd (valOf (Asn1SchemaCursor.firstChild scAssign), 1)
      val (scFirst, scBack) = walkScBack (scLast, 1)
    in
      check ("Asn1Patch.diff/apply TLV roundtrip", Asn1.equalTlv (patchedTlv, bTlv));
      check ("Asn1Patch.diffDoc/applyDoc roundtrip", Asn1.equalTlv (Asn1Doc.toTlv dPatched, Asn1Doc.toTlv dB));
      check ("Asn1Patch.diffValue/applyValue roundtrip", Asn1.equal (vPatched, vB));
      check ("Asn1Patch.Test failure raises Asn1Error", testErr);
      check ("Asn1Patch manual ops", Asn1.equalTlv (manual, Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 3, Asn1Build.int 1, Asn1Build.int 1])));
      check ("Asn1Cursor O(N) sibling traversal",
             tlvFwd = nTlv andalso tlvBack = nTlv
             andalso Asn1.toInt (Asn1.fromTlv Asn1Config.der (Asn1Cursor.node tlvLast)) = SOME (nTlv - 1)
             andalso Asn1.toInt (Asn1.fromTlv Asn1Config.der (Asn1Cursor.node tlvFirst)) = SOME 0);
      check ("Asn1SchemaCursor O(N) sibling traversal",
             scFwd = nFld andalso scBack = nFld
             andalso (case Asn1SchemaCursor.focus scLast of Asn1SchemaCursor.FocusComponent {name, ...} => name = "f" ^ Int.toString (nFld - 1) | _ => false)
             andalso (case Asn1SchemaCursor.focus scFirst of Asn1SchemaCursor.FocusComponent {name, ...} => name = "f0" | _ => false));

      (* B29 regression: insertComponentBefore vs insertComponentAfter respect focus + O(1) batch edits *)
      let
        val seqSrc =
          "B29Mod DEFINITIONS ::= BEGIN\n"
          ^ "-- Header comment\n"
          ^ "Rec ::= SEQUENCE {\n"
          ^ "  a INTEGER, -- keep a\n"
          ^ "  b UTF8String,\n"
          ^ "  c BOOLEAN\n"
          ^ "}\n"
          ^ "END\n"
        val sc0 = valOf (Asn1SchemaCursor.gotoAssignment (Asn1SchemaDoc.parse seqSrc, "B29Mod", "Rec"))
        val scA = valOf (Asn1SchemaCursor.firstChild sc0)
        val scB = valOf (Asn1SchemaCursor.nextSibling scA)
        val compBefore : Asn1Schema.component = {
          name = "preB", typ = Asn1Schema.TInteger {named = []}, optional = false, defaultVal = NONE, extensionGroup = NONE
        }
        val compAfter : Asn1Schema.component = {
          name = "postB", typ = Asn1Schema.TInteger {named = []}, optional = false, defaultVal = NONE, extensionGroup = NONE
        }
        val scBoth = Asn1SchemaCursor.insertComponentAfter (Asn1SchemaCursor.insertComponentBefore (scB, compBefore), compAfter)
        val renderedBoth = Asn1SchemaDoc.toString (Asn1SchemaCursor.toDoc scBoth)
        val namesAfter =
          case Asn1SchemaCursor.focus (valOf (Asn1SchemaCursor.up scBoth)) of
            Asn1SchemaCursor.FocusAssignment (Asn1Schema.TypeAssign {typ = Asn1Schema.TSequence {components, ...}, ...}) =>
              List.map #name components
          | _ => []

        fun addBatch (0, cur) = cur
          | addBatch (k, cur) =
              addBatch (k - 1, Asn1SchemaCursor.insertComponentAfter (cur, {
                name = "x" ^ Int.toString k, typ = Asn1Schema.TBoolean, optional = true, defaultVal = NONE, extensionGroup = NONE
              }))
        val batchDoc = Asn1SchemaCursor.toDoc (addBatch (120, scB))
        val batchStr = Asn1SchemaDoc.toString batchDoc
      in
        check ("B29 insertComponentBefore/After respect cursor focus on middle field",
          namesAfter = ["a", "preB", "b", "postB", "c"]
          andalso String.isSubstring "-- keep a" renderedBoth
          andalso String.isSubstring "-- Header comment" renderedBoth);
        check ("Asn1SchemaCursor O(1) batch edits insert x1..x120 cleanly",
          String.isSubstring "x1 BOOLEAN OPTIONAL" batchStr
          andalso String.isSubstring "x120 BOOLEAN OPTIONAL" batchStr)
      end;

      (* Audit regressions: reencodeDerAt, Move-into-self, Add bounds, multi-token ValueAssign, EXPORTS+addImport, removeField comment, cursor ellipsis *)
      let
        (* BER constructed OCTET STRING + BOOLEAN 0x01 canonicalized by reencodeDerAt *)
        val berDoc = Asn1Doc.parseBer (valOf (Hex.decode "300B0101012406040141040142"))
        val canonDoc = Asn1Doc.reencodeDerAt (Asn1Doc.reencodeDerAt (berDoc, Asn1Path.parse "[0]"), Asn1Path.parse "[1]")
        val () = check ("reencodeDerAt canonicalizes BOOLEAN 0x01 -> 0xFF and constructed OCTET STRING -> primitive",
                        Hex.encodeUpper (Asn1Doc.toBytes canonDoc) = "30070101FF04024142")

        (* Asn1Patch Move into own descendant rejected on apply & applyDoc; out-of-bounds Add rejected on applyDoc *)
        val nested = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1.Sequence [Asn1Build.int 1], Asn1.Sequence [Asn1Build.int 2]])
        val nestedDoc = Asn1Doc.parseDer (Asn1.encodeTlvDer nested)
        val selfMoveTlvErr =
          (ignore (Asn1Patch.apply ([Asn1Patch.Move {from = Asn1Path.parse "[0]", path = Asn1Path.parse "[0]/[0]"}], nested)); false)
          handle Asn1Pos.Asn1Error _ => true
        val selfMoveDocErr =
          (ignore (Asn1Patch.applyDoc ([Asn1Patch.Move {from = Asn1Path.parse "[0]", path = Asn1Path.parse "[0]/[0]"}], nestedDoc)); false)
          handle Asn1Pos.Asn1Error _ => true
        val oobAddDocErr =
          (ignore (Asn1Patch.applyDoc ([Asn1Patch.Add {path = Asn1Path.parse "[99]", tlv = Asn1.toTlv Asn1Config.der Asn1.Null}], nestedDoc)); false)
          handle Asn1Pos.Asn1Error _ => true
        val () = check ("Asn1Patch rejects Move into own descendant and out-of-bounds Add on doc",
                        selfMoveTlvErr andalso selfMoveDocErr andalso oobAddDocErr)

        (* Asn1SchemaDoc: multi-token ValueAssign, EXPORTS + addImport, removeField preserving inline comment *)
        val oidSchSrc =
          "OidMod DEFINITIONS ::= BEGIN\n" ^
          "EXPORTS Rec;\n" ^
          "Rec ::= SEQUENCE {\n" ^
          "  a INTEGER, -- keep a comment\n" ^
          "  b BOOLEAN\n" ^
          "}\n" ^
          "id-demo OBJECT IDENTIFIER ::= { 1 2 3 4 }\n" ^
          "END\n"
        val od0 = Asn1SchemaDoc.parse oidSchSrc
        val od1 = Asn1SchemaDoc.setValue (od0, "OidMod", "id-demo", Asn1Schema.TOid, Asn1Build.oid [1, 2, 3, 5])
        val od2 = Asn1SchemaDoc.addImport (od1, "OidMod", "OtherMod", "OtherType")
        val od3 = Asn1SchemaDoc.removeField (od2, "OidMod", "Rec", "b")
        val out3 = Asn1SchemaDoc.toString od3
        val () = check ("Asn1SchemaDoc edits multi-token OBJECT IDENTIFIER value, inserts IMPORTS after EXPORTS, preserves inline comment on removeField",
                        String.isSubstring "{ 1 2 3 5 }" out3
                        andalso String.isSubstring "EXPORTS Rec;" out3
                        andalso String.isSubstring "IMPORTS" out3
                        andalso String.isSubstring "-- keep a comment" out3
                        andalso not (String.isSubstring "b BOOLEAN" out3)
                        andalso length (Asn1Schema.parseModules Asn1Config.der out3) = 1)

        (* Asn1SchemaCursor preserves `...` on extensible SEQUENCE edits *)
        val extSrc =
          "ExtMod DEFINITIONS ::= BEGIN\n" ^
          "  E ::= SEQUENCE {\n" ^
          "    a INTEGER,\n" ^
          "    ...,\n" ^
          "    b BOOLEAN\n" ^
          "  }\n" ^
          "END\n"
        val ec0 = valOf (Asn1SchemaCursor.gotoAssignment (Asn1SchemaDoc.parse extSrc, "ExtMod", "E"))
        val ec1 = Asn1SchemaCursor.insertComponentAfter (valOf (Asn1SchemaCursor.firstChild ec0),
                    {name = "a2", typ = Asn1Schema.TNull, optional = false, defaultVal = NONE, extensionGroup = NONE})
        val extOut = Asn1SchemaDoc.toString (Asn1SchemaCursor.toDoc ec1)
        val () = check ("Asn1SchemaCursor preserves '...' extension marker when editing extensible SEQUENCE",
                        String.isSubstring "..." extOut andalso String.isSubstring "a2 NULL" extOut
                        andalso String.isSubstring "b BOOLEAN" extOut
                        andalso length (Asn1Schema.parseModules Asn1Config.der extOut) = 1)
      in () end
    end

  val suite = Test.describe "asn1/update" [
    Test.it "binary-and-ber-lossless-cst" testBinaryAndBerLosslessUpdate,
    Test.it "pem-bundle-lossless-update" testPemBundleLosslessUpdate,
    Test.it "schema-doc-lossless-update" testSchemaDocLosslessUpdate,
    Test.it "atomic-file-updates" testAtomicFileUpdates,
    Test.it "patch-and-cursor-linear-siblings" testAsn1PatchAndCursorLinear
  ]
end

structure Asn1UpdateSuiteMain = Main (struct val name = "asn1/update" val tests = Asn1UpdateSuite.suite end)
val () = Asn1UpdateSuiteMain.main ()
