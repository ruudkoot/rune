(* M10 bounded-memory streaming proof: streams >= 256 MiB of well-formed XML
   through XmlStream.fromChunks + XmlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant live memory
   and IntInf byte offsets above 256 MiB. *)
structure XmlStreamBound =
struct
  val headerBytes = Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<stream>\n"
  val footerBytes = Byte.stringToBytes "</stream>\n"

  (* ~16 KiB repeatable chunk of 128 elements (each ~128 bytes => ~16,384 bytes/chunk).
     16,500 chunks = ~270 MiB (>= 256 MiB = 268,435,456 bytes), > 2.1M elements! *)
  val oneRecord =
    "<record id=\"r0000001\" kind=\"sample\"><title>Streaming XML in bounded memory &amp; constant heap</title><val>1234567890</val></record>\n"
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
      val totalBytes = ref (IntInf.fromInt 0)
      fun refill () =
        case !stage of
          0 =>
            (stage := 1;
             totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length headerBytes));
             SOME (Word8VectorSlice.full headerBytes))
        | 1 =>
            if !sentChunks < targetChunks then
              (sentChunks := !sentChunks + 1;
               totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt chunkLen);
               SOME (Word8VectorSlice.full chunkBytes))
            else
              (stage := 2;
               totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length footerBytes));
               SOME (Word8VectorSlice.full footerBytes))
        | _ => NONE

      val cfg = XmlConfig.withLimits XmlConfig.unlimited XmlConfig.default
      val r = XmlStream.fromChunks cfg refill
      val (elems, maxOff) =
        XmlStream.fold
          (fn (XmlStream.StartElement _, sp, (n, off)) =>
                (n + 1, #byteOffset (#endPos sp))
            | (_, sp, (n, _)) => (n, #byteOffset (#endPos sp)))
          (0, IntInf.fromInt 0) r
      val expectedElems = 1 + targetChunks * 120 * 3
      val ok =
        elems = expectedElems
        andalso IntInf.>= (!totalBytes, IntInf.fromInt targetBytes)
        andalso IntInf.>= (maxOff, IntInf.fromInt targetBytes)
    in
      print ((if ok then "PASS" else "FAIL") ^ " xml-stream-bound: bytes=" ^
             IntInf.toString (!totalBytes) ^ " elems=" ^ Int.toString elems ^
             " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = XmlStreamBound.main ()
