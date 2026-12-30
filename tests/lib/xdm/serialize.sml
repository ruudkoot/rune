(* libraries: test/unit encoding xml unicode *)
(* Unit tests for XdmSerialize (docs/plans/lib/xml-part2.md, M5):
   sequence normalization, all 6 Serialization 3.1 output methods (Xml, Xhtml,
   Html 4.01/5.0, Text, Json, Adaptive), CDATA, indentation + suppression,
   character maps, Unicode normalization, encodings + BOM, and error codes. *)
structure XdmSerializeTests =
struct
  val check = Expect.that
  open XdmSerialize

  fun aStr s = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, s))
  fun aInt s = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, s))
  fun aDec s = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Decimal, s))
  fun aDbl s = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Double, s))
  fun aFlt s = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Float, s))
  fun aBool b = Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Boolean, XdmAtomic.ABool b))
  fun parseNode s = Xdm.Node (Xdm.fromDocument (Xml.parse s))

  fun expectSerCode (expected : string, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle SerializationError {code, ...} => code = expected

  fun testXmlMethod () =
    let
      val doc = parseNode "<root><p>a &amp; b</p><code xml:space=\"preserve\"><x/></code><raw>1&lt;2]]&gt;3</raw></root>"
      val pBasic = withOmitXmlDecl true default
      val pDecl = withStandalone (SOME true) default
      val pCdata = withCdataElements [{uri = NONE, localName = "raw", prefix = NONE}] pBasic
      val pIndent = withIndent true pBasic
      val pSuppress = withSuppressIndentation [{uri = NONE, localName = "root", prefix = NONE}] pIndent
      val pMap = withCharacterMap [(0xE001, "<%=")] pBasic
      val pAscii = withEncoding Encoding.Ascii pBasic
      val pBom = withByteOrderMark true (withOmitXmlDecl true default)
      val pNfc = withNormalizationForm (SOME "NFC") pBasic
      val pFullNorm = withNormalizationForm (SOME "fully-normalized") pBasic

      (* XML 1.1 undeclare-prefixes *)
      val qOuter = {uri = SOME "urn:p", localName = "out", prefix = SOME "p"}
      val qInner = {uri = NONE, localName = "in", prefix = NONE}
      val innerEl = Xdm.makeElement {name = qInner, attributes = [], namespaces = [], children = [], baseUri = NONE}
      (* Build outer with p bound, inner without p using Xml.parse XML 1.1 *)
      val doc11 = parseNode "<?xml version=\"1.1\"?><p:out xmlns:p=\"urn:p\"><in xmlns:p=\"\"/></p:out>"
      val p11Undecl = withUndeclarePrefixes true (withVersion "1.1" (withOmitXmlDecl true default))
      val _ = (qOuter, innerEl)
    in
      check ("xml with decl & standalone",
        serializeString pDecl (Xdm.singleton (parseNode "<a/>")) =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><a/>");
      check ("SEPM0009 omitXmlDecl + standalone",
        expectSerCode ("SEPM0009", fn () =>
          serializeString (withOmitXmlDecl true (withStandalone (SOME true) default)) (Xdm.singleton (parseNode "<a/>"))));
      check ("SEPM0010 undeclarePrefixes on 1.0",
        expectSerCode ("SEPM0010", fn () =>
          serializeString (withUndeclarePrefixes true default) (Xdm.singleton (parseNode "<a/>"))));
      check ("XML 1.1 undeclarePrefixes emits xmlns:p=\"\"",
        serializeString p11Undecl (Xdm.singleton doc11) = "<p:out xmlns:p=\"urn:p\"><in xmlns:p=\"\"/></p:out>");
      check ("doctype public+system",
        serializeString (withDoctype (SOME {publicId = SOME "-//Ex//DTD", systemId = SOME "ex.dtd"}) pBasic)
          (Xdm.singleton (parseNode "<a/>")) =
        "<!DOCTYPE a PUBLIC \"-//Ex//DTD\" \"ex.dtd\"><a/>");
      check ("CDATA with ]]> split",
        String.isSubstring "<raw><![CDATA[1<2]]]]><![CDATA[>3]]></raw>"
          (serializeString pCdata (Xdm.singleton doc)));
      check ("indent respects xml:space=preserve",
        let val s = serializeString pIndent (Xdm.singleton doc)
        in String.isSubstring "\n  <p>a &amp; b</p>\n  <code xml:space=\"preserve\"><x/></code>" s end);
      check ("suppressIndentation keeps root unindented",
        not (String.isSubstring "\n" (serializeString pSuppress (Xdm.singleton doc))));
      check ("character map outputs raw replacement",
        serializeString pMap (Xdm.singleton (parseNode "<a/>")) = "<a/>" andalso
        serializeString pMap (Xdm.singleton (Xdm.Node (Xdm.makeElement {
          name = {uri = NONE, localName = "a", prefix = NONE},
          attributes = [], namespaces = [],
          children = [Xdm.makeText (Utf8.encode 0xE001 ^ "x")], baseUri = NONE}))) = "<a><%=x</a>");
      check ("Ascii encoding emits NCR for non-ASCII",
        serializeString pAscii (Xdm.singleton (parseNode "<a>caf\195\169</a>")) = "<a>caf&#xE9;</a>");
      check ("NFC normalization composes e+acute",
        serializeString pNfc (Xdm.singleton (parseNode "<a>e\204\129</a>")) = "<a>\195\169</a>");
      check ("fully-normalized rejects leading combining mark (SERE0012)",
        expectSerCode ("SERE0012", fn () =>
          serializeString pFullNorm (Xdm.singleton (parseNode "<a>\204\129</a>"))));
      check ("unknown normalization-form raises SESU0011",
        expectSerCode ("SESU0011", fn () =>
          serializeString (withNormalizationForm (SOME "NFKC-NOPE") pBasic) (Xdm.singleton (parseNode "<a/>"))));
      check ("UTF-8 BOM in serializeBytes",
        let val bv = serializeBytes pBom (Xdm.singleton (parseNode "<a/>"))
        in
          Word8Vector.length bv = 7 andalso
          Word8Vector.sub (bv, 0) = 0wxEF andalso
          Word8Vector.sub (bv, 1) = 0wxBB andalso
          Word8Vector.sub (bv, 2) = 0wxBF
        end);
      check ("SENR0001 on standalone attribute in Xml",
        expectSerCode ("SENR0001", fn () =>
          serializeString pBasic (Xdm.singleton (Xdm.Node (Xdm.makeAttribute {
            name = {uri = NONE, localName = "k", prefix = NONE}, value = "v"})))));
      check ("SENR0001 on standalone namespace in Xml",
        expectSerCode ("SENR0001", fn () =>
          serializeString pBasic (Xdm.singleton (Xdm.Node (Xdm.makeNamespace {prefix = SOME "p", uri = "urn:p"})))));
      check ("SENR0001 on map in Xml",
        expectSerCode ("SENR0001", fn () =>
          serializeString pBasic (Xdm.singleton (Xdm.Map Xdm.mapEmpty))));
      check ("SERE0006 on comment containing --",
        expectSerCode ("SERE0006", fn () =>
          serializeString pBasic (Xdm.singleton (Xdm.Node (Xdm.makeComment "a--b")))))
    end

  fun testXhtmlAndHtmlMethods () =
    let
      val xhtmlDoc = parseNode "<html xmlns=\"http://www.w3.org/1999/xhtml\"><head><title>T</title></head><body><br/><p/></body></html>"
      val pXhtml = withOmitXmlDecl true (withMethod Xhtml default)
      val xhtmlOut = serializeString pXhtml (Xdm.singleton xhtmlDoc)

      val htmlDoc = parseNode "<html><head><title>T</title></head><body><br/><img src=\"x.png\"/><input disabled=\"disabled\" checked=\"checked\"/><div/><script>if (a &lt; b &amp;&amp; c &gt; d) {}</script><?my data?></body></html>"
      val pHtml5 = withMethod Html default
      val htmlOut = serializeString pHtml5 (Xdm.singleton htmlDoc)
      val pHtml4 = withIncludeContentType false (withHtmlVersion "4.01" (withMethod Html default))
      val html4Out = serializeString pHtml4 (Xdm.singleton htmlDoc)
    in
      check ("XHTML void <br />", String.isSubstring "<br />" xhtmlOut);
      check ("XHTML non-void <p></p>", String.isSubstring "<p></p>" xhtmlOut);
      check ("XHTML injects meta content-type",
        String.isSubstring "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=UTF-8\" />" xhtmlOut);
      check ("HTML5 emits DOCTYPE html", String.isPrefix "<!DOCTYPE html>" htmlOut);
      check ("HTML5 void <br> and <img> without slash",
        String.isSubstring "<br><img src=\"x.png\">" htmlOut);
      check ("HTML5 boolean attribute minimization",
        String.isSubstring "<input disabled checked>" htmlOut);
      check ("HTML5 non-void empty <div></div>",
        String.isSubstring "<div></div>" htmlOut);
      check ("HTML5 raw unescaped <script>",
        String.isSubstring "<script>if (a < b && c > d) {}</script>" htmlOut);
      check ("HTML5 PI terminates with >",
        String.isSubstring "<?my data>" htmlOut);
      check ("HTML5 injects meta content-type",
        String.isSubstring "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=UTF-8\">" htmlOut);
      check ("HTML 4.01 omits HTML5 DOCTYPE and meta when disabled",
        not (String.isPrefix "<!DOCTYPE html>" html4Out) andalso
        not (String.isSubstring "<meta" html4Out))
    end

  fun testTextMethod () =
    let
      val pText = withMethod Text default
      val arr = Xdm.arrayFromList [Xdm.singleton (aInt "1"), Xdm.singleton (aInt "2")]
      val seq = Xdm.fromList [Xdm.Array arr, aStr "three"]
    in
      check ("Text flattens arrays and joins atomics with space",
        serializeString pText seq = "1 2 three");
      check ("Text custom itemSeparator",
        serializeString (withItemSeparator (SOME ",") pText) seq = "1,2,three");
      check ("Text ignores comments and PIs",
        serializeString pText (Xdm.fromList [Xdm.Node (Xdm.makeComment "hi"), parseNode "<a>ok</a>"]) = "ok");
      check ("Text unrepresentable char in Ascii raises SERE0008",
        expectSerCode ("SERE0008", fn () =>
          serializeBytes (withEncoding Encoding.Ascii pText) (Xdm.singleton (aStr "caf\195\169"))))
    end

  fun testJsonMethod () =
    let
      val pJson = withMethod Json default
      val mp =
        Xdm.mapPut (
          Xdm.mapPut (
            Xdm.mapPut (Xdm.mapEmpty,
              XdmAtomic.parseLexical (XdmAtomic.String, "a"),
              Xdm.singleton (aInt "1")),
            XdmAtomic.parseLexical (XdmAtomic.String, "b"),
            Xdm.singleton (aBool true)),
          XdmAtomic.parseLexical (XdmAtomic.String, "c"),
          Xdm.empty)
      val arr = Xdm.arrayFromList [Xdm.singleton (aStr "hi\n\"x\""), Xdm.singleton (aDec "3.5"), Xdm.empty]
      val dupMap =
        Xdm.mapPut (
          Xdm.mapPut (Xdm.mapEmpty,
            XdmAtomic.parseLexical (XdmAtomic.Integer, "1"), Xdm.singleton (aStr "int")),
          XdmAtomic.parseLexical (XdmAtomic.String, "1"), Xdm.singleton (aStr "str"))
      val fnItem = Xdm.makeFunc {name = NONE, arity = 0, call = fn _ => Xdm.empty}
    in
      check ("JSON empty -> null", serializeString pJson Xdm.empty = "null");
      check ("JSON map", serializeString pJson (Xdm.singleton (Xdm.Map mp)) = "{\"a\":1,\"b\":true,\"c\":null}");
      check ("JSON array with escapes & null",
        serializeString pJson (Xdm.singleton (Xdm.Array arr)) = "[\"hi\\n\\\"x\\\"\",3.5,null]");
      check ("JSON node uses jsonNodeOutputMethod Xml default",
        serializeString pJson (Xdm.singleton (parseNode "<a x=\"1\"/>")) = "\"<a x=\\\"1\\\"/>\"");
      check ("JSON node uses jsonNodeOutputMethod Text",
        serializeString (withJsonNodeOutputMethod Text pJson) (Xdm.singleton (parseNode "<a>hi</a>")) = "\"hi\"");
      check ("JSON NaN raises SERE0020",
        expectSerCode ("SERE0020", fn () => serializeString pJson (Xdm.singleton (aDbl "NaN"))));
      check ("JSON INF raises SERE0020",
        expectSerCode ("SERE0020", fn () => serializeString pJson (Xdm.singleton (aFlt "INF"))));
      check ("JSON function raises SERE0021",
        expectSerCode ("SERE0021", fn () => serializeString pJson (Xdm.singleton (Xdm.Func fnItem))));
      check ("JSON duplicate key raises SERE0022",
        expectSerCode ("SERE0022", fn () => serializeString pJson (Xdm.singleton (Xdm.Map dupMap))));
      check ("JSON allowDuplicateNames permits duplicates",
        serializeString (withAllowDuplicateNames true pJson) (Xdm.singleton (Xdm.Map dupMap)) =
        "{\"1\":\"str\",\"1\":\"int\"}");
      check ("JSON sequence len > 1 raises SERE0023",
        expectSerCode ("SERE0023", fn () => serializeString pJson (Xdm.fromList [aInt "1", aInt "2"])));
      check ("JSON indented object",
        String.isSubstring "\n  \"a\": 1" (serializeString (withIndent true pJson) (Xdm.singleton (Xdm.Map mp))))
    end

  fun testAdaptiveAndStream () =
    let
      val pAd = withMethod Adaptive default
      val q = {uri = SOME "urn:fn", localName = "myfn", prefix = SOME "f"}
      val fnNamed = Xdm.makeFunc {name = SOME q, arity = 2, call = fn _ => Xdm.empty}
      val fnAnon = Xdm.makeFunc {name = NONE, arity = 1, call = fn _ => Xdm.empty}
      val attrNode = Xdm.makeAttribute {name = {uri = NONE, localName = "k", prefix = NONE}, value = "a\"b"}
      val nsNode = Xdm.makeNamespace {prefix = SOME "p", uri = "urn:p"}
      val dateAtom = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Date, "2026-12-07"))
      val arr = Xdm.arrayFromList [Xdm.empty, Xdm.fromList [aInt "1", aInt "2"]]
      val mp = Xdm.mapPut (Xdm.mapEmpty, XdmAtomic.parseLexical (XdmAtomic.String, "k"), Xdm.singleton (aBool false))

      val tmpPath = "/tmp/rune-xdm-serialize-stream-test.bin"
      val outs = BinIO.openOut tmpPath
      val () = serializeToStream (withOmitXmlDecl true default, outs, Xdm.singleton (parseNode "<ok/>"))
      val () = BinIO.closeOut outs
      val ins = BinIO.openIn tmpPath
      val bytes = BinIO.inputAll ins
      val () = BinIO.closeIn ins
      val () = OS.FileSys.remove tmpPath handle _ => ()
    in
      check ("Adaptive string quotes doubled", serializeString pAd (Xdm.singleton (aStr "a\"b")) = "\"a\"\"b\"");
      check ("Adaptive boolean", serializeString pAd (Xdm.singleton (aBool true)) = "true()");
      check ("Adaptive double uses e", serializeString pAd (Xdm.singleton (aDbl "1.5")) = "1.5e0");
      check ("Adaptive float", serializeString pAd (Xdm.singleton (aFlt "2.5")) = "xs:float(\"2.5\")");
      check ("Adaptive date", serializeString pAd (Xdm.singleton dateAtom) = "xs:date(\"2026-12-07\")");
      check ("Adaptive attribute", serializeString pAd (Xdm.singleton (Xdm.Node attrNode)) = "k=\"a\"\"b\"");
      check ("Adaptive namespace", serializeString pAd (Xdm.singleton (Xdm.Node nsNode)) = "xmlns:p=\"urn:p\"");
      check ("Adaptive array with () and multi-item", serializeString pAd (Xdm.singleton (Xdm.Array arr)) = "[(),(1,2)]");
      check ("Adaptive map", serializeString pAd (Xdm.singleton (Xdm.Map mp)) = "map{\"k\":false()}");
      check ("Adaptive named func", serializeString pAd (Xdm.singleton (Xdm.Func fnNamed)) = "Q{urn:fn}myfn#2");
      check ("Adaptive anon func", serializeString pAd (Xdm.singleton (Xdm.Func fnAnon)) = "(anonymous-function)#1");
      check ("Adaptive joins top-level items with newline",
        serializeString pAd (Xdm.fromList [aInt "1", aInt "2"]) = "1\n2");
      check ("serializeToStream roundtrip", Byte.bytesToString bytes = "<ok/>")
    end

  fun testParamParsing () =
    let
      val doc = parseNode "<root><code xmlns='urn:ex'>a &lt; b</code><plain>x</plain></root>"
      val p = fromPairs [
        ("method", "XML"),
        ("omit-xml-declaration", "yes"),
        ("cdata-section-elements", "Q{urn:ex}code"),
        ("indent", "false"),
        ("media-type", "application/xml")
      ]
      val pDoc = fromPairs [
        ("omit-xml-declaration", "no"),
        ("standalone", "yes"),
        ("doctype-public", "-//T//EN"),
        ("doctype-system", "t.dtd")
      ]
      val pItem = applyParam (("item-separator", " | "), fromPairs [("method", "text")])
      val out1 = serializeString p (Xdm.singleton doc)
      val out2 = serializeString pDoc (Xdm.singleton (parseNode "<r/>"))
      val out3 = serializeString pItem (Xdm.fromList [aStr "a", aStr "b"])
    in
      check ("methodFromString case-insensitive",
        methodFromString "xml" = SOME Xml andalso
        methodFromString "HTML" = SOME Html andalso
        methodFromString " json " = SOME Json andalso
        methodFromString "bogus" = NONE);
      check ("fromPairs applies EQName cdata-section-elements",
        String.isSubstring "<![CDATA[a < b]]>" out1);
      check ("fromPairs merges doctype-public and doctype-system",
        String.isSubstring "standalone=\"yes\"" out2 andalso
        String.isSubstring "<!DOCTYPE r PUBLIC \"-//T//EN\" \"t.dtd\">" out2);
      check ("applyParam preserves whitespace in item-separator",
        out3 = "a | b");
      check ("applyParam rejects unknown method with SEPM0016",
        expectSerCode ("SEPM0016", fn () => ignore (applyParam (("method", "nope"), default))));
      check ("applyParam rejects bad boolean with SEPM0016",
        expectSerCode ("SEPM0016", fn () => ignore (applyParam (("indent", "maybe"), default))));
      check ("applyParam rejects unknown encoding with SESU0007",
        expectSerCode ("SESU0007", fn () => ignore (applyParam (("encoding", "nonexistent-enc"), default))))
    end

  fun testAuditRegressions () =
    let
      val pXml = withOmitXmlDecl true default
      val pJson = withMethod Json default
      val pAd = withMethod Adaptive default

      (* 1. CDATA escapes CR (0x0D) outside CDATA section *)
      val cdataEl = Xdm.makeElement {
        name = {uri = NONE, localName = "raw", prefix = NONE},
        attributes = [],
        namespaces = [],
        children = [Xdm.makeText "a\rb"],
        baseUri = NONE
      }
      val pCdata = withCdataElements [{uri = NONE, localName = "raw", prefix = NONE}] pXml
      val cdataOut = serializeString pCdata (Xdm.singleton (Xdm.Node cdataEl))

      (* 2. Illegal XML 1.0 control characters rejected with SERE0003 *)
      val nulText = Xdm.Node (Xdm.makeText "a\000b")
      val belAttrEl = Xdm.Node (Xdm.makeElement {
        name = {uri = NONE, localName = "a", prefix = NONE},
        attributes = [Xdm.makeAttribute {name = {uri = NONE, localName = "k", prefix = NONE}, value = "x\007y"}],
        namespaces = [],
        children = [],
        baseUri = NONE
      })
      val nulCdataEl = Xdm.Node (Xdm.makeElement {
        name = {uri = NONE, localName = "raw", prefix = NONE},
        attributes = [],
        namespaces = [],
        children = [Xdm.makeText "x\001y"],
        baseUri = NONE
      })
      val nulComment = Xdm.Node (Xdm.makeComment "bad\000")

      (* 3. NFKC and NFKD normalization forms *)
      val ligature = parseNode "<a>\239\172\129</a>"

      (* 4. JSON infinite lazy sequence fails immediately with SERE0023 *)
      fun infSeq k = Xdm.fromThunk (fn () => SOME (aInt (Int.toString k), infSeq (k + 1)))

      (* 5. Large 400-key JSON map (O(n log n) duplicate check) *)
      val bigMap =
        let
          fun ins (0, m) = m
            | ins (k, m) =
                ins (k - 1, Xdm.mapPut (m, XdmAtomic.parseLexical (XdmAtomic.String, "k" ^ Int.toString k),
                                        Xdm.singleton (aInt (Int.toString k))))
        in ins (400, Xdm.mapEmpty) end
      val bigJson = serializeString pJson (Xdm.singleton (Xdm.Map bigMap))

      (* 6. Deeply nested JSON/Adaptive array and XML tree (stack safety) *)
      fun mkNestedArr (0, acc) = acc
        | mkNestedArr (k, acc) = mkNestedArr (k - 1, Xdm.singleton (Xdm.Array (Xdm.arrayFromList [acc])))
      val deepArrSeq = mkNestedArr (1500, Xdm.singleton (aInt "1"))
      val deepJson = serializeString pJson deepArrSeq
      val deepAd = serializeString pAd deepArrSeq
      val deepTextFlat = serializeString (withMethod Text default) deepArrSeq

      fun mkDeepXml (0, acc) = acc
        | mkDeepXml (k, acc) =
            mkDeepXml (k - 1, Xml.Element {
              name = {uri = NONE, localName = "n", prefix = NONE},
              namespaces = [], attributes = [], children = [acc]
            })
      val deepXmlDoc : Xml.document = {
        version = XmlName.V1_0, encoding = NONE, standalone = NONE, baseUri = NONE,
        prolog = [], doctype = NONE,
        root = case mkDeepXml (2000, Xml.Text "ok") of Xml.Element e => e | _ => raise Domain,
        epilog = []
      }
      val deepXmlOut = serializeString pXml (Xdm.singleton (Xdm.Node (Xdm.fromDocument deepXmlDoc)))
    in
      check ("CDATA escapes CR outside CDATA section",
        cdataOut = "<raw><![CDATA[a]]>&#xD;<![CDATA[b]]></raw>");
      check ("XML 1.0 rejects NUL text with SERE0003",
        expectSerCode ("SERE0003", fn () => serializeString pXml (Xdm.singleton nulText)));
      check ("XML 1.0 rejects BEL attr with SERE0003",
        expectSerCode ("SERE0003", fn () => serializeString pXml (Xdm.singleton belAttrEl)));
      check ("XML 1.0 rejects ctrl in CDATA with SERE0003",
        expectSerCode ("SERE0003", fn () => serializeString pCdata (Xdm.singleton nulCdataEl)));
      check ("XML 1.0 rejects NUL comment with SERE0003",
        expectSerCode ("SERE0003", fn () => serializeString pXml (Xdm.singleton nulComment)));
      check ("NFKC decomposes fi ligature",
        serializeString (withNormalizationForm (SOME "NFKC") pXml) (Xdm.singleton ligature) = "<a>fi</a>");
      check ("NFKD decomposes fi ligature",
        serializeString (withNormalizationForm (SOME "NFKD") pXml) (Xdm.singleton ligature) = "<a>fi</a>");
      check ("JSON infinite sequence fails immediately with SERE0023",
        expectSerCode ("SERE0023", fn () => serializeString pJson (infSeq 1)));
      check ("JSON 400-key map serializes cleanly",
        String.isPrefix "{" bigJson andalso String.isSubstring "\"k400\":400" bigJson);
      check ("1500-deep nested array serializes in JSON, Adaptive, and Text without stack overflow",
        size deepJson = 3001 andalso size deepAd = 3001 andalso deepTextFlat = "1");
      check ("2000-deep XML tree serializes without stack overflow",
        String.isPrefix "<n><n>" deepXmlOut andalso
        String.isSubstring "<n>ok</n>" deepXmlOut andalso
        String.isSuffix "</n></n>" deepXmlOut andalso
        size deepXmlOut = 2000 * 7 + 2)
    end

  val tests =
    Test.describe "xdm/serialize"
      [Test.it "xml-method" testXmlMethod,
       Test.it "xhtml-and-html-methods" testXhtmlAndHtmlMethods,
       Test.it "text-method" testTextMethod,
       Test.it "json-method" testJsonMethod,
       Test.it "adaptive-and-stream" testAdaptiveAndStream,
       Test.it "param-parsing" testParamParsing,
       Test.it "audit-regressions" testAuditRegressions]
end

structure XdmSerializeTestsMain = Main (struct val name = "xdm/serialize" val tests = XdmSerializeTests.tests end)
val () = XdmSerializeTestsMain.main ()
