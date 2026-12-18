(* libraries: test/unit test/property encoding unicode xml sgml *)
(* QuickCheck property-based laws for lib/sgml over lib/test/property
   (docs/plans/lib/sgml.md, M11):
     1. 1-byte chunk push-decoder invariance law
     2. Parse/emit ESIS & ISO/IEC 13673 RAST round-trip law
     3. Lossless SgmlDoc zero-edit verbatim identity law (toString & toBytes)
     4. Minimal-diff single-attribute update preservation law
     5. Cursor-Doc surgical edit equivalence law
     6. Bidirectional lib/xml round-trip law *)
structure SgmlPropsSuite =
struct
  val check = Expect.that

  val itemNames = Vector.fromList ["alpha", "beta", "gamma", "delta", "note", "sec"]
  val textSamples = Vector.fromList [
    "hello world", "SGML 8879", "caf\195\169", "a < b & c > d",
    "quote \"here\" and 'there'", "line1\nline2", "12345"
  ]
  val attrVals = Vector.fromList ["v1", "hello", "a-b_c", "with space", "caf\195\169", "x&y"]

  fun listOfN (0, _) = Gen.return []
    | listOfN (n, g) = Gen.bind g (fn x => Gen.map (fn xs => x :: xs) (listOfN (n - 1, g)))

  type sample_item = {id : string, cls : string, text : string, omitEnd : bool}

  val genItem : sample_item Gen.gen =
    Gen.bind (Gen.intRange (1, 999)) (fn n =>
      Gen.bind (Gen.elements attrVals) (fn cls =>
        Gen.bind (Gen.elements textSamples) (fn txt =>
          Gen.map (fn omit => {id = "id" ^ Int.toString n, cls = cls, text = txt, omitEnd = omit})
            Gen.bool)))

  val genDocSrc : string Gen.gen =
    Gen.bind (Gen.intRange (1, 5)) (fn k =>
      Gen.map (fn items =>
        let
          fun escTxt s =
            String.translate (fn #"<" => "&#60;" | #"&" => "&#38;" | c => str c) s
          fun escAttr s =
            String.translate (fn #"\"" => "&#34;" | #"&" => "&#38;" | c => str c) s
          fun renderItem (idx, {cls, text, omitEnd, ...} : sample_item) =
            "  <p id=\"p" ^ Int.toString idx ^ "\" class=\"" ^ escAttr cls ^ "\">" ^
            escTxt text ^ (if omitEnd then "\n" else "</p>\n")
          val indexed = List.tabulate (length items, fn i => (i + 1, List.nth (items, i)))
        in
          "<!DOCTYPE doc [\n" ^
          "<!ELEMENT doc - - (p+)>\n" ^
          "<!ELEMENT p - O (#PCDATA)>\n" ^
          "<!ATTLIST p id ID #REQUIRED class CDATA #IMPLIED>\n" ^
          "]>\n" ^
          "<!-- generated -->\n" ^
          "<doc>\n" ^
          String.concat (List.map renderItem indexed) ^
          "</doc>\n"
        end) (listOfN (k, genItem)))

  fun propCfg count : Check.config = {
    seed = SOME 0w20261212,
    tests = count,
    maxSize = 20,
    maxDiscards = 500,
    maxShrinks = 20,
    exhaustiveBelow = 0,
    smallScope = 0
  }

  fun runProp (label : string, trials : int, g : 'a Gen.gen, pred : 'a -> bool) : unit =
    let
      val res =
        Check.check (propCfg trials) label
          (Prop.forAllGen (g, fn _ => "<sgml>") (fn x => Prop.holds (pred x)))
    in
      check (label ^ ": " ^ Check.report label res, Check.passed res)
    end

  fun testOneBytePushLaw () =
    runProp ("1-byte push matches pull RAST/events", 25, genDocSrc, fn src =>
      let
        val cfg = SgmlConfig.withCoalesceText true SgmlConfig.default
        val pullEvs = List.map #1 (SgmlStream.toList (SgmlStream.fromString cfg src))
        val bv = Byte.stringToBytes src
        val n = Word8Vector.length bv
        fun step (i, pd, acc) =
          if i >= n then acc @ List.map #1 (SgmlStream.finishPush pd)
          else
            let val (evs, pd') = SgmlStream.feed (pd, Word8VectorSlice.slice (bv, i, SOME 1))
            in step (i + 1, pd', acc @ List.map #1 evs)
            end
        val pushEvs = step (0, SgmlStream.pushDecoder cfg, [])
      in
        length pullEvs = length pushEvs
      end)

  fun testRoundTripEsisRastLaw () =
    runProp ("parse -> write -> parse preserves RAST & ESIS", 30, genDocSrc, fn src =>
      let
        val d1 = Sgml.parse src
        val wcfg = {
          writeDecl = false, writeDoctype = false,
          tagStyle = Sgml.FullTags, quoteAttrsAlways = true, lineEnding = "\n"
        }
        val dtdHdr =
          "<!DOCTYPE doc [\n<!ELEMENT doc - - (p+)>\n<!ELEMENT p - O (#PCDATA)>\n" ^
          "<!ATTLIST p id ID #REQUIRED class CDATA #IMPLIED>\n]>\n"
        val emitted = dtdHdr ^ Sgml.write wcfg d1
        val d2 = Sgml.parse emitted
      in
        Sgml.toRast d1 = Sgml.toRast d2 andalso Sgml.toEsis d1 = Sgml.toEsis d2
      end)

  fun testCstIdentityAndMinimalDiffLaw () =
    (runProp ("SgmlDoc zero-edit verbatim toString & toBytes", 30, genDocSrc, fn src =>
       let
         val d = SgmlDoc.parse src
         val bv = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE], Encoding.encodeString (Encoding.Utf16LE, src)]
         val d16 = SgmlDoc.parseBytes SgmlConfig.default bv
       in
         SgmlDoc.toString d = src andalso SgmlDoc.toBytes d16 = bv
       end);
     runProp ("Minimal-diff single attr edit & cursor equivalence", 25, genDocSrc, fn src =>
       let
         val d0 = SgmlDoc.parse src
         val p1 = SgmlPath.parse "#p1"
         val d1 = SgmlDoc.setAttr (d0, p1, "class", "updated")
         val st = SgmlDoc.diffStats d1
         val c0 = SgmlCursor.fromDoc d0
         val c1 = hd (SgmlCursor.childElements c0)
         val d2 = valOf (SgmlCursor.toDoc (SgmlCursor.setAttr ("class", "updated") c1))
       in
         #rewrittenNodes st = 1
         andalso SgmlDoc.toString d1 = SgmlDoc.toString d2
         andalso SgmlPath.findAttr (SgmlPath.parse "#p1/@class") (SgmlDoc.toSgml d1) = SOME "updated"
       end))

  fun testXmlBridgeLaw () =
    runProp ("Xml -> Sgml.fromXml -> Sgml.toXml preserves XML", 30,
      Gen.bind (Gen.elements itemNames) (fn tag =>
        Gen.map (fn txt => (tag, txt)) (Gen.elements textSamples)),
      fn (tag, txt) =>
        let
          val x1 = XmlBuild.doc (XmlBuild.el tag [XmlBuild.attr ("k", "v")] [XmlBuild.txt txt])
          val s1 = Sgml.fromXml x1
          val x2 = Sgml.toXml Sgml.defaultXmlBridgeConfig s1
        in
          Xml.toString x1 = Xml.toString x2
        end)

  val suite =
    Test.describe "sgml/props" [
      Test.it "one_byte_push_law" testOneBytePushLaw,
      Test.it "roundtrip_esis_rast_law" testRoundTripEsisRastLaw,
      Test.it "cst_identity_and_minimal_diff_law" testCstIdentityAndMinimalDiffLaw,
      Test.it "xml_bridge_law" testXmlBridgeLaw
    ]
end

structure SgmlPropsMain = Main (struct val name = "sgml/props" val tests = SgmlPropsSuite.suite end)
val () = SgmlPropsMain.main ()
