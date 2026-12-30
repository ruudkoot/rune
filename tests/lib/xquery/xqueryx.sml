(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for direct bidirectional W3C XQueryX 3.1 XML AST codec
   (toXQueryX, compileXQueryX, toXQuerySurface) including hand-written W3C
   XQueryX 3.1 XML documents and Update/Full Text AST round-trips
   (docs/plans/lib/xml-part2.md, M8 / D3). *)
structure XQueryXTests =
struct
  val check = Expect.that

  fun evalText (cfg, q) =
    XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
      (#value (XQuery.evaluate XPath.defaultDynamic q))

  fun evalXml (cfg, q) =
    XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default)
      (#value (XQuery.evaluate XPath.defaultDynamic q))

  fun hasElemNamed (doc : Xml.document, loc : string) : bool =
    let
      fun walk (el : Xml.element) : bool =
        #localName (#name el) = loc orelse
        List.exists (fn Xml.Element ch => walk ch | _ => false) (#children el)
    in walk (#root doc) end

  fun testRoundTripCoreConstructs () =
    let
      val queries : (string * string * string) list = [
        ("flwor-group-order",
         "string-join(for $x in (1, 2, 3, 4, 5, 6) group by $p := $x mod 2 order by $p return $p || ':' || sum($x), ',')",
         "flworExpr"),
        ("tumbling-window",
         "string-join(for tumbling window $w in 1 to 6 start at $s when $s mod 2 eq 1 end at $e when $e - $s eq 1 return string(sum($w)), ',')",
         "windowClause"),
        ("map-and-array",
         "let $m := map { 'a' : [10, 20] } return string(sum($m?a?*))",
         "mapConstructor"),
        ("arrow-and-hof",
         "'abc' => upper-case() => concat('!')",
         "arrowExpr"),
        ("direct-and-computed-ctor",
         "serialize(<wrap id=\"{1 + 1}\">{ element item { 'hi' } }</wrap>)",
         "elementConstructor"),
        ("switch-typeswitch-try",
         "try { typeswitch (42) case $i as xs:integer return switch ($i) case 42 return 'yes' default return 'no' default return 'x' } catch * { 'err' }",
         "tryCatchExpr"),
        ("string-ctor",
         "let $n := 'XQueryX' return ``[Hello `{$n}`!]``",
         "stringConstructor")
      ]
    in
      List.app (fn (label, src, expectedTag) =>
        let
          val q1 = XQuery.compile XQuery.defaultConfig src
          val xqxDoc = XQuery.toXQueryX q1
          val () = check (label ^ " emits W3C XQueryX root <xqx:module>",
            #localName (#name (#root xqxDoc)) = "module" andalso
            #uri (#name (#root xqxDoc)) = SOME "http://www.w3.org/2005/XQueryX")
          val () = check (label ^ " contains <xqx:" ^ expectedTag ^ ">",
            hasElemNamed (xqxDoc, expectedTag))
          (* Round-trip through XML text serialization too! *)
          val xqxXmlStr = Xml.toString xqxDoc
          val q2 = XQuery.compileXQueryX XQuery.defaultConfig (Xml.parse xqxXmlStr)
          val surf = XQuery.toXQuerySurface q2
          val q3 = XQuery.compile XQuery.defaultConfig surf
          val r1 = evalText (XQuery.defaultConfig, q1)
          val r2 = evalText (XQuery.defaultConfig, q2)
          val r3 = evalText (XQuery.defaultConfig, q3)
        in
          check (label ^ " XQuery -> XQueryX -> eval agrees (" ^ r1 ^ ")", r1 = r2);
          check (label ^ " XQueryX -> Surface -> eval agrees (" ^ r3 ^ ")", r1 = r3)
        end) queries
    end

  fun testExternalW3cXQueryXDocument () =
    let
      (* Hand-crafted W3C XQueryX 3.1 XML document matching official W3C schema *)
      val w3cXqx = Xml.parse
        ("<xqx:module xmlns:xqx=\"http://www.w3.org/2005/XQueryX\">" ^
         "  <xqx:versionDecl><xqx:version>3.1</xqx:version></xqx:versionDecl>" ^
         "  <xqx:mainModule>" ^
         "    <xqx:prolog>" ^
         "      <xqx:varDecl>" ^
         "        <xqx:varName>base</xqx:varName>" ^
         "        <xqx:varValue><xqx:integerConstantExpr><xqx:value>10</xqx:value></xqx:integerConstantExpr></xqx:varValue>" ^
         "      </xqx:varDecl>" ^
         "    </xqx:prolog>" ^
         "    <xqx:queryBody>" ^
         "      <xqx:flworExpr>" ^
         "        <xqx:forClause>" ^
         "          <xqx:forClauseItem>" ^
         "            <xqx:typedVariableBinding><xqx:varName>i</xqx:varName></xqx:typedVariableBinding>" ^
         "            <xqx:forExpr>" ^
         "              <xqx:rangeSequenceExpr>" ^
         "                <xqx:startExpr><xqx:integerConstantExpr><xqx:value>1</xqx:value></xqx:integerConstantExpr></xqx:startExpr>" ^
         "                <xqx:endExpr><xqx:integerConstantExpr><xqx:value>3</xqx:value></xqx:integerConstantExpr></xqx:endExpr>" ^
         "              </xqx:rangeSequenceExpr>" ^
         "            </xqx:forExpr>" ^
         "          </xqx:forClauseItem>" ^
         "        </xqx:forClause>" ^
         "        <xqx:returnClause>" ^
         "          <xqx:addOp>" ^
         "            <xqx:firstOperand><xqx:varRef><xqx:name>base</xqx:name></xqx:varRef></xqx:firstOperand>" ^
         "            <xqx:secondOperand><xqx:varRef><xqx:name>i</xqx:name></xqx:varRef></xqx:secondOperand>" ^
         "          </xqx:addOp>" ^
         "        </xqx:returnClause>" ^
         "      </xqx:flworExpr>" ^
         "    </xqx:queryBody>" ^
         "  </xqx:mainModule>" ^
         "</xqx:module>")
      val q = XQuery.compileXQueryX XQuery.defaultConfig w3cXqx
      val surf = XQuery.toXQuerySurface q
      val qSurf = XQuery.compile XQuery.defaultConfig surf
    in
      check ("external W3C XQueryX 3.1 document evaluates to '11 12 13'",
        evalText (XQuery.defaultConfig, q) = "11 12 13");
      check ("external W3C XQueryX -> toXQuerySurface -> recompile agrees",
        evalText (XQuery.defaultConfig, qSurf) = "11 12 13")
    end

  fun testUpdateAndFullTextXQueryXRoundTrip () =
    let
      val cfgUpd = XQuery.withUpdate true XQuery.defaultConfig
      val qUpd1 = XQuery.compile cfgUpd "copy $c := <r><a/></r> modify (insert node <b/> into $c, rename node $c/a as 'x') return $c"
      val qUpd2 = XQuery.compileXQueryX cfgUpd (Xml.parse (Xml.toString (XQuery.toXQueryX qUpd1)))
      val qUpd3 = XQuery.compile cfgUpd (XQuery.toXQuerySurface qUpd2)

      val cfgFt = XQuery.withFullText true XQuery.defaultConfig
      val qFt1 = XQuery.compile cfgFt "'the quick brown fox' contains text 'quick' ftand 'fox' ordered window 3 words"
      val qFt2 = XQuery.compileXQueryX cfgFt (Xml.parse (Xml.toString (XQuery.toXQueryX qFt1)))
      val qFt3 = XQuery.compile cfgFt (XQuery.toXQuerySurface qFt2)
    in
      check ("XQuery Update 3.0 round-trips through XQueryX and surface",
        evalXml (cfgUpd, qUpd1) = "<r><x/><b/></r>" andalso
        evalXml (cfgUpd, qUpd2) = "<r><x/><b/></r>" andalso
        evalXml (cfgUpd, qUpd3) = "<r><x/><b/></r>");
      check ("XQuery Full Text 3.0 round-trips through XQueryX and surface",
        evalText (cfgFt, qFt1) = "true" andalso
        evalText (cfgFt, qFt2) = "true" andalso
        evalText (cfgFt, qFt3) = "true")
    end

  fun testMalformedXQueryXAndFeatureGates () =
    let
      fun expectXqxError (label, cfg, xmlStr, expectedCode) =
        let
          val got =
            (ignore (XQuery.compileXQueryX cfg (Xml.parse xmlStr)); NONE)
            handle XQuery.XQueryError {code, ...} => SOME (#localName code)
        in
          check (label ^ " (expected " ^ expectedCode ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
            got = SOME expectedCode)
        end

      val ns = "xmlns:xqx=\"http://www.w3.org/2005/XQueryX\""
      fun wrapBody inner =
        "<xqx:module " ^ ns ^ "><xqx:mainModule><xqx:queryBody>" ^ inner ^ "</xqx:queryBody></xqx:mainModule></xqx:module>"

      val cfgUpd = XQuery.withUpdate true XQuery.defaultConfig
      val cfgFt = XQuery.withFullText true XQuery.defaultConfig
      val xqxUpdNested = Xml.toString (XQuery.toXQueryX (XQuery.compile cfgUpd "for $x in <a/> return delete node $x"))
      val xqxUpdInline = Xml.toString (XQuery.toXQueryX (XQuery.compile cfgUpd "%updating function($x) { delete node $x }"))
      val xqxFtScore = Xml.toString (XQuery.toXQueryX (XQuery.compile cfgFt "for $x score $s in 'hi' return $s"))

      val xqxNan = Xml.parse (wrapBody "<xqx:doubleConstantExpr><xqx:value>NaN</xqx:value></xqx:doubleConstantExpr>")
      val xqxInf = Xml.parse (wrapBody "<xqx:doubleConstantExpr><xqx:value>INF</xqx:value></xqx:doubleConstantExpr>")
      val qNan = XQuery.compileXQueryX XQuery.defaultConfig xqxNan
      val qNanSurf = XQuery.compile XQuery.defaultConfig (XQuery.toXQuerySurface qNan)
      val qInf = XQuery.compileXQueryX XQuery.defaultConfig xqxInf
      val qInfSurf = XQuery.compile XQuery.defaultConfig (XQuery.toXQuerySurface qInf)
    in
      expectXqxError ("missing mainModule raises XPST0003 (not Option)",
        XQuery.defaultConfig, "<xqx:module " ^ ns ^ "/>", "XPST0003");
      expectXqxError ("missing queryBody raises XPST0003 (not Option)",
        XQuery.defaultConfig, "<xqx:module " ^ ns ^ "><xqx:mainModule/></xqx:module>", "XPST0003");
      expectXqxError ("missing secondOperand in addOp raises XPST0003",
        XQuery.defaultConfig, wrapBody "<xqx:addOp><xqx:firstOperand><xqx:integerConstantExpr><xqx:value>1</xqx:value></xqx:integerConstantExpr></xqx:firstOperand></xqx:addOp>", "XPST0003");
      expectXqxError ("huge namedFunctionRef arity raises XPST0003 (not Overflow)",
        XQuery.defaultConfig, wrapBody "<xqx:namedFunctionRef><xqx:functionName>concat</xqx:functionName><xqx:arity>999999999999999999999999</xqx:arity></xqx:namedFunctionRef>", "XPST0003");
      expectXqxError ("negative namedFunctionRef arity raises XPST0003",
        XQuery.defaultConfig, wrapBody "<xqx:namedFunctionRef><xqx:functionName>concat</xqx:functionName><xqx:arity>-1</xqx:arity></xqx:namedFunctionRef>", "XPST0003");
      expectXqxError ("nested update expr via XQueryX blocked when withUpdate false",
        XQuery.defaultConfig, xqxUpdNested, "XPST0003");
      expectXqxError ("%updating inline function via XQueryX blocked when withUpdate false",
        XQuery.defaultConfig, xqxUpdInline, "XPST0003");
      expectXqxError ("Full Text score var via XQueryX blocked when withFullText false",
        XQuery.defaultConfig, xqxFtScore, "XPST0003");
      check ("NaN double literal round-trips through XQueryX and surface printer",
        evalText (XQuery.defaultConfig, qNan) = "NaN" andalso
        evalText (XQuery.defaultConfig, qNanSurf) = "NaN");
      check ("INF double literal round-trips through XQueryX and surface printer",
        evalText (XQuery.defaultConfig, qInf) = "INF" andalso
        evalText (XQuery.defaultConfig, qInfSurf) = "INF")
    end

  val tests =
    Test.describe "xquery/xqueryx"
      [Test.it "roundtrip-core-constructs" testRoundTripCoreConstructs,
       Test.it "external-w3c-xqueryx-document" testExternalW3cXQueryXDocument,
       Test.it "roundtrip-update-and-fulltext" testUpdateAndFullTextXQueryXRoundTrip,
       Test.it "malformed-xqueryx-and-feature-gates" testMalformedXQueryXAndFeatureGates]
end

structure XQueryXTestsMain = Main (struct val name = "xquery/xqueryx" val tests = XQueryXTests.tests end)
val () = XQueryXTestsMain.main ()
