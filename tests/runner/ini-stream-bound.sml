(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-section INI through IniStream.fromChunks +
   IniStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(line)
   live memory and 63-bit byte offsets (docs/plans/lib/ini.md, M11). *)
structure IniStreamBound =
struct
  val oneRecord =
    "[service]\nname = rune-worker\nport = 8080\nmode = release\nworkers = 16\n\n"
  val chunkBytes = Byte.stringToBytes (BombHarness.repeatStr (oneRecord, 256))

  fun main () =
    let
      val targetBytes = BombHarness.parseTargetBytes {
        defaultBytes = IntInf.fromInt (32 * 1024 * 1024),
        args = CommandLine.arguments ()
      }
      val feed = StreamBound.makeChunkRefill {
        header = NONE,
        chunk = chunkBytes,
        footer = NONE,
        targetBytes = targetBytes
      }
      val cfg = IniConfig.withLimits IniConfig.unlimited IniConfig.default
      val r = IniStream.fromChunks cfg (#refill feed)
      val (secs, ents, maxOff) =
        IniStream.fold
          (fn (IniStream.SectionHeader _, sp, (s, e, m)) => (s + 1, e, IntInf.max (m, #byteOffset (#endPos sp)))
            | (IniStream.Entry _, sp, (s, e, m)) => (s, e + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (s, e, m)) => (s, e, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedSecs = (#targetChunks feed) * 256
      val sent = #totalBytes feed ()
      val ok =
        secs = expectedSecs
        andalso ents = expectedSecs * 4
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, IntInf.- (targetBytes, IntInf.fromInt 64))
    in
      StreamBound.finish {
        suite = "ini-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " sections=" ^ Int.toString secs ^
          " entries=" ^ Int.toString ents ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = IniStreamBound.main ()
