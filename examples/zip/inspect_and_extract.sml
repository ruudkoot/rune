(* Example: inspect a ZIP archive with Zip.formatListing, validate ISO/IEC
   21320-1 compliance, and extract safely with ZipFs.extractToDir. *)
structure InspectAndExtractExample =
struct
  fun rmRec p =
    if OS.FileSys.isDir p then
      let
        val ds = OS.FileSys.openDir p
        fun go () =
          case OS.FileSys.readDir ds of
            NONE => (OS.FileSys.closeDir ds; OS.FileSys.rmDir p)
          | SOME nm => (rmRec (OS.Path.concat (p, nm)); go ())
      in go () end
    else OS.FileSys.remove p

  fun main () =
    let
      val z = Zip.createBytes Zip.reproducibleWriteOptions [
        {header = Zip.makeEntryHeader "META-INF/manifest.txt", data = Byte.stringToBytes "Manifest-Version: 1.0\n"},
        {header = Zip.makeEntryHeader "docs/readme.txt", data = Byte.stringToBytes "Hello from Rune lib/zip!\n"}
      ]
      val arch = Zip.openBytesWith {
        limits = Zip.iso21320Limits, legacyEncoding = Encoding.Cp437,
        utf8Mode = Encoding.Strict, codecs = []
      } z
      val rep = Zip.validate arch
      val () = if #iso21320Valid rep then () else raise Fail "ISO/IEC 21320-1 validation failed"
      val () = print (Zip.formatListing arch ^ "\n")
      val outDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove outDir
      val extRep = ZipFs.extractToDir ZipFs.defaultExtractOptions {archive = arch, destDir = outDir}
      val () = if #filesExtracted extRep = 2 then () else raise Fail "expected 2 files extracted"
      val () = Zip.close arch
      val () = rmRec outDir
    in
      print ("extracted " ^ Int.toString (#filesExtracted extRep) ^ " files cleanly\n")
    end
end

val () = InspectAndExtractExample.main ()
