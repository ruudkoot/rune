(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of NDJSON through JsonStream.fromChunksMode Ndjson +
   JsonStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying O(depth) constant
   live memory (docs/plans/lib/json.md, M11). *)
structure JsonStreamBound =
struct
  val oneRecord =
    "{\"id\":123456,\"level\":\"info\",\"service\":\"rune-json\",\"tags\":[\"fast\",\"stream\"],\"ok\":true}\n"

  val chunkBytes =
    Byte.stringToBytes (String.concat (List.tabulate (160, fn _ => oneRecord)))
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

      val cfg = JsonConfig.withLimits JsonConfig.unlimited JsonConfig.rfc8259
      val r = JsonStream.fromChunksMode JsonStream.Ndjson cfg refill
      val (objs, keys, maxOff) =
        JsonStream.fold
          (fn (JsonStream.ObjectStart, sp, (o0, k0, m)) => (o0 + 1, k0, IntInf.max (m, #byteOffset (#endPos sp)))
            | (JsonStream.ObjectKey _, sp, (o0, k0, m)) => (o0, k0 + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (o0, k0, m)) => (o0, k0, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedObjs = targetChunks * 160
      val ok =
        objs = expectedObjs
        andalso keys = expectedObjs * 5
        andalso !totalBytes >= targetBytes
        andalso IntInf.>= (maxOff, IntInf.fromInt (targetBytes - 64))
    in
      print ((if ok then "PASS" else "FAIL") ^ " json-stream-bound: bytes="
             ^ Int.toString (!totalBytes) ^ " records=" ^ Int.toString objs
             ^ " keys=" ^ Int.toString keys
             ^ " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = JsonStreamBound.main ()
