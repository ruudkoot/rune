(* libraries: test/unit xml xdm xpath xslt uri *)
(* Unit and differential tests for XSLT 3.0 <xsl:iterate>, <xsl:param>,
   <xsl:next-iteration>, <xsl:break>, and <xsl:on-completion>
   (docs/plans/lib/xml-part2.md, M10). *)

structure XsltIterateTests =
struct
  val check = Expect.that

  fun runSimple (xslStr, xmlStr) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val res = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xmlStr)))
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun testRunningTotalAndOnCompletion () =
    let
      val xml = "<txns><t>10</t><t>25</t><t>-5</t><t>12</t></txns>"
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' exclude-result-prefixes='xs'>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:template match='/txns'>" ^
        "    <ledger>" ^
        "      <xsl:iterate select='t'>" ^
        "        <xsl:param name='balance' as='xs:integer' select='0'/>" ^
        "        <xsl:param name='count' as='xs:integer' select='0'/>" ^
        "        <xsl:on-completion>" ^
        "          <summary count='{$count}' final='{$balance}'/>" ^
        "        </xsl:on-completion>" ^
        "        <xsl:variable name='nextBal' select='$balance + xs:integer(.)'/>" ^
        "        <row n='{$count + 1}' bal='{$nextBal}'/>" ^
        "        <xsl:next-iteration>" ^
        "          <xsl:with-param name='balance' select='$nextBal'/>" ^
        "          <xsl:with-param name='count' select='$count + 1'/>" ^
        "        </xsl:next-iteration>" ^
        "      </xsl:iterate>" ^
        "    </ledger>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val out = runSimple (xsl, xml)
    in
      check ("iterate running total + on-completion",
        out = "<ledger><row n=\"1\" bal=\"10\"/><row n=\"2\" bal=\"35\"/><row n=\"3\" bal=\"30\"/><row n=\"4\" bal=\"42\"/><summary count=\"4\" final=\"42\"/></ledger>")
    end

  fun testBreakSuppressesOnCompletionAndPartialUpdate () =
    let
      val xml = "<nums><n>3</n><n>4</n><n>9</n><n>2</n></nums>"
      val xslBreak =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/nums'>" ^
        "    <xsl:iterate select='n'>" ^
        "      <xsl:param name='sum' as='xs:integer' select='0'/>" ^
        "      <xsl:param name='tag' as='xs:string' select=\"'INIT'\"/>" ^
        "      <xsl:on-completion><xsl:text>DONE:</xsl:text><xsl:value-of select='$sum'/></xsl:on-completion>" ^
        "      <xsl:variable name='newSum' select='$sum + xs:integer(.)'/>" ^
        "      <xsl:choose>" ^
        "        <xsl:when test='$newSum gt 10'>" ^
        "          <xsl:text>BEFORE_BREAK;</xsl:text>" ^
        "          <xsl:break><xsl:text>STOP@</xsl:text><xsl:value-of select='$newSum'/><xsl:text>:</xsl:text><xsl:value-of select='$tag'/></xsl:break>" ^
        "        </xsl:when>" ^
        "        <xsl:otherwise>" ^
        "          <xsl:value-of select='$newSum'/><xsl:text>,</xsl:text>" ^
        "          <xsl:next-iteration>" ^
        "            <xsl:with-param name='sum' select='$newSum'/>" ^
        "          </xsl:next-iteration>" ^
        "        </xsl:otherwise>" ^
        "      </xsl:choose>" ^
        "    </xsl:iterate>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val xslEmpty =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:iterate select='()'>" ^
        "      <xsl:param name='acc' select=\"'EMPTY_OK'\"/>" ^
        "      <xsl:on-completion><xsl:value-of select='$acc'/></xsl:on-completion>" ^
        "      <xsl:text>NEVER</xsl:text>" ^
        "    </xsl:iterate>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
    in
      check ("xsl:break preserves preceding output, keeps untouched param, suppresses on-completion",
        runSimple (xslBreak, xml) = "3,7,BEFORE_BREAK;STOP@16:INIT");
      check ("empty iterate runs on-completion immediately with initial param",
        runSimple (xslEmpty, "<r/>") = "EMPTY_OK")
    end

  fun testNestedIterateAndDifferentialSaxon () =
    let
      val xml = "<grid><row><c>1</c><c>2</c><c>0</c><c>9</c></row><row><c>3</c><c>4</c></row></grid>"
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/grid'>" ^
        "    <xsl:iterate select='row'>" ^
        "      <xsl:param name='grand' as='xs:integer' select='0'/>" ^
        "      <xsl:on-completion><xsl:text>TOTAL=</xsl:text><xsl:value-of select='$grand'/></xsl:on-completion>" ^
        "      <xsl:variable name='rowSum' as='xs:integer'>" ^
        "        <xsl:iterate select='c'>" ^
        "          <xsl:param name='s' as='xs:integer' select='0'/>" ^
        "          <xsl:on-completion select='$s'/>" ^
        "          <xsl:choose>" ^
        "            <xsl:when test='xs:integer(.) eq 0'><xsl:break select='$s'/></xsl:when>" ^
        "            <xsl:otherwise><xsl:next-iteration><xsl:with-param name='s' select='$s + xs:integer(.)'/></xsl:next-iteration></xsl:otherwise>" ^
        "          </xsl:choose>" ^
        "        </xsl:iterate>" ^
        "      </xsl:variable>" ^
        "      <xsl:value-of select='$rowSum'/><xsl:text>;</xsl:text>" ^
        "      <xsl:next-iteration><xsl:with-param name='grand' select='$grand + $rowSum'/></xsl:next-iteration>" ^
        "    </xsl:iterate>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val runeOut = runSimple (xsl, xml)

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val () =
        if hasJava andalso hasSaxon then
          let
            val dir = "/tmp/rune-xslt-diff-iter"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            fun wr (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
            fun rd p = let val i1 = TextIO.openIn p val s = TextIO.inputAll i1 in TextIO.closeIn i1; s end
            val () = wr (dir ^ "/in.xml", xml)
            val () = wr (dir ^ "/it.xsl", xsl)
            val st = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/it.xsl > " ^ dir ^ "/sx.out 2>/dev/null")
            val sx = if OS.Process.isSuccess st then rd (dir ^ "/sx.out") else ""
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("differential agreement with Saxon-HE 9.9 on nested xsl:iterate",
              OS.Process.isSuccess st andalso sx = runeOut)
          end
        else check ("Saxon-HE absent (skipped)", true)
    in
      check ("nested xsl:iterate with inner break stops at 0 then totals rows",
        runeOut = "3;7;TOTAL=10")
    end

  val tests =
    Test.describe "xslt/iterate"
      [Test.it "running-total-and-on-completion" testRunningTotalAndOnCompletion,
       Test.it "break-suppresses-on-completion-and-empty" testBreakSuppressesOnCompletionAndPartialUpdate,
       Test.it "nested-iterate-and-saxon-diff" testNestedIterateAndDifferentialSaxon]
end

structure XsltIterateTestsMain = Main (struct val name = "xslt/iterate" val tests = XsltIterateTests.tests end)
val () = XsltIterateTestsMain.main ()
