(* Streamable XSLT 3.0 transformation (<xsl:mode streamable="yes"> +
   <xsl:accumulator streamable="yes"> + <xsl:fork>) aggregating an XML ledger
   in bounded memory over XmlStream.

   Usage:
     stream_transform        -- run built-in demo ledger
     stream_transform FILE   -- stream XML FILE through the stylesheet *)
structure XsltStreamTransformExample =
struct
  val stylesheetXml =
    "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>\n" ^
    "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>\n" ^
    "  <xsl:accumulator name='total' initial-value='0' streamable='yes'>\n" ^
    "    <xsl:accumulator-rule match='entry' phase='start' select='$value + xs:integer(@amount)'/>\n" ^
    "  </xsl:accumulator>\n" ^
    "  <xsl:accumulator name='rows' initial-value='0' streamable='yes'>\n" ^
    "    <xsl:accumulator-rule match='entry' phase='start' select='$value + 1'/>\n" ^
    "  </xsl:accumulator>\n" ^
    "  <xsl:template match='/ledger'>\n" ^
    "    <summary>\n" ^
    "      <xsl:fork>\n" ^
    "        <xsl:sequence>\n" ^
    "          <items><xsl:apply-templates/></items>\n" ^
    "        </xsl:sequence>\n" ^
    "        <xsl:sequence>\n" ^
    "          <count><xsl:value-of select='accumulator-after(\"rows\")'/></count>\n" ^
    "          <total><xsl:value-of select='accumulator-after(\"total\")'/></total>\n" ^
    "        </xsl:sequence>\n" ^
    "      </xsl:fork>\n" ^
    "    </summary>\n" ^
    "  </xsl:template>\n" ^
    "  <xsl:template match='entry'>\n" ^
    "    <e id='{@id}' amount='{@amount}'/>\n" ^
    "  </xsl:template>\n" ^
    "</xsl:stylesheet>"

  val sampleLedger =
    "<ledger>\n" ^
    "  <entry id='a1' amount='100'/>\n" ^
    "  <entry id='a2' amount='250'/>\n" ^
    "  <entry id='a3' amount='75'/>\n" ^
    "</ledger>"

  fun runReader (r : XmlStream.reader) =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse stylesheetXml)
      val w = XmlStream.writerToSink XmlStream.defaultWriteOptions print
    in
      Xslt.transformStream Xslt.defaultRun ss (r, w);
      print "\n"
    end

  fun main () =
    case CommandLine.arguments () of
      [] => runReader (XmlStream.fromString XmlConfig.default sampleLedger)
    | [path] =>
        let val ins = BinIO.openIn path
        in
          runReader (XmlStream.fromBinStream XmlConfig.default ins)
            handle ex => (BinIO.closeIn ins; raise ex);
          BinIO.closeIn ins
        end
    | _ => print "usage: stream_transform [FILE.xml]\n"
end

val () = XsltStreamTransformExample.main ()
