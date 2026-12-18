(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-table TOML through TomlStream.fromChunks +
   TomlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(depth)
   live memory and 63-bit byte offsets (docs/plans/lib/toml.md, M11). *)
structure TomlStreamBound =
struct
  val oneRecord =
    "[[package]]\nname = \"rune-sample\"\nversion = \"1.2.3\"\nsum = 1234567890\nfeatures = [\"a\", \"b\", \"c\"]\n"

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

      val cfg = TomlConfig.withLimits TomlConfig.unlimited TomlConfig.default
      val r = TomlStream.fromChunks cfg refill
      val (tables, keys, maxOff) =
        TomlStream.fold
          (fn (TomlStream.ArrayTableHeader _, sp, (t, k, m)) => (t + 1, k, IntInf.max (m, #byteOffset (#endPos sp)))
            | (TomlStream.Key _, sp, (t, k, m)) => (t, k + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (t, k, m)) => (t, k, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedTables = targetChunks * 160
      val ok =
        tables = expectedTables
        andalso keys = expectedTables * 4
        andalso !totalBytes >= targetBytes
        andalso IntInf.>= (maxOff, IntInf.fromInt (targetBytes - 64))
    in
      print ((if ok then "PASS" else "FAIL") ^ " toml-stream-bound: bytes="
             ^ Int.toString (!totalBytes) ^ " tables=" ^ Int.toString tables
             ^ " keys=" ^ Int.toString keys
             ^ " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = TomlStreamBound.main ()
