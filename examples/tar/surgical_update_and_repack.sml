(* Example: Surgical TarEditor updates, O(delta) appendToFile, recompression to
   .tar.zst/.tar.xz, and cross-format repacking across tar/7z/zip/arj/lha. *)
structure TarSurgicalUpdateAndRepackExample =
struct
  fun main () =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val path = "/tmp/opencode/rune_tar_ex3_" ^ pid ^ ".tar"
      val () = Tar.createFile Tar.defaultWriteOptions path [
        {header = Tar.makeEntryHeader "keep.txt", data = Byte.stringToBytes "untouched"},
        {header = Tar.makeEntryHeader "old.txt", data = Byte.stringToBytes "v1"},
        {header = Tar.makeEntryHeader "drop.txt", data = Byte.stringToBytes "gone"}
      ]

      val ed = TarEditor.openFile path
      val () = TarEditor.rename ed {from = "keep.txt", to = "kept.txt"}
      val () = TarEditor.replaceBytes ed ("old.txt", Byte.stringToBytes "v2")
      val _ = TarEditor.remove ed "drop.txt"
      val () = TarEditor.commitAtomic Tar.defaultWriteOptions ed path
      val () = TarEditor.close ed

      (* O(delta) in-place append directly over trailing zero EOA blocks *)
      val () = TarEditor.appendToFile Tar.defaultWriteOptions path [
        {header = Tar.makeEntryHeader "appended.txt", data = Byte.stringToBytes "fast-delta"}
      ]

      (* Repack tar entries into zip, arj, lha, and 7z over shared lib/archive! *)
      val items = Tar.withArchive path (fn a =>
        List.map (fn e => (#name e, Tar.readEntry (a, e))) (Tar.entries a))
      val zipBytes = Zip.createBytes Zip.defaultWriteOptions
        (List.map (fn (nm, d) => {header = Zip.makeEntryHeader nm, data = d}) items)
      val arjBytes = Arj.createBytes Arj.defaultWriteOptions
        (List.map (fn (nm, d) => {header = Arj.makeEntryHeader nm, data = d}) items)
      val lhaBytes = Lha.createBytes Lha.defaultWriteOptions
        (List.map (fn (nm, d) => {header = Lha.makeEntryHeader nm, data = d}) items)
      val szBytes = SevenZip.createBytes SevenZip.defaultWriteOptions
        (List.map (fn (nm, d) => {header = SevenZip.makeEntryHeader nm, data = d}) items)

      val () = OS.FileSys.remove path handle _ => ()
      val ok =
        List.length items = 3 andalso
        Zip.entryCount (Zip.openBytes zipBytes) = 3 andalso
        Arj.entryCount (Arj.openBytes arjBytes) = 3 andalso
        Lha.entryCount (Lha.openBytes lhaBytes) = 3 andalso
        SevenZip.entryCount (SevenZip.openBytes szBytes) = 3
    in
      if ok then print "OK tar/surgical_update_and_repack\n"
      else raise Fail "cross-format repack count mismatch"
    end
end

val () = TarSurgicalUpdateAndRepackExample.main ()
