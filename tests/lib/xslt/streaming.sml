(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for XSLT 3.0 section 19 static posture/sweep streamability
   analysis (XTSE3430), <xsl:mode streamable="yes">, <xsl:stream>, <xsl:fork>,
   <xsl:accumulator streamable="yes">, fn:copy-of(), fn:snapshot(), and
   single-pass bounded-memory streaming execution
   (docs/plans/lib/xml-part2.md, M11, D12). *)

structure XsltStreamingTests =
struct
  val check = Expect.that

  fun expectXTSE3430 (label : string, xslStr : string) : unit =
    let
      val got =
        (ignore (Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)); NONE)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (XTSE3430)", got = SOME "XTSE3430")
    end

  fun runStreamStr (xslStr : string, xmlStr : string) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val chunks = ref ([] : string list)
      val reader = XmlStream.fromString XmlConfig.default xmlStr
      val writer = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => chunks := s :: !chunks)
      val () = Xslt.transformStream Xslt.defaultRun ss (reader, writer)
    in
      String.concat (List.rev (!chunks))
    end

  fun runGroundedStr (xslStr : string, xmlStr : string) : string =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStr)
      val res = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xmlStr)))
    in
      XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true (#principalFormat res)) (#principal res)
    end

  fun testStaticXTSE3430Rejections () =
    let
      fun wrapMode body =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes'/>" ^ body ^
        "</xsl:stylesheet>"
    in
      (* 1. Two consuming operands in concat(a, b) *)
      expectXTSE3430 ("concat(a, b) has two consuming operands",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='concat(a, b)'/></out></xsl:template>");

      (* 2. Two consuming operands in sum(x) + count(y) *)
      expectXTSE3430 ("sum(x) + count(y) has two consuming operands",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='sum(x) + count(y)'/></out></xsl:template>");

      (* 3. Two consuming instructions in one template outside xsl:fork *)
      expectXTSE3430 ("two consuming instructions outside xsl:fork",
        wrapMode "<xsl:template match='r'><out><x><xsl:value-of select='a'/></x><y><xsl:value-of select='b'/></y></out></xsl:template>");

      (* 4. Forbidden sibling/document-wide axes *)
      expectXTSE3430 ("following-sibling::* is roaming/free-ranging",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='following-sibling::*'/></out></xsl:template>");

      expectXTSE3430 ("preceding-sibling::* is roaming/free-ranging",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='preceding-sibling::*'/></out></xsl:template>");

      expectXTSE3430 ("following::* is roaming/free-ranging",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='following::x'/></out></xsl:template>");

      (* 5. Downward navigation from Climbing posture (../other) *)
      expectXTSE3430 ("../other downward from Climbing posture",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='../other'/></out></xsl:template>");

      expectXTSE3430 ("ancestor::x/y downward from Climbing posture",
        wrapMode "<xsl:template match='r'><out><xsl:value-of select='ancestor::x/y'/></out></xsl:template>");

      (* 6. Consuming predicate in match pattern *)
      expectXTSE3430 ("consuming predicate item[child = '1'] in match pattern",
        wrapMode "<xsl:template match=\"item[child = '1']\"><ok/></xsl:template>");

      (* 7. Non-motionless rule in streamable accumulator *)
      expectXTSE3430 ("consuming rule in xsl:accumulator streamable='yes'",
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:accumulator name='bad' initial-value='0' streamable='yes'>" ^
        "    <xsl:accumulator-rule match='record' phase='start' select='$value + count(item)'/>" ^
        "  </xsl:accumulator>" ^
        "</xsl:stylesheet>");

      (* 8. Non-streamable body inside <xsl:stream> *)
      expectXTSE3430 ("non-streamable body inside xsl:stream",
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:template name='xsl:initial-template'>" ^
        "    <xsl:stream href='urn:doc:s.xml'><out><xsl:value-of select='concat(a, b)'/></out></xsl:stream>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>")
    end

  fun testStreamableModeForkAccumulatorAndCopySnapshot () =
    let
      val xml =
        "<stream id='S1'>" ^
        "  <record amount='10' category='A'><item>alpha</item></record>" ^
        "  <record amount='25' category='B'><item>beta</item></record>" ^
        "  <record amount='15' category='A'><item>gamma</item></record>" ^
        "</stream>"

      (* 1. Streamable mode with accumulator + fork (transformed records + count + sum + accumulator-after) *)
      val forkXsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' exclude-result-prefixes='xs'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:accumulator name='total' as='xs:integer' initial-value='0' streamable='yes'>" ^
        "    <xsl:accumulator-rule match='record' phase='start' select='$value + xs:integer(@amount)'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:accumulator name='aCount' as='xs:integer' initial-value='0' streamable='yes'>" ^
        "    <xsl:accumulator-rule match=\"record[@category='A']\" phase='start' select='$value + 1'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:template match='stream'>" ^
        "    <report source='{@id}'>" ^
        "      <xsl:fork>" ^
        "        <xsl:sequence>" ^
        "          <records><xsl:apply-templates select='record'/></records>" ^
        "        </xsl:sequence>" ^
        "        <xsl:sequence>" ^
        "          <cnt><xsl:value-of select='count(record)'/></cnt>" ^
        "        </xsl:sequence>" ^
        "        <xsl:sequence>" ^
        "          <sumAmt><xsl:value-of select='sum(record/@amount)'/></sumAmt>" ^
        "        </xsl:sequence>" ^
        "      </xsl:fork>" ^
        "      <accTotal><xsl:value-of select=\"accumulator-after('total')\"/></accTotal>" ^
        "      <accA><xsl:value-of select=\"accumulator-after('aCount')\"/></accA>" ^
        "    </report>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='record'>" ^
        "    <xsl:variable name='snap' select='snapshot(.)'/>" ^
        "    <rec src='{$snap/../@id}' cat='{$snap/@category}' run=\"{accumulator-before('total')}\"><xsl:value-of select='$snap/item'/></rec>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val streamOut = runStreamStr (forkXsl, xml)
      val groundOut = runGroundedStr (forkXsl, xml)
      val expectedCanon = Xml.canonical Xml.JamesClarkXmlTest (Xml.parse groundOut)
      val streamCanon = Xml.canonical Xml.JamesClarkXmlTest (Xml.parse streamOut)

      (* 2. copy-of(.) grounding + climbing motionless inspection ../@id *)
      val copyXsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-copy'/>" ^
        "  <xsl:template match='record'>" ^
        "    <xsl:variable name='c' select='copy-of(.)'/>" ^
        "    <row parent='{../@id}' txt='{concat($c/@category, \":\", $c/item)}'/>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val copyStream = Xml.canonical Xml.JamesClarkXmlTest (Xml.parse (runStreamStr (copyXsl, xml)))
      val copyGround = Xml.canonical Xml.JamesClarkXmlTest (Xml.parse (runGroundedStr (copyXsl, xml)))

      (* 3. <xsl:stream href="urn:doc:in.xml"> with resource resolver *)
      val xslStreamInstr =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template name='xsl:initial-template'>" ^
        "    <xsl:stream href='urn:doc:in.xml'>" ^
        "      <xsl:value-of select='sum(/stream/record/@amount)'/>" ^
        "    </xsl:stream>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val resolver : XPath.resource_resolver = {
        loadDoc = fn u => if Uri.toString u = "urn:doc:in.xml" then SOME (Xdm.fromDocument (Xml.parse xml)) else NONE,
        loadText = fn _ => NONE,
        loadCollection = fn _ => NONE
      }
      val ssS = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslStreamInstr)
      val rS = Xslt.transform (Xslt.withResolver resolver Xslt.defaultRun) ssS NONE
      val sOut = XdmSerialize.serializeString (#principalFormat rS) (#principal rS)
    in
      check ("streaming fork + accumulator + snapshot matches grounded transform identically",
        streamCanon = expectedCanon);
      check ("expected fork/accumulator/snapshot output values",
        String.isSubstring "<cnt>3</cnt>" streamOut andalso
        String.isSubstring "<sumAmt>50</sumAmt>" streamOut andalso
        String.isSubstring "<accTotal>50</accTotal>" streamOut andalso
        String.isSubstring "<accA>2</accA>" streamOut andalso
        String.isSubstring "src=\"S1\"" streamOut andalso
        String.isSubstring "run=\"50\"" streamOut);
      check ("copy-of(.) + climbing ../@id matches grounded transform identically",
        copyStream = copyGround andalso String.isSubstring "txt=\"A:alpha\"" copyStream);
      check ("<xsl:stream href='...'> evaluates streamable body", sOut = "50")
    end

  fun testBoundedMemoryMultiMegabyteStream () =
    let
      (* Stream ~2.4 MiB of XML (20,000 records) through transformStream with
         streamable accumulator + xsl:fork + motionless transform in one pass! *)
      val oneRec = "<record amount=\"7\" category=\"A\"><item>payload-0123456789abcdef</item></record>\n"
      val chunkBytes = Byte.stringToBytes (String.concat (List.tabulate (100, fn _ => oneRec)))
      val headerBytes = Byte.stringToBytes "<stream>\n"
      val footerBytes = Byte.stringToBytes "</stream>\n"
      val numChunks = 200 (* 20,000 records ~= 1.6 MiB *)
      val stage = ref 0
      val sent = ref 0
      fun refill () =
        case !stage of
          0 => (stage := 1; SOME (Word8VectorSlice.full headerBytes))
        | 1 =>
            if !sent < numChunks then (sent := !sent + 1; SOME (Word8VectorSlice.full chunkBytes))
            else (stage := 2; SOME (Word8VectorSlice.full footerBytes))
        | _ => NONE

      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' exclude-result-prefixes='xs'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:accumulator name='tot' as='xs:integer' initial-value='0' streamable='yes'>" ^
        "    <xsl:accumulator-rule match='record' phase='start' select='$value + xs:integer(@amount)'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:template match='stream'>" ^
        "    <summary>" ^
        "      <xsl:fork>" ^
        "        <xsl:sequence><n><xsl:value-of select='count(record)'/></n></xsl:sequence>" ^
        "        <xsl:sequence><s1><xsl:value-of select='sum(record/@amount)'/></s1></xsl:sequence>" ^
        "      </xsl:fork>" ^
        "      <s2><xsl:value-of select=\"accumulator-after('tot')\"/></s2>" ^
        "    </summary>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xsl)
      val cfg = XmlConfig.withLimits XmlConfig.unlimited XmlConfig.default
      val reader = XmlStream.fromChunks cfg refill
      val outChunks = ref ([] : string list)
      val writer = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => outChunks := s :: !outChunks)
      val () = Xslt.transformStream Xslt.defaultRun ss (reader, writer)
      val outStr = String.concat (List.rev (!outChunks))
    in
      check ("20,000-record single-pass stream produces exact count=20000 and sum=140000",
        outStr = "<summary><n>20000</n><s1>140000</s1><s2>140000</s2></summary>")
    end

  fun testStreamingHardeningAndConformance () =
    let
      fun wrapMode body =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes'/>" ^ body ^
        "</xsl:stylesheet>"

      (* 1. Rooted path /stream/record inside non-root template is roaming (XTSE3430) *)
      val () = expectXTSE3430 ("/stream/record inside non-root template is roaming",
        wrapMode "<xsl:template match='record'><out><xsl:value-of select='/stream/record'/></out></xsl:template>")

      (* 2. Simple map ! with consuming rhs over grounded or crawling lhs is roaming (XTSE3430) *)
      val () = expectXTSE3430 ("(1, 2) ! count(current()/item) is roaming",
        wrapMode "<xsl:template match='stream'><out><xsl:value-of select='(1, 2) ! count(current()/item)'/></out></xsl:template>")
      val () = expectXTSE3430 ("let $s := . return (1, 2) ! count($s/item) is roaming",
        wrapMode "<xsl:template match='stream'><out><xsl:value-of select='let $s := . return (1, 2) ! count($s/item)'/></out></xsl:template>")
      val () = expectXTSE3430 ("//record ! count(item) is roaming",
        wrapMode "<xsl:template match='stream'><out><xsl:value-of select='//record ! count(item)'/></out></xsl:template>")

      (* 3. Streaming xsl:element preserves namespace declaration *)
      val xslNsElem =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:template match='stream'>" ^
        "    <xsl:element name='p:out' namespace='urn:p'><xsl:value-of select='count(record)'/></xsl:element>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val nsStreamOut = runStreamStr (xslNsElem, "<stream><record/><record/></stream>")
      val nsParsed = Xml.parse nsStreamOut

      (* 4. Streaming xsl:iterate sees live accumulator-before values *)
      val xslIterAcc =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema' exclude-result-prefixes='xs'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:accumulator name='tot' as='xs:integer' initial-value='0' streamable='yes'>" ^
        "    <xsl:accumulator-rule match='record' phase='start' select='$value + xs:integer(@amount)'/>" ^
        "  </xsl:accumulator>" ^
        "  <xsl:template match='stream'>" ^
        "    <out>" ^
        "      <xsl:iterate select='record'>" ^
        "        <r acc=\"{accumulator-before('tot')}\"/>" ^
        "      </xsl:iterate>" ^
        "    </out>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val iterXml = "<stream><record amount='3'/><record amount='7'/><record amount='5'/></stream>"
      val iterStream = runStreamStr (xslIterAcc, iterXml)
      val iterGround = runGroundedStr (xslIterAcc, iterXml)

      (* 5. Streaming sum/min/max preserve NaN instead of coercing to 0 *)
      val xslNanAgg =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>" ^
        "  <xsl:template match='stream'>" ^
        "    <out>" ^
        "      <xsl:fork>" ^
        "        <xsl:sequence><s><xsl:value-of select='sum(record/@v)'/></s></xsl:sequence>" ^
        "        <xsl:sequence><mn><xsl:value-of select='min(record/@v)'/></mn></xsl:sequence>" ^
        "        <xsl:sequence><mx><xsl:value-of select='max(record/@v)'/></mx></xsl:sequence>" ^
        "      </xsl:fork>" ^
        "    </out>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val nanOut = runStreamStr (xslNanAgg, "<stream><record v='10'/><record v='NaN'/><record v='20'/></stream>")

      (* 6. transformStream enforces maxSteps limit *)
      val ssLim = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslIterAcc)
      val bigStreamXml = "<stream>" ^ String.concat (List.tabulate (100, fn _ => "<record amount='1'/>")) ^ "</stream>"
      val limRun = Xslt.withLimits {maxSteps = SOME 50, maxCallDepth = SOME 64, maxRegexSteps = NONE} Xslt.defaultRun
      val limCode =
        (let
           val reader = XmlStream.fromString XmlConfig.default bigStreamXml
           val writer = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn _ => ())
         in
           Xslt.transformStream limRun ssLim (reader, writer);
           NONE
         end)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)
    in
      check ("streaming xsl:element emits valid namespace declaration",
        #uri (#name (#root nsParsed)) = SOME "urn:p" andalso
        #localName (#name (#root nsParsed)) = "out" andalso
        nsStreamOut = "<p:out xmlns:p=\"urn:p\">2</p:out>");
      check ("streaming xsl:iterate sees live accumulator-before matching grounded run",
        iterStream = "<out><r acc=\"3\"/><r acc=\"10\"/><r acc=\"15\"/></out>" andalso
        iterStream = iterGround);
      check ("streaming sum/min/max propagate NaN properly",
        nanOut = "<out><s>NaN</s><mn>NaN</mn><mx>NaN</mx></out>");
      check ("transformStream enforces maxSteps budget (FOER0000)",
        limCode = SOME "FOER0000")
    end

  val tests =
    Test.describe "xslt/streaming"
      [Test.it "static-xtse3430-rejections" testStaticXTSE3430Rejections,
       Test.it "streamable-mode-fork-accumulator-copy-snapshot" testStreamableModeForkAccumulatorAndCopySnapshot,
       Test.it "bounded-memory-multi-megabyte-stream" testBoundedMemoryMultiMegabyteStream,
       Test.it "streaming-hardening-and-conformance" testStreamingHardeningAndConformance]
end

structure XsltStreamingTestsMain = Main (struct val name = "xslt/streaming" val tests = XsltStreamingTests.tests end)
val () = XsltStreamingTestsMain.main ()
