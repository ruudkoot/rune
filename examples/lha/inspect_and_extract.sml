(* Example: inspect an LHA archive with Shift_JIS 0x5C Japanese filenames and
   Unix symlinks, print an `lha lv` listing, validate it, and extract safely. *)
structure InspectAndExtract =
struct
  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n =>
              (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else ();
               lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun main () =
    let
      (* Shift_JIS 0x5C trail-byte kanji filename: U+8868 + ".txt" *)
      val sjisFile = Utf8.implode [0x8868, 0x2E, 0x74, 0x78, 0x74]
      val wOpts : Lha.write_options = {
        headerLevel = LhaFormat.Level2, defaultMethod = LhaFormat.Lh5, fallbackToStore = true,
        hostOs = LhaFormat.Unix, encoding = Encoding.ShiftJis, emitCodepage = true,
        emitWindowsTimestamps = false, emit64BitSizes = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false, maxStreamBufferBytes = 1024 * 1024
      }
      val (w, finish) = LhaStream.writeToBytes wOpts
      val () = LhaStream.addDirectory w "docs/"
      val () = LhaStream.addEntry w (Lha.makeEntryHeader ("docs/" ^ sjisFile), Byte.stringToBytes "Shift_JIS safe!\n")
      val () = LhaStream.addSymlink w {name = "docs/latest.txt", target = sjisFile, mtime = NONE}
      val () = LhaStream.finishWriter w
      val lzhBytes = finish ()

      val arch = Lha.openBytes lzhBytes
      val () = print (Lha.formatListing arch ^ "\n")
      val rep = Lha.validate arch
      val () = if #valid rep then () else raise Fail "archive invalid"
      val outDir = "/tmp/opencode/rune_ex_lha_inspect"
      val () = rmTree outDir
      val extOpts : LhaFs.extract_options = {
        readOptions = Lha.defaultReadOptions,
        overwrite = LhaFs.Overwrite,
        symlinks = LhaFs.SymlinkExtractSafe,
        restoreTimestamps = true,
        restorePermissions = true,
        stripSpecialModeBits = true,
        filter = NONE
      }
      val exRep = LhaFs.extractToDir extOpts {archive = arch, destDir = outDir}
      val () = rmTree outDir
    in
      if #filesExtracted exRep = 1 andalso #symlinksCreated exRep = 1 then
        print "inspect_and_extract: OK\n"
      else raise Fail "unexpected extraction report"
    end
end

val () = InspectAndExtract.main ()
