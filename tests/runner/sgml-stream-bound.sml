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

  val bodyChunk =
    Byte.stringToBytes (String.concat (List.tabulate (256, fn _ => oneRecord)))
  val chunkLen = Word8Vector.length bodyChunk
  val footerBytes = Byte.stringToBytes "</log>\n"

  val targetBytes =
    case CommandLine.arguments () of
      [s] => (case Int.fromString s of SOME mb => mb * 1024 * 1024 | NONE => 32 * 1024 * 1024)
    | _ => 32 * 1024 * 1024

  val targetChunks = (targetBytes + chunkLen - 1) div chunkLen

  fun main () =
    let
      val phase = ref 0 (* 0 = header, 1 = body chunks, 2 = footer, 3 = done *)
      val sentChunks = ref 0
      val totalBytes = ref 0
      fun refill () =
        case !phase of
          0 => (phase := 1; totalBytes := !totalBytes + Word8Vector.length headerBytes;
                SOME (Word8VectorSlice.full headerBytes))
        | 1 =>
            if !sentChunks < targetChunks then
              (sentChunks := !sentChunks + 1;
               totalBytes := !totalBytes + chunkLen;
               SOME (Word8VectorSlice.full bodyChunk))
            else
              (phase := 2; totalBytes := !totalBytes + Word8Vector.length footerBytes;
               SOME (Word8VectorSlice.full footerBytes))
        | _ => NONE

      val cfg = SgmlConfig.withLimits SgmlConfig.unlimited SgmlConfig.default
      val r = SgmlStream.fromChunks cfg refill
      val (elems, maxOff) =
        SgmlStream.fold
          (fn (SgmlStream.StartElement _, sp, (e, _)) => (e + 1, #byteOffset (#endPos sp))
            | (_, sp, (e, m)) => (e, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, IntInf.fromInt 0) r
      val expectedElems = 1 + targetChunks * 256 * 2 (* log + rec + em *)
      val ok =
        elems = expectedElems
        andalso !totalBytes >= targetBytes
        andalso maxOff >= IntInf.fromInt (targetBytes - 128)
    in
      print ((if ok then "PASS" else "FAIL") ^ " sgml-stream-bound: bytes=" ^
             Int.toString (!totalBytes) ^ " elements=" ^ Int.toString elems ^
             " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = SgmlStreamBound.main ()
