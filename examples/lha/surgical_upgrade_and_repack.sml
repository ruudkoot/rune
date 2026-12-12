(* Example: surgically edit a legacy Level-0 LHA archive with LhaEditor
   (rename, replace, remove, upgrade Level 0 -> Level 2 with zero recompression
   on untouched entries, commit atomically) and repack entries seamlessly across
   lib/lha, lib/zip, and lib/arj over shared lib/archive. *)
structure SurgicalUpgradeAndRepack =
struct
  fun mkData s = Byte.stringToBytes (String.concat (List.tabulate (25, fn _ => s)))

  fun main () =
    let
      val l0Opts : Lha.write_options = {
        headerLevel = LhaFormat.Level0, defaultMethod = LhaFormat.Lh5, fallbackToStore = false,
        hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
        emitWindowsTimestamps = false, emit64BitSizes = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false, maxStreamBufferBytes = 1024 * 1024
      }
      val origLzh = Lha.createBytes l0Opts [
        {header = Lha.makeEntryHeader "keep.txt", data = mkData "untouched payload\n"},
        {header = Lha.makeEntryHeader "old.txt", data = mkData "will rename\n"},
        {header = Lha.makeEntryHeader "drop.txt", data = Byte.stringToBytes "remove me"}
      ]
      val a0 = Lha.openBytes origLzh
      val rawKeepBefore = Lha.readRawCompressed (a0, Lha.entryAt (a0, 0))

      val outLzh = "/tmp/opencode/rune_ex_lha_upgraded.lzh"
      val ed = LhaEditor.openBytes origLzh
      val () = ignore (LhaEditor.remove ed "drop.txt")
      val () = LhaEditor.rename ed {from = "old.txt", to = "renamed.txt"}
      val () = LhaEditor.addBytes ed (Lha.makeEntryHeader "added.txt", Byte.stringToBytes "fresh!\n")
      val () = LhaEditor.convertHeaderLevel ed LhaFormat.Level2
      val () = LhaEditor.commitAtomic Lha.defaultWriteOptions ed outLzh
      val () = LhaEditor.close ed

      val a1 = Lha.openFile outLzh
      val eKeep = Option.valOf (Lha.find (a1, "keep.txt"))
      val rawKeepAfter = Lha.readRawCompressed (a1, eKeep)
      val () = if rawKeepBefore = rawKeepAfter andalso #level eKeep = LhaFormat.Level2 then ()
               else raise Fail "raw compressed bytes changed or level not upgraded"

      (* Repack LHA -> ZIP -> ARJ over shared lib/archive *)
      val zipSpecs = List.map (fn e =>
        {header = Zip.makeEntryHeader (#name e), data = Lha.readEntry (a1, e)}) (Lha.entries a1)
      val zipBytes = Zip.createBytes Zip.defaultWriteOptions zipSpecs
      val z = Zip.openBytes zipBytes
      val arjSpecs = List.map (fn e =>
        {header = Arj.makeEntryHeader (#name e), data = Zip.readEntry (z, e)}) (Zip.entries z)
      val arjBytes = Arj.createBytes Arj.defaultWriteOptions arjSpecs
      val arjA = Arj.openBytes arjBytes
      val () = Lha.close a1
      val () = OS.FileSys.remove outLzh handle _ => ()
    in
      if Arj.entryCount arjA = 3 andalso
         Arj.readEntryText (arjA, Option.valOf (Arj.find (arjA, "added.txt"))) = "fresh!\n" then
        print "surgical_upgrade_and_repack: OK (LHA L0->L2 -> ZIP -> ARJ)\n"
      else raise Fail "repack verification failed"
    end
end

val () = SurgicalUpgradeAndRepack.main ()
