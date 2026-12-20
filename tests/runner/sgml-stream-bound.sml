(* M13 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of SGML with OMITTAG, SHORTTAG, and entities through
   SgmlStream.fromChunks + SgmlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), proving O(depth + DTD)
   constant live memory and 63-bit byte offsets (docs/plans/lib/sgml.md, M13). *)
structure SgmlStreamBound =
struct
  val headerBytes =
    Byte.stringToBytes
      ("<!DOCTYPE log [\n" ^
       "<!ELEMENT log - - (rec+)>\n" ^
       "<!ELEMENT rec - O (#PCDATA | em)*>\n" ^
       "<!ELEMENT em - - (#PCDATA)>\n" ^
       "<!ATTLIST rec lvl (info|warn) \"info\">\n" ^
       "]>\n<log>\n")

  val oneRecord =
    "<rec lvl=info>Worker <em/ok/ processed batch cleanly.\n"
  val bodyChunk = Byte.stringToBytes (BombHarness.repeatStr (oneRecord, 256))
  val footerBytes = Byte.stringToBytes "</log>\n"

  fun main () =
    let
      val targetBytes = BombHarness.parseTargetBytes {
        defaultBytes = IntInf.fromInt (32 * 1024 * 1024),
        args = CommandLine.arguments ()
      }
      val feed = StreamBound.makeChunkRefill {
        header = SOME headerBytes,
        chunk = bodyChunk,
        footer = SOME footerBytes,
        targetBytes = targetBytes
      }
      val cfg = SgmlConfig.withLimits SgmlConfig.unlimited SgmlConfig.default
      val r = SgmlStream.fromChunks cfg (#refill feed)
      val (elems, maxOff) =
        SgmlStream.fold
          (fn (SgmlStream.StartElement _, sp, (e, _)) => (e + 1, #byteOffset (#endPos sp))
            | (_, sp, (e, m)) => (e, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, IntInf.fromInt 0) r
      val expectedElems = 1 + (#targetChunks feed) * 256 * 2 (* log + rec + em *)
      val sent = #totalBytes feed ()
      val ok =
        elems = expectedElems
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, IntInf.- (targetBytes, IntInf.fromInt 128))
    in
      StreamBound.finish {
        suite = "sgml-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " elements=" ^ Int.toString elems ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = SgmlStreamBound.main ()
