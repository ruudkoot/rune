(* libraries: test/unit xml xdm xpath xslt uri *)
(* Unit and differential tests for XSLT 3.0 <xsl:accumulator>,
   <xsl:accumulator-rule phase="start|end">, fn:accumulator-before(), and
   fn:accumulator-after() (docs/plans/lib/xml-part2.md, M10). *)

structure XsltAccumulatorsTests =
struct
  val check = Expect.that

  fun runSimple (xslStr, xmlStr) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val res = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xmlStr)))
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun testStartEndDepthAndSubtreeSums () =
    let
      val xml =
        "<book>" ^
        "  <sec id='s1'>" ^
        "    <item v='10'/>" ^
        "    <sec id='s1a'><item v='5'/><item v='7'/></sec>" ^
        "  </sec>" ^
        "  <sec id='s2'><item v='20'/></sec>" ^
        "</book>"

      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' xmlns:a='urn:acc'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:accumulator name='depth' as='xs:integer' initial-value='0'>" ^
        "    <xsl:accumulator-rule match='sec' phase='start' select='$value + 1'/>" ^
        "    <xsl:accumulator-rule match='sec' phase='end' select='$value - 1'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:accumulator name='a:sum' as='xs:integer' initial-value='0'>" ^
        "    <xsl:accumulator-rule match='item' phase='start' select='$value + xs:integer(@v)'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each select='//sec'>" ^
        "      <xsl:value-of select='@id'/><xsl:text>:d=</xsl:text><xsl:value-of select=\"accumulator-before('depth')\"/><xsl:text>/</xsl:text><xsl:value-of select=\"accumulator-after('depth')\"/>" ^
        "      <xsl:text>,sub=</xsl:text>" ^
        "      <xsl:value-of select=\"accumulator-after('a:sum') - accumulator-before('a:sum')\"/><xsl:text>;</xsl:text>" ^
        "    </xsl:for-each>" ^
        "    <xsl:text>TOT=</xsl:text><xsl:value-of select=\"accumulator-after('a:sum')\"/>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val runeOut = runSimple (xsl, xml)

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val () =
        if hasJava andalso hasSaxon then
          let
            val dir = "/tmp/rune-xslt-diff-acc"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            fun wr (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
            fun rd p = let val i1 = TextIO.openIn p val s = TextIO.inputAll i1 in TextIO.closeIn i1; s end
            (* Add use-accumulators='#all' on xsl:mode for Saxon-HE *)
            val saxonXsl =
              "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' xmlns:a='urn:acc'>" ^
              "  <xsl:mode use-accumulators='#all'/>" ^
              "  <xsl:output method='text'/>" ^
              "  <xsl:accumulator name='depth' as='xs:integer' initial-value='0'>" ^
              "    <xsl:accumulator-rule match='sec' phase='start' select='$value + 1'/>" ^
              "    <xsl:accumulator-rule match='sec' phase='end' select='$value - 1'/>" ^
              "  </xsl:accumulator>" ^
              "  <xsl:accumulator name='a:sum' as='xs:integer' initial-value='0'>" ^
              "    <xsl:accumulator-rule match='item' phase='start' select='$value + xs:integer(@v)'/>" ^
              "  </xsl:accumulator>" ^
              "  <xsl:template match='/'>" ^
              "    <xsl:for-each select='//sec'>" ^
              "      <xsl:value-of select='@id'/><xsl:text>:d=</xsl:text><xsl:value-of select=\"accumulator-before('depth')\"/><xsl:text>/</xsl:text><xsl:value-of select=\"accumulator-after('depth')\"/>" ^
              "      <xsl:text>,sub=</xsl:text>" ^
              "      <xsl:value-of select=\"accumulator-after('a:sum') - accumulator-before('a:sum')\"/><xsl:text>;</xsl:text>" ^
              "    </xsl:for-each>" ^
              "    <xsl:text>TOT=</xsl:text><xsl:value-of select=\"accumulator-after('a:sum')\"/>" ^
              "  </xsl:template>" ^
              "</xsl:stylesheet>"
            val () = wr (dir ^ "/in.xml", xml)
            val () = wr (dir ^ "/acc.xsl", saxonXsl)
            val st = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/acc.xsl > " ^ dir ^ "/sx.out 2>/dev/null")
            val sx = if OS.Process.isSuccess st then rd (dir ^ "/sx.out") else ""
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("differential agreement with Saxon-HE 9.9 on xsl:accumulator",
              OS.Process.isSuccess st andalso sx = runeOut)
          end
        else check ("Saxon-HE absent (skipped)", true)
    in
      check ("depth start/end + prefixed accumulator subtree subtotals + root total",
        runeOut = "s1:d=1/0,sub=22;s1a:d=2/1,sub=12;s2:d=1/0,sub=20;TOT=42")
    end

  fun testAccumulatorTextCountingAndRuleBody () =
    let
      val xml = "<doc><p>one</p><p>two</p><note>skip</note><p>three</p></doc>"
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:accumulator name='pCount' as='xs:integer' initial-value='0'>" ^
        "    <xsl:accumulator-rule match='p' phase='start'><xsl:sequence select='$value + 1'/></xsl:accumulator-rule>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:template match='p'><xsl:value-of select=\"accumulator-before('pCount')\"/>:<xsl:value-of select='.'/>;</xsl:template>" ^
        "  <xsl:template match='note'/>" ^
        "</xsl:stylesheet>"
    in
      check ("accumulator rule with sequence constructor body",
        runSimple (xsl, xml) = "1:one;2:two;3:three;")
    end

  val tests =
    Test.describe "xslt/accumulators"
      [Test.it "start-end-depth-subtree-sums-and-saxon-diff" testStartEndDepthAndSubtreeSums,
       Test.it "accumulator-rule-body" testAccumulatorTextCountingAndRuleBody]
end

structure XsltAccumulatorsTestsMain = Main (struct val name = "xslt/accumulators" val tests = XsltAccumulatorsTests.tests end)
val () = XsltAccumulatorsTestsMain.main ()
