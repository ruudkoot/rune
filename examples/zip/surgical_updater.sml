(* Example: surgically update an existing ZIP archive with ZipEditor --
   renaming, replacing, removing, and adding entries while proving untouched
   compressed bytes are copied raw with zero recompression. *)
structure SurgicalUpdaterExample =
struct
  fun main () =
    let
      val z0 = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "assets/logo.svg", data = Byte.stringToBytes "<svg><circle r='10'/></svg>"},
        {header = Zip.makeEntryHeader "config.ini", data = Byte.stringToBytes "version=1\n"},
        {header = Zip.makeEntryHeader "draft.tmp", data = Byte.stringToBytes "scratch"},
        {header = Zip.makeEntryHeader "old_name.txt", data = Byte.stringToBytes "unchanged payload"}
      ]
      val a0 = Zip.openBytes z0
      val rawLogo0 = Zip.readRawCompressed (a0, Option.valOf (Zip.find (a0, "assets/logo.svg")))
      val () = Zip.close a0

      val ed = ZipEditor.openBytes z0
      val () = ZipEditor.rename ed {from = "old_name.txt", to = "notes.txt"}
      val () = ZipEditor.replaceBytes ed ("config.ini", Byte.stringToBytes "version=2\n")
      val _ = ZipEditor.remove ed "draft.tmp"
      val () = ZipEditor.addBytes ed (Zip.makeEntryHeader "CHANGELOG.md", Byte.stringToBytes "## v2\n")
      val () = ZipEditor.setArchiveComment ed "updated by ZipEditor"
      val pl = ZipEditor.plan ed
      val z1 = ZipEditor.commitToBytes Zip.defaultWriteOptions ed
      val () = ZipEditor.close ed

      val a1 = Zip.openBytes z1
      val rawLogo1 = Zip.readRawCompressed (a1, Option.valOf (Zip.find (a1, "assets/logo.svg")))
      val () = if rawLogo0 = rawLogo1 then () else raise Fail "raw payload changed!"
      val () = Zip.close a1
    in
      print ("surgical update OK: rawCopied=" ^ Int.toString (#rawCopied pl) ^
             " written=" ^ Int.toString (#written pl) ^
             " removed=" ^ Int.toString (#removed pl) ^ "\n")
    end
end

val () = SurgicalUpdaterExample.main ()
