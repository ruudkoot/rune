(* M10 bounded-memory streaming proof: streams >= 256 MiB of HTML
   through HtmlStream.fromChunks + HtmlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant live memory
   and 63-bit byte offsets above 256 MiB. *)
structure HtmlStreamBound =
struct
  val headerBytes = Byte.stringToBytes "<!DOCTYPE html>\n<html><head><title>Streaming Test</title></head><body>\n<main>\n"
  val footerBytes = Byte.stringToBytes "</main>\n</body></html>\n"

  val oneRecord =
    "<article id=\"a0000001\" class=\"post\"><header><h2>Streaming HTML in bounded memory</h2></header><p>Content with &amp; entity and <span>nested span</span> text.</p></article>\n"
  val chunkBytes =
    Byte.stringToBytes (String.concat (List.tabulate (120, fn _ => oneRecord)))
  val chunkLen = Word8Vector.length chunkBytes

  val targetBytes =
    case CommandLine.arguments () of
      [s] => (case Int.fromString s of SOME mb => mb * 1024 * 1024 | NONE => 256 * 1024 * 1024)
    | _ => 256 * 1024 * 1024

  val targetChunks = (targetBytes + chunkLen - 1) div chunkLen

  fun main () =
    let
      val stage = ref 0
      val sentChunks = ref 0
      val totalBytes = ref 0
      fun refill () =
        case !stage of
          0 =>
            (stage := 1;
             totalBytes := !totalBytes + Word8Vector.length headerBytes;
             SOME (Word8VectorSlice.full headerBytes))
        | 1 =>
            if !sentChunks < targetChunks then
              (sentChunks := !sentChunks + 1;
               totalBytes := !totalBytes + chunkLen;
               SOME (Word8VectorSlice.full chunkBytes))
            else
              (stage := 2;
               totalBytes := !totalBytes + Word8Vector.length footerBytes;
               SOME (Word8VectorSlice.full footerBytes))
        | _ => NONE

      val cfg =
        HtmlConfig.withLimits HtmlConfig.unlimited
          (HtmlConfig.withCollectErrors false
            (HtmlConfig.withAllowMetaEncodingChange false HtmlConfig.default))

      val r = HtmlStream.fromChunks cfg refill

      (* Symmetric streaming writer emitting to a count sink *)
      val writtenBytes = ref 0
      val baseOpts = HtmlStream.defaultWriteOptions
      val wOpts : HtmlStream.write_options = {
        encoding = #encoding baseOpts,
        escapeNbsp = false,
        escapeNonAscii = false,
        minimizeBooleanAttrs = true,
        validateBalance = false
      }
      val writer = HtmlStream.writerToSink wOpts (fn s => writtenBytes := !writtenBytes + size s)

      val (tokens, maxOff) =
        HtmlStream.fold
          (fn (tok, sp, (n, off)) =>
            let
              val off' = IntInf.max (off, #byteOffset (#endPos sp))
              val () =
                case tok of
                    HtmlStream.Doctype {name, publicId, systemId, ...} =>
                      HtmlStream.writeEvent (writer, HtmlStream.WriteDoctype {name = name, publicId = publicId, systemId = systemId})
                  | HtmlStream.StartTag {name, attributes, selfClosing} =>
                      let
                        val attrs = List.map (fn a => (#name a, #value a)) attributes
                      in
                        if selfClosing then
                          HtmlStream.writeEvent (writer, HtmlStream.WriteVoidTag {name = name, attributes = attrs})
                        else
                          HtmlStream.writeEvent (writer, HtmlStream.WriteStartTag {name = name, attributes = attrs})
                      end
                  | HtmlStream.EndTag {name, ...} =>
                      HtmlStream.writeEvent (writer, HtmlStream.WriteEndTag name)
                  | HtmlStream.Comment s =>
                      HtmlStream.writeEvent (writer, HtmlStream.WriteComment s)
                  | HtmlStream.ProcessingInstruction pi =>
                      HtmlStream.writeEvent (writer, HtmlStream.WriteProcessingInstruction pi)
                  | HtmlStream.Characters s =>
                      HtmlStream.writeEvent (writer, HtmlStream.WriteText s)
                  | HtmlStream.Eof => ()
            in
              (n + 1, off')
            end)
          (0, IntInf.fromInt 0) r
      val ok =
        tokens > targetChunks * 120 * 5
        andalso !totalBytes >= targetBytes
        andalso maxOff >= IntInf.fromInt targetBytes
        andalso !writtenBytes > 0
    in
      print ((if ok then "PASS" else "FAIL") ^ " html-stream-bound: bytes=" ^
             Int.toString (!totalBytes) ^ " tokens=" ^ Int.toString tokens ^
             " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = HtmlStreamBound.main ()
