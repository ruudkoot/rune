(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of structured Markdown through MdStream.fromChunks +
   MdStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(depth)
   live memory and 63-bit byte offsets (docs/plans/lib/markdown.md, M11). *)
structure MdStreamBound =
struct
  val oneSection =
    "## Section Entry\n\nThis is a *streamed* Markdown paragraph with `code` and ~~strike~~.\n\n- [x] verified item\n- [ ] pending item\n\n"

  val chunkBytes =
    Byte.stringToBytes (String.concat (List.tabulate (160, fn _ => oneSection)))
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

      val cfg = MdConfig.withLimits MdConfig.unlimited MdConfig.gfm
      val r = MdStream.fromChunks cfg refill
      val (headings, tasks, maxOff) =
        MdStream.fold
          (fn (MdStream.HeadingStart _, sp, (h, t, m)) => (h + 1, t, IntInf.max (m, #byteOffset (#endPos sp)))
            | (MdStream.ListItemStart {checked = SOME _}, sp, (h, t, m)) => (h, t + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (h, t, m)) => (h, t, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedSections = targetChunks * 160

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

      val ok =
        headings = expectedSections
        andalso tasks = expectedSections * 2
        andalso !totalBytes >= targetBytes
        andalso IntInf.>= (maxOff, IntInf.fromInt (targetBytes - 256))
        andalso pushEvents > 0
        andalso IntInf.>= (pushMaxOff, IntInf.fromInt (noBlankLines * Word8Vector.length noBlankLineBytes))
    in
      print ((if ok then "PASS" else "FAIL") ^ " md-stream-bound: bytes="
             ^ Int.toString (!totalBytes) ^ " headings=" ^ Int.toString headings
             ^ " tasks=" ^ Int.toString tasks
             ^ " maxOffset=" ^ IntInf.toString maxOff
             ^ " pushEvents=" ^ Int.toString pushEvents
             ^ " pushMaxOffset=" ^ IntInf.toString pushMaxOff ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = MdStreamBound.main ()
