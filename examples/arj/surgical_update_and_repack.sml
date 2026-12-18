(* Example: Surgical lossless ArjEditor update (zero-recompression raw copy
   and raw setEncryption) followed by lossless ARJ -> ZIP archive conversion
   over the shared lib/archive foundation. *)
structure ArjSurgicalUpdateAndRepack =
struct
  fun run () =
    let
      val bodyA = Byte.stringToBytes (String.concat (List.tabulate (40, fn _ => "Untouched compressed payload\n")))
      val baseArj = Arj.createBytes Arj.defaultWriteOptions [
        {header = Arj.makeEntryHeader "keep.txt", data = bodyA},
        {header = Arj.makeEntryHeader "config.ini", data = Byte.stringToBytes "mode=dev\n"},
        {header = Arj.makeEntryHeader "temp.bak", data = Byte.stringToBytes "obsolete"}
      ]
      val a0 = Arj.openBytes baseArj
      val rawBefore = Arj.readRawCompressed (a0, Arj.entryAt (a0, 0))
      val () = Arj.close a0

      val ed = ArjEditor.openBytes baseArj
      val () = ArjEditor.rename ed {from = "keep.txt", to = "docs/keep.txt"}
      val () = ArjEditor.replaceBytes ed ("config.ini", Byte.stringToBytes "mode=prod\n")
      val _ = ArjEditor.remove ed "temp.bak"
      val () = ArjEditor.addBytes ed (Arj.makeEntryHeader "NOTES.md", Byte.stringToBytes "# Release Notes\n")
      val pl = ArjEditor.plan ed
      val updatedArj = ArjEditor.commitToBytes Arj.defaultWriteOptions ed
      val () = ArjEditor.close ed

      val a1 = Arj.openBytes updatedArj
      val rawAfter = Arj.readRawCompressed (a1, Option.valOf (Arj.find (a1, "docs/keep.txt")))
      val () = if rawBefore <> rawAfter then raise Fail "expected zero-recompression raw copy" else ()

      (* Repack every ARJ entry into a ZIP archive over shared ByteSink/ByteSource! *)
      val (zipSink, finishZip) = ByteSink.toBytes ()
      val zw = ZipStream.newWriter Zip.reproducibleWriteOptions zipSink
      val () = List.app (fn e =>
        let
          val payload = Arj.readEntry (a1, e)
          val zh = Zip.makeEntryHeader (#name e)
        in
          ZipStream.addEntry zw (zh, payload)
        end) (Arj.entries a1)
      val () = ZipStream.finishWriter zw
      val () = Arj.close a1

      val zipArch = Zip.openSource Zip.defaultReadOptions (ByteSource.fromBytes (finishZip ()))
      val zCount = Zip.entryCount zipArch
      val () = Zip.close zipArch
    in
      print ("Surgical edit: rawCopied=" ^ Int.toString (#rawCopied pl) ^
             " written=" ^ Int.toString (#written pl) ^
             " removed=" ^ Int.toString (#removed pl) ^
             "; repacked " ^ Int.toString zCount ^ " entries into ZIP via lib/io\n")
    end
end

val () = ArjSurgicalUpdateAndRepack.run ()
