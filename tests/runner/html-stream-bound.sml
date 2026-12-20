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
  val chunkBytes = Byte.stringToBytes (BombHarness.repeatStr (oneRecord, 120))

  fun main () =
    let
      val targetBytes = BombHarness.parseTargetBytes {
        defaultBytes = IntInf.fromInt (256 * 1024 * 1024),
        args = CommandLine.arguments ()
      }
      val feed = StreamBound.makeChunkRefill {
        header = SOME headerBytes,
        chunk = chunkBytes,
        footer = SOME footerBytes,
        targetBytes = targetBytes
      }
      val cfg =
        HtmlConfig.withLimits HtmlConfig.unlimited
          (HtmlConfig.withCollectErrors false
            (HtmlConfig.withAllowMetaEncodingChange false HtmlConfig.default))

      val r = HtmlStream.fromChunks cfg (#refill feed)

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
      val sent = #totalBytes feed ()
      val ok =
        tokens > (#targetChunks feed) * 120 * 5
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, targetBytes)
        andalso !writtenBytes > 0
    in
      StreamBound.finish {
        suite = "html-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " tokens=" ^ Int.toString tokens ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = HtmlStreamBound.main ()
