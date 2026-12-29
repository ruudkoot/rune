(* libraries: test/unit xml xdm xpath xslt uri *)
(* Unit and differential tests for XSLT 3.0 <xsl:for-each-group>
   (group-by, group-adjacent, group-starting-with, group-ending-with,
   composite="yes", fn:current-group(), fn:current-grouping-key()) and
   <xsl:merge> (fn:current-merge-group(), fn:current-merge-key())
   (docs/plans/lib/xml-part2.md, M10). *)

structure XsltGroupingTests =
struct
  val check = Expect.that

  fun runSimple (xslStr, xmlStr) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val res = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xmlStr)))
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun testGroupByAndComposite () =
    let
      val xml =
        "<sales>" ^
        "  <sale region='EU' yr='2025' amt='10'/>" ^
        "  <sale region='US' yr='2025' amt='20'/>" ^
        "  <sale region='EU' yr='2026' amt='30'/>" ^
        "  <sale region='EU' yr='2025' amt='15'/>" ^
        "  <sale region='US' yr='2025' amt='5'/>" ^
        "</sales>"

      val xslBy =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each-group select='sales/sale' group-by='@region'>" ^
        "      <xsl:sort select='current-grouping-key()'/>" ^
        "      <xsl:value-of select='current-grouping-key()'/><xsl:text>=</xsl:text><xsl:value-of select='sum(current-group()/@amt)'/><xsl:text>;</xsl:text>" ^
        "    </xsl:for-each-group>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val xslComposite =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each-group select='sales/sale' group-by='(@region, @yr)' composite='yes'>" ^
        "      <xsl:value-of select=\"string-join(current-grouping-key(), '/')\"/><xsl:text>=</xsl:text><xsl:value-of select='sum(current-group()/@amt)'/><xsl:text>;</xsl:text>" ^
        "    </xsl:for-each-group>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val outBy = runSimple (xslBy, xml)
      val outComp = runSimple (xslComposite, xml)

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val () =
        if hasJava andalso hasSaxon then
          let
            val dir = "/tmp/rune-xslt-diff-gby"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            fun wr (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
            fun rd p = let val i1 = TextIO.openIn p val s = TextIO.inputAll i1 in TextIO.closeIn i1; s end
            val () = wr (dir ^ "/in.xml", xml)
            val () = wr (dir ^ "/comp.xsl", xslComposite)
            val st = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/comp.xsl > " ^ dir ^ "/sx.out 2>/dev/null")
            val sx = if OS.Process.isSuccess st then rd (dir ^ "/sx.out") else ""
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("differential agreement with Saxon-HE 9.9 on group-by composite='yes'",
              OS.Process.isSuccess st andalso sx = outComp)
          end
        else check ("Saxon-HE absent (skipped)", true)
    in
      check ("group-by with sort and sum(current-group())", outBy = "EU=55;US=25;");
      check ("group-by composite='yes'", outComp = "EU/2025=25;US/2025=25;EU/2026=30;")
    end

  fun testGroupAdjacentStartingAndEnding () =
    let
      val adjXml = "<doc><p c='a'>1</p><p c='a'>2</p><p c='b'>3</p><p c='a'>4</p></doc>"
      val xslAdj =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each-group select='doc/p' group-adjacent='@c'>" ^
        "      <xsl:value-of select='current-grouping-key()'/><xsl:text>(</xsl:text><xsl:value-of select=\"string-join(current-group(), ',')\" /><xsl:text>);</xsl:text>" ^
        "    </xsl:for-each-group>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val flatXml = "<body1><h1>A</h1><p>1</p><p>2</p><h1>B</h1><p>3</p></body1>"
      val xslStart =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:template match='/body1'>" ^
        "    <doc>" ^
        "      <xsl:for-each-group select='*' group-starting-with='h1'>" ^
        "        <sec title='{current-group()[1]}'><xsl:value-of select=\"string-join(current-group()[position() gt 1], ',')\" /></sec>" ^
        "      </xsl:for-each-group>" ^
        "    </doc>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val endXml = "<lines><l>a</l><l>b</l><l end='yes'>c</l><l>d</l><l end='yes'>e</l></lines>"
      val xslEnd =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each-group select='lines/l' group-ending-with=\"l[@end='yes']\">" ^
        "      <xsl:text>[</xsl:text><xsl:value-of select=\"string-join(current-group(), '')\" /><xsl:text>]</xsl:text>" ^
        "    </xsl:for-each-group>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
    in
      check ("group-adjacent preserves runs", runSimple (xslAdj, adjXml) = "a(1,2);b(3);a(4);");
      check ("group-starting-with flat-to-nested sections",
        runSimple (xslStart, flatXml) = "<doc><sec title=\"A\">1,2</sec><sec title=\"B\">3</sec></doc>");
      check ("group-ending-with", runSimple (xslEnd, endXml) = "[abc][de]")
    end

  fun testMergeAndDifferentialSaxon () =
    let
      val xml =
        "<data>" ^
        "  <s1><e k='1' v='a1'/><e k='3' v='a3'/><e k='5' v='a5'/></s1>" ^
        "  <s2><e k='2' v='b2'/><e k='3' v='b3'/><e k='4' v='b4'/></s2>" ^
        "</data>"

      val xslMerge =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:merge>" ^
        "      <xsl:merge-source name='left' select='data/s1/e'>" ^
        "        <xsl:merge-key select='@k' data-type='number'/>" ^
        "      </xsl:merge-source>" ^
        "      <xsl:merge-source name='right' select='data/s2/e'>" ^
        "        <xsl:merge-key select='@k' data-type='number'/>" ^
        "      </xsl:merge-source>" ^
        "      <xsl:merge-action>" ^
        "        <xsl:value-of select='current-merge-key()'/><xsl:text>:</xsl:text>" ^
        "        <xsl:value-of select=\"string-join(current-merge-group('left')/@v, ',')\" /><xsl:text>/</xsl:text>" ^
        "        <xsl:value-of select=\"string-join(current-merge-group('right')/@v, ',')\" /><xsl:text>|</xsl:text>" ^
        "        <xsl:value-of select='count(current-merge-group())'/><xsl:text>;</xsl:text>" ^
        "      </xsl:merge-action>" ^
        "    </xsl:merge>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val runeOut = runSimple (xslMerge, xml)

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val () =
        if hasJava andalso hasSaxon then
          let
            val dir = "/tmp/rune-xslt-diff-grp"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            fun wr (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
            fun rd p = let val i1 = TextIO.openIn p val s = TextIO.inputAll i1 in TextIO.closeIn i1; s end
            val () = wr (dir ^ "/in.xml", xml)
            val () = wr (dir ^ "/merge.xsl", xslMerge)
            val st = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/merge.xsl > " ^ dir ^ "/sx.out 2>/dev/null")
            val sx = if OS.Process.isSuccess st then rd (dir ^ "/sx.out") else ""
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("differential agreement with Saxon-HE 9.9 on xsl:merge",
              OS.Process.isSuccess st andalso sx = runeOut)
          end
        else check ("Saxon-HE absent (skipped)", true)
    in
      check ("k-way xsl:merge with named current-merge-group",
        runeOut = "1:a1/|1;2:/b2|1;3:a3/b3|2;4:/b4|1;5:a5/|1;")
    end

  fun testGroupingHardeningAndSortEdgeCases () =
    let
      val xslBadMergeSrc =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:merge>" ^
        "      <xsl:merge-source name='s1' select='r/e'><xsl:merge-key select='@k'/></xsl:merge-source>" ^
        "      <xsl:merge-action><xsl:value-of select=\"count(current-merge-group('nope'))\"/></xsl:merge-action>" ^
        "    </xsl:merge>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val badSrcCode =
        (ignore (runSimple (xslBadMergeSrc, "<r><e k='1'/></r>")); NONE)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)

      val caseXml = "<r><i k='a'/><i k='A'/><i k='b'/><i k='B'/></r>"
      val xslCaseOrder =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each-group select='r/i' group-by='@k'>" ^
        "      <xsl:sort select='current-grouping-key()' case-order='upper-first'/>" ^
        "      <xsl:value-of select='current-grouping-key()'/>" ^
        "    </xsl:for-each-group>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val nanSortXml = "<r><i v='2'/><i v='bad'/><i v='1'/></r>"
      val xslNanSort =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each-group select='r/i' group-by='@v'>" ^
        "      <xsl:sort select='number(current-grouping-key())' data-type='number'/>" ^
        "      <xsl:value-of select='current-grouping-key()'/><xsl:text>,</xsl:text>" ^
        "    </xsl:for-each-group>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val xslNanMerge =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:merge>" ^
        "      <xsl:merge-source name='s1' select='r/a/e'><xsl:merge-key select='@k' data-type='number'/></xsl:merge-source>" ^
        "      <xsl:merge-source name='s2' select='r/b/e'><xsl:merge-key select='@k' data-type='number'/></xsl:merge-source>" ^
        "      <xsl:merge-action><xsl:value-of select='current-merge-key()'/><xsl:text>:</xsl:text><xsl:value-of select='count(current-merge-group())'/><xsl:text>;</xsl:text></xsl:merge-action>" ^
        "    </xsl:merge>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val bigGrpXml =
        "<r>" ^ String.concat (List.tabulate (500, fn i =>
          "<e g='g" ^ Int.toString (i mod 25) ^ "' v='1'/>")) ^ "</r>"
      val xslBigGrp =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:variable name='cnt'>" ^
        "      <xsl:for-each-group select='r/e' group-by='@g'>1</xsl:for-each-group>" ^
        "    </xsl:variable>" ^
        "    <xsl:value-of select='string-length($cnt)'/>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
    in
      check ("current-merge-group with unknown source raises XTDE3490", badSrcCode = SOME "XTDE3490");
      check ("for-each-group sort honors case-order='upper-first'",
        runSimple (xslCaseOrder, caseXml) = "AaBb");
      check ("for-each-group numeric sort handles NaN deterministically",
        runSimple (xslNanSort, nanSortXml) = "bad,1,2,");
      check ("xsl:merge handles NaN numeric merge keys cleanly",
        runSimple (xslNanMerge, "<r><a><e k='NaN'/><e k='2'/></a><b><e k='NaN'/><e k='1'/></b></r>") = "NaN:2;1:1;2:1;");
      check ("500-item indexed group-by produces all 25 groups cleanly",
        runSimple (xslBigGrp, bigGrpXml) = "25")
    end

  val tests =
    Test.describe "xslt/grouping"
      [Test.it "group-by-and-composite" testGroupByAndComposite,
       Test.it "group-adjacent-starting-ending" testGroupAdjacentStartingAndEnding,
       Test.it "merge-and-differential-saxon" testMergeAndDifferentialSaxon,
       Test.it "grouping-hardening-and-sort-edge-cases" testGroupingHardeningAndSortEdgeCases]
end

structure XsltGroupingTestsMain = Main (struct val name = "xslt/grouping" val tests = XsltGroupingTests.tests end)
val () = XsltGroupingTestsMain.main ()
