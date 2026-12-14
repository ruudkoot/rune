(* M14 bounded-memory XSLT 3.0 streaming proof: streams N MiB (default 256 MiB,
   CI check 32 MiB) of XML through Xslt.transformStream with a streamable="yes"
   stylesheet using <xsl:accumulator streamable="yes"> and <xsl:fork>, writing
   to a constant-memory byte-counting XmlStream.writer sink inside a capped
   16 MiB VM heap (--heap-size 16777216 --heap-limit 16777216). *)
structure XsltStreamBound =
struct
  val stylesheetXml =
    "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>\n" ^
    "  <xsl:mode streamable='yes' on-no-match='shallow-skip'/>\n" ^
    "  <xsl:accumulator name='rowCount' initial-value='0' streamable='yes'>\n" ^
    "    <xsl:accumulator-rule match='record' phase='start' select='$value + 1'/>\n" ^
    "  </xsl:accumulator>\n" ^
    "  <xsl:accumulator name='amountSum' initial-value='0' streamable='yes'>\n" ^
    "    <xsl:accumulator-rule match='record' phase='start' select='$value + xs:integer(@amount)'/>\n" ^
    "  </xsl:accumulator>\n" ^
    "  <xsl:template match='/stream'>\n" ^
    "    <result>\n" ^
    "      <xsl:fork>\n" ^
    "        <xsl:sequence>\n" ^
    "          <records><xsl:apply-templates/></records>\n" ^
    "        </xsl:sequence>\n" ^
    "        <xsl:sequence>\n" ^
    "          <totalCount><xsl:value-of select='accumulator-after(\"rowCount\")'/></totalCount>\n" ^
    "        </xsl:sequence>\n" ^
    "        <xsl:sequence>\n" ^
    "          <totalAmount><xsl:value-of select='accumulator-after(\"amountSum\")'/></totalAmount>\n" ^
    "        </xsl:sequence>\n" ^
    "      </xsl:fork>\n" ^
    "    </result>\n" ^
    "  </xsl:template>\n" ^
    "  <xsl:template match='record'>\n" ^
    "    <r c='{@category}' a='{@amount}'/>\n" ^
    "  </xsl:template>\n" ^
    "</xsl:stylesheet>"

  val headerBytes = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<stream>\n"
  val footerBytes = Byte.stringToBytes "</stream>\n"

  val oneRecord =
    "<record id=\"r0000001\" category=\"eng\" amount=\"17\"><item>Streaming XSLT 3.0 in bounded memory and constant heap</item></record>\n"
  val recordsPerChunk = 128
  val chunkBytes =
    Byte.stringToBytes (String.concat (List.tabulate (recordsPerChunk, fn _ => oneRecord)))
  val chunkLen = Word8Vector.length chunkBytes

  val targetBytes =
    case CommandLine.arguments () of
      [s] => (case Int.fromString s of SOME mb => mb * 1024 * 1024 | NONE => 256 * 1024 * 1024)
    | _ => 256 * 1024 * 1024

  val targetChunks = (targetBytes + chunkLen - 1) div chunkLen

  fun main () =
    let
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse stylesheetXml)
      val stage = ref 0
      val sentChunks = ref 0
      val inputBytes = ref 0
      fun refill () =
        case !stage of
          0 =>
            (stage := 1;
             inputBytes := !inputBytes + Word8Vector.length headerBytes;
             SOME (Word8VectorSlice.full headerBytes))
        | 1 =>
            if !sentChunks < targetChunks then
              (sentChunks := !sentChunks + 1;
               inputBytes := !inputBytes + chunkLen;
               SOME (Word8VectorSlice.full chunkBytes))
            else
              (stage := 2;
               inputBytes := !inputBytes + Word8Vector.length footerBytes;
               SOME (Word8VectorSlice.full footerBytes))
        | _ => NONE

      val outBytes = ref 0
      val tailBuf = ref ""
      fun sink (s : string) =
        let
          val combined = !tailBuf ^ s
          val n = size combined
          val keep = if n > 256 then String.substring (combined, n - 256, 256) else combined
        in
          outBytes := !outBytes + size s;
          tailBuf := keep
        end

      val cfg = XmlConfig.withLimits XmlConfig.unlimited XmlConfig.default
      val reader = XmlStream.fromChunks cfg refill
      val writer = XmlStream.writerToSink XmlStream.defaultWriteOptions sink
      val () = Xslt.transformStream Xslt.defaultRun ss (reader, writer)
      val expectedRecords = targetChunks * recordsPerChunk
      val expectedSum = expectedRecords * 17
      val expectedTail =
        "<totalCount>" ^ Int.toString expectedRecords ^ "</totalCount>" ^
        "<totalAmount>" ^ Int.toString expectedSum ^ "</totalAmount></result>"
      val ok =
        !inputBytes >= targetBytes
        andalso !outBytes > 0
        andalso String.isSuffix expectedTail (!tailBuf)
    in
      print ((if ok then "PASS" else "FAIL") ^ " xslt-stream-bound: inBytes=" ^
             Int.toString (!inputBytes) ^ " outBytes=" ^ Int.toString (!outBytes) ^
             " records=" ^ Int.toString expectedRecords ^
             " sum=" ^ Int.toString expectedSum ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = XsltStreamBound.main ()
