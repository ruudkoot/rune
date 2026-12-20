(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of structured Markdown through MdStream.fromChunks +
   MdStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(depth)
   live memory and 63-bit byte offsets (docs/plans/lib/markdown.md, M11). *)
structure MdStreamBound =
struct
  val oneSection =
    "## Section Entry\n\nThis is a *streamed* Markdown paragraph with `code` and ~~strike~~.\n\n- [x] verified item\n- [ ] pending item\n\n"
  val chunkBytes = Byte.stringToBytes (BombHarness.repeatStr (oneSection, 160))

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
      val cfg = MdConfig.withLimits MdConfig.unlimited MdConfig.gfm
      val r = MdStream.fromChunks cfg (#refill feed)
      val (headings, tasks, maxOff) =
        MdStream.fold
          (fn (MdStream.HeadingStart _, sp, (h, t, m)) => (h + 1, t, IntInf.max (m, #byteOffset (#endPos sp)))
            | (MdStream.ListItemStart {checked = SOME _}, sp, (h, t, m)) => (h, t + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (h, t, m)) => (h, t, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedSections = (#targetChunks feed) * 160

      (* Bug #24 regression: 35,000 consecutive lines without blank-line
         separation (~2 MiB) through MdStream.pushDecoder inside 16 MiB heap. *)
      val noBlankLineBytes =
        Byte.stringToBytes "consecutive line without blank line separation 1234567890\n"
      val noBlankSlice = Word8VectorSlice.full noBlankLineBytes
      val noBlankLines = 35000
      fun countEv ((_, sp), (cnt, m)) =
        (cnt + 1, IntInf.max (m, #byteOffset (#endPos sp)))
      fun pushLoop (i, dec, acc) =
        if i >= noBlankLines then
          let val tailEvs = MdStream.finishPush dec
          in List.foldl countEv acc tailEvs end
        else
          let val (evs, dec') = MdStream.feed (dec, noBlankSlice)
          in pushLoop (i + 1, dec', List.foldl countEv acc evs) end
      val (pushEvents, pushMaxOff) =
        pushLoop (0, MdStream.pushDecoder cfg, (0, IntInf.fromInt 0))

      val sent = #totalBytes feed ()
      val ok =
        headings = expectedSections
        andalso tasks = expectedSections * 2
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, IntInf.- (targetBytes, IntInf.fromInt 256))
        andalso pushEvents > 0
        andalso IntInf.>= (pushMaxOff, IntInf.fromInt (noBlankLines * Word8Vector.length noBlankLineBytes))
    in
      StreamBound.finish {
        suite = "md-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " headings=" ^ Int.toString headings ^
          " tasks=" ^ Int.toString tasks ^
          " maxOffset=" ^ IntInf.toString maxOff ^
          " pushEvents=" ^ Int.toString pushEvents ^
          " pushMaxOffset=" ^ IntInf.toString pushMaxOff
      }
    end
end

val () = MdStreamBound.main ()
