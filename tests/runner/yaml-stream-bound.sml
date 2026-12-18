(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-document YAML through YamlStream.fromChunks +
   YamlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(depth)
   live memory and 63-bit byte offsets (docs/plans/lib/yaml.md, M11). *)
structure YamlStreamBound =
struct
  val oneDoc =
    "---\nid: r0000001\nkind: sample\ntitle: \"Streaming YAML in bounded memory\"\nvalue: 1234567890\ntags: [a, b, c]\n"

  val chunkBytes =
    Byte.stringToBytes (String.concat (List.tabulate (160, fn _ => oneDoc)))
  val chunkLen = Word8Vector.length chunkBytes

  val targetBytes =
    case CommandLine.arguments () of
      [s] => (case Int.fromString s of SOME mb => mb * 1024 * 1024 | NONE => 32 * 1024 * 1024)
    | _ => 32 * 1024 * 1024

  val targetChunks = (targetBytes + chunkLen - 1) div chunkLen

  fun main () =
    let
      val sentChunks = ref 0
      val totalBytes = ref 0
      fun refill () =
        if !sentChunks < targetChunks then
          (sentChunks := !sentChunks + 1;
           totalBytes := !totalBytes + chunkLen;
           SOME (Word8VectorSlice.full chunkBytes))
        else NONE

      val cfg = YamlConfig.withLimits YamlConfig.unlimited YamlConfig.default
      val r = YamlStream.fromChunks cfg refill
      val (docs, scalars, maxOff) =
        YamlStream.fold
          (fn (YamlStream.DocumentStart _, sp, (d, s, m)) => (d + 1, s, IntInf.max (m, #byteOffset (#endPos sp)))
            | (YamlStream.Scalar _, sp, (d, s, m)) => (d, s + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (d, s, m)) => (d, s, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedDocs = targetChunks * 160
      val ok =
        docs = expectedDocs
        andalso scalars = expectedDocs * 12
        andalso !totalBytes >= targetBytes
        andalso IntInf.>= (maxOff, IntInf.fromInt (targetBytes - 64))
    in
      print ((if ok then "PASS" else "FAIL") ^ " yaml-stream-bound: bytes="
             ^ Int.toString (!totalBytes) ^ " docs=" ^ Int.toString docs
             ^ " scalars=" ^ Int.toString scalars
             ^ " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = YamlStreamBound.main ()
