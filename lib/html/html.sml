(* Pure immutable HTML Living Standard DOM tree ADT, section 13.2 / section 13.4 parser,
   section 13.3 serializer, Wadler-Lindig pretty printing, html5lib test formatting,
   and XML interop.

   Implements: HTML *)
structure Html :> HTML =
struct
  open HtmlDom

  (* ---- Parsing ---- *)

  fun parseWithErrors cfg s =
    HtmlTree.parseWithErrors cfg s

  fun parseWith cfg s =
    #document (parseWithErrors cfg s)

  fun parse s =
    parseWith HtmlConfig.default s

  fun parseBytesWithErrors cfg bytes =
    HtmlTree.parseBytesWithErrors cfg bytes

  fun parseBytes cfg bytes =
    #document (parseBytesWithErrors cfg bytes)

  fun parseFileWithErrors cfg path =
    HtmlTree.parseFileWithErrors cfg path

  fun parseFile cfg path =
    #document (parseFileWithErrors cfg path)

  fun parseBinStream cfg strm =
    #document (HtmlTree.parseBinStreamWithErrors cfg strm)

  fun parseFragmentWithErrors cfg ctx s =
    HtmlTree.parseFragmentWithErrors cfg ctx s

  fun parseFragment cfg ctx s =
    #nodes (parseFragmentWithErrors cfg ctx s)

  (* ---- Serialization & Pretty Printing ---- *)

  type write_config = HtmlPrint.write_config
  val defaultWriteConfig = HtmlPrint.defaultWriteConfig

  val toString = HtmlPrint.toString
  val toBytes = HtmlPrint.toBytes
  val write = HtmlPrint.write
  val writeBytes = HtmlPrint.writeBytes
  val writeFile = HtmlPrint.writeFile
  val writeElement = HtmlPrint.writeElement
  val writeNode = HtmlPrint.writeNode
  val writeFragment = HtmlPrint.writeFragment
  val writeTo = HtmlPrint.writeTo

  datatype role = datatype HtmlPrint.role
  type pretty_config = HtmlPrint.pretty_config
  val defaultPrettyConfig = HtmlPrint.defaultPrettyConfig

  val toDoc = HtmlPrint.toDoc
  val pretty = HtmlPrint.pretty
  val prettyWith = HtmlPrint.prettyWith

  val html5libTreeFormat = HtmlPrint.html5libTreeFormat
  val html5libFragmentFormat = HtmlPrint.html5libFragmentFormat

  (* ---- XML Interop ---- *)

  val toXml = HtmlXml.toXml
  val toXmlCoerce = HtmlXml.toXmlCoerce
  val fromXml = HtmlXml.fromXml
end
