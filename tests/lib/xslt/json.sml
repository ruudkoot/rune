(* libraries: test/unit xml xdm xpath xslt uri *)
(* Unit and differential tests for XSLT 3.0 JSON transformations:
   parse-json() + predicate pattern template matching (map, array, xs:integer,
   multi-predicate patterns), json-to-xml(), <xsl:map>/<xsl:map-entry>, and
   <xsl:output method="json|adaptive"/> (docs/plans/lib/xml-part2.md, M10). *)

structure XsltJsonTests =
struct
  val check = Expect.that

  fun runNoDoc (rcfg, xslStr) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val res = Xslt.transform rcfg ss NONE
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun runSimple (xslStr, xmlStr) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val res = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xmlStr)))
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun testPredicatePatternsOverJsonMapsAndArrays () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
        "  xmlns:xs='http://www.w3.org/2001/XMLSchema'" ^
        "  xmlns:map='http://www.w3.org/2005/xpath-functions/map'" ^
        "  xmlns:array='http://www.w3.org/2005/xpath-functions/array'" ^
        "  exclude-result-prefixes='#all'>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:template name='xsl:initial-template'>" ^
        "    <xsl:variable name='data' select=\"parse-json('{&quot;kind&quot;:&quot;catalog&quot;,&quot;items&quot;:[{&quot;type&quot;:&quot;book&quot;,&quot;title&quot;:&quot;ML&quot;,&quot;price&quot;:30},{&quot;type&quot;:&quot;pen&quot;,&quot;price&quot;:2}],&quot;active&quot;:true}')\"/>" ^
        "    <xsl:apply-templates select='$data'/>" ^
        "  </xsl:template>" ^
        "  <xsl:template match=\".[ . instance of map(*) ][ ?type = 'book' ]\" priority='2'>" ^
        "    <book title='{?title}' price='{?price}'/>" ^
        "  </xsl:template>" ^
        "  <xsl:template match=\".[ . instance of map(*) ]\" priority='1'>" ^
        "    <xsl:variable name='m' select='.'/>" ^
        "    <obj>" ^
        "      <xsl:for-each select='map:keys($m)'>" ^
        "        <xsl:sort select='.'/>" ^
        "        <xsl:variable name='k' select='.'/>" ^
        "        <field key='{$k}' val='{$m($k)}'/>" ^
        "      </xsl:for-each>" ^
        "    </obj>" ^
        "  </xsl:template>" ^
        "  <xsl:template match=\".[ . instance of map(*) ][ ?kind = 'catalog' ]\" priority='3'>" ^
        "    <catalog active='{?active}'>" ^
        "      <xsl:apply-templates select='?items'/>" ^
        "    </catalog>" ^
        "  </xsl:template>" ^
        "  <xsl:template match=\".[ . instance of array(*) ]\">" ^
        "    <list><xsl:apply-templates select='array:flatten(.)'/></list>" ^
        "  </xsl:template>" ^
        "  <xsl:template match=\".[ . instance of xs:string ]\"><s><xsl:value-of select='.'/></s></xsl:template>" ^
        "  <xsl:template match='.'>FALLBACK</xsl:template>" ^
        "</xsl:stylesheet>"
      val out = runNoDoc (Xslt.defaultRun, xsl)
    in
      check ("predicate patterns dispatch catalog map, array, book map, and generic map",
        out = "<catalog active=\"true\"><list><book title=\"ML\" price=\"30\"/><obj><field key=\"price\" val=\"2\"/><field key=\"type\" val=\"pen\"/></obj></list></catalog>")
    end

  fun testXmlToJsonMapAndDuplicateKeyError () =
    let
      val xml = "<users><u id='1' name='Ada'/><u id='2' name='Grace'/></users>"
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='json'/>" ^
        "  <xsl:template match='/users'>" ^
        "    <xsl:map>" ^
        "      <xsl:map-entry key=\"'count'\" select='count(u)'/>" ^
        "      <xsl:map-entry key=\"'users'\">" ^
        "        <xsl:sequence select='array { for $u in u return map { &quot;id&quot;: xs:integer($u/@id), &quot;name&quot;: string($u/@name) } }'/>" ^
        "      </xsl:map-entry>" ^
        "    </xsl:map>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val out = runSimple (xsl, xml)

      val dupXsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='json'/>" ^
        "  <xsl:template name='xsl:initial-template'>" ^
        "    <xsl:map>" ^
        "      <xsl:map-entry key=\"'a'\" select='1'/>" ^
        "      <xsl:map-entry key=\"'a'\" select='2'/>" ^
        "    </xsl:map>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val dupCode =
        (ignore (runNoDoc (Xslt.defaultRun, dupXsl)); NONE)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)
    in
      check ("xsl:map + xsl:map-entry + method='json' produces valid JSON",
        String.isSubstring "\"count\":2" out andalso
        String.isSubstring "\"Ada\"" out andalso
        String.isSubstring "\"Grace\"" out);
      check ("duplicate key in xsl:map raises XTDE3365", dupCode = SOME "XTDE3365")
    end

  fun testJsonToXmlAndDifferentialSaxon () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
        "  xmlns:fn='http://www.w3.org/2005/xpath-functions'" ^
        "  xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template name='xsl:initial-template'>" ^
        "    <xsl:apply-templates select=\"(10, 'hi', map{'x': 5}, [1, 2, 3])\"/>" ^
        "  </xsl:template>" ^
        "  <xsl:template match=\".[ . instance of xs:integer ]\">INT(<xsl:value-of select='. * 2'/>);</xsl:template>" ^
        "  <xsl:template match=\".[ . instance of xs:string ]\">STR(<xsl:value-of select='upper-case(.)'/>);</xsl:template>" ^
        "  <xsl:template match=\".[ . instance of map(*) ]\">MAP(<xsl:value-of select='?x'/>);</xsl:template>" ^
        "  <xsl:template match=\".[ . instance of array(*) ]\">ARR(<xsl:value-of select='array:size(.)' xmlns:array='http://www.w3.org/2005/xpath-functions/array'/>);</xsl:template>" ^
        "  <xsl:template match='.'>OTHER;</xsl:template>" ^
        "</xsl:stylesheet>"

      val runeOut = runNoDoc (Xslt.defaultRun, xsl)

      val j2xXsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:fn='http://www.w3.org/2005/xpath-functions'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template name='xsl:initial-template'>" ^
        "    <xsl:apply-templates select=\"json-to-xml('{&quot;a&quot;:1,&quot;b&quot;:[2,3]}')/fn:map\"/>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='fn:map'><xsl:apply-templates/></xsl:template>" ^
        "  <xsl:template match='fn:number[@key]'><xsl:value-of select='@key'/>=<xsl:value-of select='.'/>;</xsl:template>" ^
        "  <xsl:template match='fn:array[@key]'><xsl:value-of select='@key'/>=[<xsl:value-of select=\"string-join(fn:number, ',')\" />];</xsl:template>" ^
        "</xsl:stylesheet>"
      val j2xOut = runNoDoc (Xslt.defaultRun, j2xXsl)

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val () =
        if hasJava andalso hasSaxon then
          let
            val dir = "/tmp/rune-xslt-diff-json"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            fun wr (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
            fun rd p = let val i1 = TextIO.openIn p val s = TextIO.inputAll i1 in TextIO.closeIn i1; s end
            val () = wr (dir ^ "/j.xsl", xsl)
            val () = wr (dir ^ "/j2x.xsl", j2xXsl)
            val st1 = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -it -xsl:" ^ dir ^ "/j.xsl > " ^ dir ^ "/sx1.out 2>/dev/null")
            val sx1 = if OS.Process.isSuccess st1 then rd (dir ^ "/sx1.out") else ""
            val st2 = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -it -xsl:" ^ dir ^ "/j2x.xsl > " ^ dir ^ "/sx2.out 2>/dev/null")
            val sx2 = if OS.Process.isSuccess st2 then rd (dir ^ "/sx2.out") else ""
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("differential agreement with Saxon-HE 9.9 on predicate patterns over int/str/map/array",
              OS.Process.isSuccess st1 andalso sx1 = runeOut);
            check ("differential agreement with Saxon-HE 9.9 on json-to-xml() templates",
              OS.Process.isSuccess st2 andalso sx2 = j2xOut)
          end
        else check ("Saxon-HE absent (skipped)", true)
    in
      check ("predicate patterns over int, string, map, array", runeOut = "INT(20);STR(HI);MAP(5);ARR(3);");
      check ("json-to-xml() template dispatch", j2xOut = "a=1;b=[2,3];")
    end

  val tests =
    Test.describe "xslt/json"
      [Test.it "predicate-patterns-over-json-maps-and-arrays" testPredicatePatternsOverJsonMapsAndArrays,
       Test.it "xml-to-json-map-and-dup-error" testXmlToJsonMapAndDuplicateKeyError,
       Test.it "json-to-xml-and-saxon-diff" testJsonToXmlAndDifferentialSaxon]
end

structure XsltJsonTestsMain = Main (struct val name = "xslt/json" val tests = XsltJsonTests.tests end)
val () = XsltJsonTestsMain.main ()
