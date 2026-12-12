(* Example: surgically edit a multi-folder solid 7z archive with SevenZipEditor
   (preserving untouched solid folders bit-for-bit without recompression,
   committing atomically, and running O(delta + header) appendToFile), then
   repack seamlessly across lib/7z, lib/zip, lib/arj, and lib/lha over
   shared lib/archive. *)
structure SurgicalUpdateAndRepack7z =
struct
  fun mkData s = Byte.stringToBytes (String.concat (List.tabulate (25, fn _ => s)))

  fun readRawFolder (a, fi) =
    let val b = ByteBuf.new 128
        val () = SevenZip.streamRawFolder (a, fi, fn sl => ByteBuf.pushSlice (b, sl))
    in ByteBuf.toVector b end

  fun main () =
    let
      val opts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
        filter = SevenZip.NoFilter, solid = SevenZip.Solid,
        compressHeaders = false, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = NONE
      }
      val (w, done) = SevenZipStream.writeToBytes opts
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "keep.txt", mkData "untouched solid block 0\n")
      val () = SevenZipStream.flushSolidFolder w
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "edit.txt", mkData "old content\n")
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "drop.txt", Byte.stringToBytes "bye")
      val () = SevenZipStream.finishWriter w
      val origBytes = done ()

      val a0 = SevenZip.openBytes origBytes
      val rawF0Before = readRawFolder (a0, 0)

      val out7z = "/tmp/opencode/rune_ex_7z_updated.7z"
      val ed = SevenZipEditor.openBytes origBytes
      val () = SevenZipEditor.rename ed {from = "keep.txt", to = "kept_raw.txt"}
      val () = SevenZipEditor.replaceBytes ed ("edit.txt", Byte.stringToBytes "updated!\n")
      val () = ignore (SevenZipEditor.remove ed "drop.txt")
      val () = SevenZipEditor.commitAtomic opts ed out7z
      val () = SevenZipEditor.close ed
      val () = SevenZipEditor.appendToFile opts out7z [
        {header = SevenZip.makeEntryHeader "appended.txt", data = Byte.stringToBytes "appended!\n"}
      ]

      val a1 = SevenZip.openFile out7z
      val rawF0After = readRawFolder (a1, 0)
      val () = if rawF0Before = rawF0After then () else raise Fail "untouched solid folder was recompressed"

      (* Repack 7z -> ZIP -> ARJ -> LHA over shared lib/archive *)
      val zipB = Zip.createBytes Zip.defaultWriteOptions
        (List.map (fn e => {header = Zip.makeEntryHeader (#name e), data = SevenZip.readEntry (a1, e)}) (SevenZip.entries a1))
      val z = Zip.openBytes zipB
      val arjB = Arj.createBytes Arj.defaultWriteOptions
        (List.map (fn e => {header = Arj.makeEntryHeader (#name e), data = Zip.readEntry (z, e)}) (Zip.entries z))
      val ar = Arj.openBytes arjB
      val lhaB = Lha.createBytes Lha.defaultWriteOptions
        (List.map (fn e => {header = Lha.makeEntryHeader (#name e), data = Arj.readEntry (ar, e)}) (Arj.entries ar))
      val lh = Lha.openBytes lhaB
      val () = SevenZip.close a1
      val () = OS.FileSys.remove out7z handle _ => ()
    in
      if Lha.entryCount lh = 3 andalso
         Lha.readEntryText (lh, Option.valOf (Lha.find (lh, "appended.txt"))) = "appended!\n" then
        print "surgical_update_and_repack: OK (7z -> ZIP -> ARJ -> LHA)\n"
      else raise Fail "repack mismatch"
    end
end

val () = SurgicalUpdateAndRepack7z.main ()
