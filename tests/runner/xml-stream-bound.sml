(* M10 bounded-memory streaming proof: streams >= 256 MiB of well-formed XML
   through XmlStream.fromChunks + XmlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant live memory
   and 63-bit byte offsets above 256 MiB. *)
structure XmlStreamBound =
struct
  val headerBytes = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<stream>\n"
  val footerBytes = Byte.stringToBytes "</stream>\n"

  (* ~16 KiB repeatable chunk of 120 elements (each ~130 bytes => ~15.6 KiB/chunk). *)
  val oneRecord =
    "<record id=\"r0000001\" kind=\"sample\"><title>Streaming XML in bounded memory &amp; constant heap</title><val>1234567890</val></record>\n"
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
      val cfg = XmlConfig.withLimits XmlConfig.unlimited XmlConfig.default
      val r = XmlStream.fromChunks cfg (#refill feed)
      val (elems, maxOff) =
        XmlStream.fold
          (fn (XmlStream.StartElement _, sp, (n, off)) =>
                (n + 1, IntInf.max (off, #byteOffset (#endPos sp)))
            | (_, sp, (n, off)) => (n, IntInf.max (off, #byteOffset (#endPos sp))))
          (0, IntInf.fromInt 0) r
      val expectedElems = 1 + (#targetChunks feed) * 120 * 3
      val sent = #totalBytes feed ()
      val ok =
        elems = expectedElems
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, targetBytes)
    in
      StreamBound.finish {
        suite = "xml-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " elems=" ^ Int.toString elems ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = XmlStreamBound.main ()
