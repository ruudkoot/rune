(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-section INI through IniStream.fromChunks +
   IniStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(line)
   live memory and 63-bit byte offsets (docs/plans/lib/ini.md, M11). *)
structure IniStreamBound =
struct
  val oneRecord =
    "[service]\nname = rune-worker\nport = 8080\nmode = release\nworkers = 16\n\n"

  val chunkBytes =
    Byte.stringToBytes (String.concat (List.tabulate (256, fn _ => oneRecord)))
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

      val cfg = IniConfig.withLimits IniConfig.unlimited IniConfig.default
      val r = IniStream.fromChunks cfg refill
      val (secs, ents, maxOff) =
        IniStream.fold
          (fn (IniStream.SectionHeader _, sp, (s, e, m)) => (s + 1, e, IntInf.max (m, #byteOffset (#endPos sp)))
            | (IniStream.Entry _, sp, (s, e, m)) => (s, e + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (s, e, m)) => (s, e, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedSecs = targetChunks * 256
      val ok =
        secs = expectedSecs
        andalso ents = expectedSecs * 4
        andalso !totalBytes >= targetBytes
        andalso IntInf.>= (maxOff, IntInf.fromInt (targetBytes - 64))
    in
      print ((if ok then "PASS" else "FAIL") ^ " ini-stream-bound: bytes="
             ^ Int.toString (!totalBytes) ^ " sections=" ^ Int.toString secs
             ^ " entries=" ^ Int.toString ents
             ^ " maxOffset=" ^ IntInf.toString maxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = IniStreamBound.main ()
