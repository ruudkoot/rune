(* libraries: test/unit test/property random xml xdm xpath xsd uri *)
(* QuickCheck property laws verifying exact canonical XML equivalence between
   single-pass Xslt.transformStream and grounded Xslt.transform across
   randomly generated XML documents and streamable XSLT 3.0 stylesheets
   (docs/plans/lib/xml-part2.md, M11). *)

structure XsltPropsTests =
struct
  val check = Expect.that

  val cats = Vector.fromList ["A", "B", "C"]
  val words = Vector.fromList ["foo", "bar", "baz", "qux", "42"]

  fun genRecord () : string Gen.gen =
    Gen.bind (Gen.elements cats) (fn cat =>
    Gen.bind (Gen.intRange (1, 50)) (fn amt =>
    Gen.bind (Gen.elements words) (fn w =>
    Gen.map (fn hasExtra =>
      "<record category=\"" ^ cat ^ "\" amount=\"" ^ Int.toString amt ^ "\">" ^
      "<item>" ^ w ^ "</item>" ^
      (if hasExtra then "<tag>ok</tag>" else "") ^
      "</record>"
    ) Gen.bool)))

  fun genStreamXml () : string Gen.gen =
    Gen.bind (Gen.intRange (1, 99)) (fn sid =>
    Gen.map (fn recs =>
      "<stream id=\"S" ^ Int.toString sid ^ "\">" ^ String.concat recs ^ "</stream>"
    ) (Gen.resize 8 (Gen.list (genRecord ()))))

  val arbStreamXml : string Arb.arb = {
    gen = genStreamXml (),
    show = fn s => s,
    co = Co.string,
    eq = SOME (op =)
  }

  fun canonXml (s : string) : string =
    Xml.canonical Xml.JamesClarkXmlTest (Xml.parse s)

  fun runBoth (ss : Xslt.compiled_stylesheet, xmlStr : string) : string * string =
    let
      val groundedRes = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xmlStr)))
      val groundedStr =
        XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true (#principalFormat groundedRes)) (#principal groundedRes)
      val chunks = ref ([] : string list)
      val reader = XmlStream.fromString XmlConfig.default xmlStr
      val writer = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => chunks := s :: !chunks)
      val () = Xslt.transformStream Xslt.defaultRun ss (reader, writer)
      val streamedStr = String.concat (List.rev (!chunks))
    in
      (canonXml groundedStr, canonXml streamedStr)
    end

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261211, tests = testsN, maxSize = 12,
        maxDiscards = 50, maxShrinks = 20, exhaustiveBelow = 0, smallScope = 8
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun lawStreamEqualsGroundedShallowCopyFilter () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-copy'/>" ^
        "  <xsl:template match=\"record[@category='B']\"/>" ^
        "  <xsl:template match='tag'><flag>YES</flag></xsl:template>" ^
        "</xsl:stylesheet>"
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xsl)
    in
      runProp ("stream-equals-grounded-shallow-copy-filter", 50,
        Prop.forAll arbStreamXml (fn xmlStr =>
          let val (g, s) = runBoth (ss, xmlStr)
          in Prop.holds (g = s) end))
    end

  fun lawStreamEqualsGroundedForkAndAccumulator () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' exclude-result-prefixes='xs'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:accumulator name='tot' as='xs:integer' initial-value='0' streamable='yes'>" ^
        "    <xsl:accumulator-rule match='record' phase='start' select='$value + xs:integer(@amount)'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:template match='stream'>" ^
        "    <report sid='{@id}'>" ^
        "      <xsl:fork>" ^
        "        <xsl:sequence><rows><xsl:apply-templates select='record'/></rows></xsl:sequence>" ^
        "        <xsl:sequence><cnt><xsl:value-of select='count(record)'/></cnt></xsl:sequence>" ^
        "        <xsl:sequence><sum><xsl:value-of select='sum(record/@amount)'/></sum></xsl:sequence>" ^
        "      </xsl:fork>" ^
        "      <acc><xsl:value-of select=\"accumulator-after('tot')\"/></acc>" ^
        "    </report>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='record'>" ^
        "    <r cat='{@category}' run=\"{accumulator-before('tot')}\"/>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xsl)
    in
      runProp ("stream-equals-grounded-fork-and-accumulator", 50,
        Prop.forAll arbStreamXml (fn xmlStr =>
          let val (g, s) = runBoth (ss, xmlStr)
          in Prop.holds (g = s) end))
    end

  fun lawStreamEqualsGroundedCopyOfAndSnapshot () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-copy'/>" ^
        "  <xsl:template match='record'>" ^
        "    <xsl:variable name='sn' select='snapshot(.)'/>" ^
        "    <xsl:variable name='cp' select='copy-of($sn)'/>" ^
        "    <entry sid='{$sn/../@id}' cat='{$cp/@category}' amt='{$cp/@amount}'><xsl:value-of select='$cp/item'/></entry>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xsl)
    in
      runProp ("stream-equals-grounded-copy-of-and-snapshot", 40,
        Prop.forAll arbStreamXml (fn xmlStr =>
          let val (g, s) = runBoth (ss, xmlStr)
          in Prop.holds (g = s) end))
    end

  fun lawStreamEqualsGroundedIterateAndForEach () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' exclude-result-prefixes='xs'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:template match='stream'>" ^
        "    <out sid='{@id}'>" ^
        "      <xsl:fork>" ^
        "        <xsl:sequence>" ^
        "          <iter>" ^
        "            <xsl:iterate select='record'>" ^
        "              <xsl:param name='running' select='0' as='xs:integer'/>" ^
        "              <xsl:on-completion><total><xsl:value-of select='$running'/></total></xsl:on-completion>" ^
        "              <xsl:variable name='next' select='$running + xs:integer(@amount)'/>" ^
        "              <step cat='{@category}' val='{$next}'/>" ^
        "              <xsl:next-iteration><xsl:with-param name='running' select='$next'/></xsl:next-iteration>" ^
        "            </xsl:iterate>" ^
        "          </iter>" ^
        "        </xsl:sequence>" ^
        "        <xsl:sequence>" ^
        "          <fe>" ^
        "            <xsl:for-each select='record'>" ^
        "              <r amt='{@amount}'><xsl:value-of select='item'/></r>" ^
        "            </xsl:for-each>" ^
        "          </fe>" ^
        "        </xsl:sequence>" ^
        "      </xsl:fork>" ^
        "    </out>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xsl)
    in
      runProp ("stream-equals-grounded-iterate-and-for-each", 40,
        Prop.forAll arbStreamXml (fn xmlStr =>
          let val (g, s) = runBoth (ss, xmlStr)
          in Prop.holds (g = s) end))
    end

  val tests =
    Test.describe "xslt/props"
      [Test.it "stream-equals-grounded-shallow-copy-filter" lawStreamEqualsGroundedShallowCopyFilter,
       Test.it "stream-equals-grounded-fork-and-accumulator" lawStreamEqualsGroundedForkAndAccumulator,
       Test.it "stream-equals-grounded-copy-of-and-snapshot" lawStreamEqualsGroundedCopyOfAndSnapshot,
       Test.it "stream-equals-grounded-iterate-and-for-each" lawStreamEqualsGroundedIterateAndForEach]
end

structure XsltPropsTestsMain = Main (struct val name = "xslt/props" val tests = XsltPropsTests.tests end)
val () = XsltPropsTestsMain.main ()
