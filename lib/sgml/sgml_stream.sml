(* Sealed public SgmlStream module over SgmlParser. *)
structure SgmlStream : SGML_STREAM =
struct
  type attr_value = SgmlParser.attr_value
  datatype marked_section_status = datatype SgmlParser.marked_section_status
  datatype event = datatype SgmlParser.event
  type reader = SgmlParser.reader
  val fromString = SgmlParser.fromString
  val fromSubstring = SgmlParser.fromSubstring
  val fromBytes = SgmlParser.fromBytes
  val fromBinStream = SgmlParser.fromBinStream
  val fromTextStream = SgmlParser.fromTextStream
  val fromChunks = SgmlParser.fromChunks
  val next = SgmlParser.next
  val fold = SgmlParser.fold
  val app = SgmlParser.app
  val toList = SgmlParser.toList
  type push_decoder = SgmlParser.push_decoder
  val pushDecoder = SgmlParser.pushDecoder
  val feed = SgmlParser.feed
  val finishPush = SgmlParser.finishPush
  type writer = SgmlParser.writer
  type write_options = SgmlParser.write_options
  val defaultWriteOptions = SgmlParser.defaultWriteOptions
  val writerToSink = SgmlParser.writerToSink
  val writerToTextStream = SgmlParser.writerToTextStream
  val writerToBinStream = SgmlParser.writerToBinStream
  val writeEvent = SgmlParser.writeEvent
  val finishWriter = SgmlParser.finishWriter
end
